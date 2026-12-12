import 'dart:async';

import '../models/json.dart';
import '../repositories/repository.dart';
import 'local_store.dart';

class LocalRepository<T extends Entity> implements Repository<T> {
  LocalRepository(this._store, this._collection, this._fromJson);

  final LocalStore _store;
  final String _collection;
  final T Function(Json) _fromJson;

  List<T> _decode(List<Json> docs) =>
      docs.map(_fromJson).toList(growable: false);

  @override
  List<T>? get cached => _decode(_store.all(_collection));

  @override
  Stream<List<T>> watchAll() => _store.watch(_collection).map(_decode);

  @override
  Stream<List<T>> watchWhere(String field, Object value) => _store
      .watch(_collection)
      .map(
        (docs) => _decode([
          for (final d in docs)
            if (d[field] == value) d,
        ]),
      );

  @override
  Stream<T?> watchOne(String id) => _store.watch(_collection).map((docs) {
    for (final d in docs) {
      if (d['id'] == id) return _fromJson(d);
    }
    return null;
  });

  @override
  Future<List<T>> fetchAll() async => _decode(_store.all(_collection));

  @override
  Future<T?> fetch(String id) async {
    final doc = _store.get(_collection, id);
    return doc == null ? null : _fromJson(doc);
  }

  @override
  Future<void> save(T item) => _store.put(_collection, item.toJson());

  @override
  Future<void> saveAll(Iterable<T> items) =>
      _store.putAll(_collection, items.map((e) => e.toJson()));

  @override
  Future<void> patch(String id, Map<String, Object?> fields) async {
    final doc = _store.get(_collection, id);
    if (doc == null) return;
    await _store.put(_collection, {...doc, ...fields});
  }

  @override
  Future<void> patchAll(Map<String, Map<String, Object?>> fieldsById) async {
    for (final e in fieldsById.entries) {
      await patch(e.key, e.value);
    }
  }

  @override
  Future<void> addToList(String id, String field, String value) async {
    final doc = _store.get(_collection, id);
    if (doc == null) return;
    final list = [...(doc[field] as List? ?? const [])];
    if (!list.contains(value)) list.add(value);
    await _store.put(_collection, {...doc, field: list});
  }

  @override
  Future<void> delete(String id) => _store.remove(_collection, id);
}

/// Stand-in for Firebase Auth on the on-device store (tests and the offline
/// demo). "Google" sign-in takes the email typed into the demo picker.
class LocalAuthRepository implements AuthRepository {
  LocalAuthRepository(this._store) : _userId = _store.sessionUserId;

  final LocalStore _store;
  String? _userId;
  final _changes = StreamController<String?>.broadcast();

  Json? _credentialFor(String email) {
    final e = email.trim().toLowerCase();
    for (final c in _store.all(Collections.credentials)) {
      if (c['email'] == e) return c;
    }
    return null;
  }

  Future<void> _setUser(String? id) async {
    _userId = id;
    await _store.setSessionUserId(id);
    _changes.add(id);
  }

  @override
  String? get currentUserId => _userId;

  @override
  Stream<String?> watchUserId() async* {
    yield _userId;
    yield* _changes.stream;
  }

  @override
  String? get currentEmail {
    final id = _userId;
    if (id == null) return null;
    return _store.get(Collections.credentials, id)?['email'] as String?;
  }

  @override
  String? get currentName => null;

  static const _guestKey = 'guest.uid';

  @override
  String? get currentGuestId => _store.setting(_guestKey);

  @override
  Future<String> guestId() async {
    final existing = currentGuestId;
    if (existing != null) return existing;
    final id = 'g_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';
    await _store.setSetting(_guestKey, id);
    return id;
  }

  /// Applies the same domain rule as the real sign-in.
  @override
  Future<void> signInWithGoogle({
    required String allowedDomain,
    String? simulatedEmail,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final email = (simulatedEmail ?? '').trim().toLowerCase();
    if (email.isEmpty) throw const AuthFailure('Sign-in was cancelled.');
    if (!email.endsWith('@$allowedDomain')) {
      throw AuthFailure('Use your @$allowedDomain Google account.');
    }
    var cred = _credentialFor(email);
    if (cred == null) {
      final id = 'u_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';
      cred = {'id': id, 'email': email};
      await _store.put(Collections.credentials, cred);
    }
    await _setUser(cred['id'] as String);
  }

  @override
  Future<void> signOut() => _setUser(null);
}
