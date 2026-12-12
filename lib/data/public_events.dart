import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'firebase/firestore_repository.dart';
import 'local/local_store.dart';
import 'models/models.dart';
import 'repositories/repository.dart';

/// Everything the visitor area needs, in one place, because without Cloud
/// Functions a registration is several writes that must land together.
abstract interface class PublicEventsStore {
  /// Public, uncancelled events with their seat counts.
  Stream<List<PublicEvent>> watchEvents();

  /// Registrations made from this device (any event).
  Stream<List<EventRegistration>> watchMine(String ownerId);

  /// Takes a place: the registration, a lock per email, and one more guest on
  /// the event, all or nothing.
  Future<void> register(EventRegistration reg);

  /// Gives the place back.
  Future<void> cancel(EventRegistration reg);

  /// Copies an event's visitor-safe fields after an organiser changes it, or
  /// hides the copy when the event is no longer public.
  Future<void> publish(SocietyEvent e);

  /// A member RSVPs or cancels. Changes the event and the RSVP count on the
  /// visitors' copy together, from the latest stored list, so two people
  /// answering at once never undo each other.
  Future<void> setRsvp(String eventId, String memberId, {required bool going});
}

/// Thrown when the last seat went while the form was open.
class EventFull implements Exception {
  const EventFull();
  @override
  String toString() => 'All seats are taken.';
}

/// Thrown when the event closed while the form was open.
class RegistrationClosed implements Exception {
  const RegistrationClosed();
  @override
  String toString() => 'Registration for this event has closed.';
}

/// Thrown when someone on the team already holds a place.
class AlreadyRegistered implements Exception {
  const AlreadyRegistered();
  @override
  String toString() =>
      'Someone on this registration is already registered for this event.';
}

// ── Firestore ────────────────────────────────────────────────────────────────

/// Layout (see firestore.rules for what each write must satisfy):
/// - `publicEvents/{eventId}`: [PublicEvent.mirrorOf] + `guests` + `lastReg`
/// - `registrations/{eventId}_{leader email}`: the registration
/// - `registrationEmails/{eventId}_{email}`: one lock per person
class FirestorePublicEvents implements PublicEventsStore {
  FirestorePublicEvents(FirebaseFirestore db)
    : _org = db.collection('orgs').doc(kOrgId);

  final DocumentReference<Map<String, dynamic>> _org;

  CollectionReference<Map<String, dynamic>> get _events =>
      _org.collection('publicEvents');
  CollectionReference<Map<String, dynamic>> get _regs =>
      _org.collection(Collections.registrations);
  CollectionReference<Map<String, dynamic>> get _locks =>
      _org.collection('registrationEmails');

  @override
  Stream<List<PublicEvent>> watchEvents() => _events
      .where('isPublic', isEqualTo: true)
      .snapshots()
      .map(
        (s) => [
          for (final d in s.docs)
            PublicEvent.fromJson({...d.data(), 'id': d.id}),
        ].where((e) => !e.event.cancelled).toList(),
      );

  @override
  Stream<List<EventRegistration>> watchMine(String ownerId) => _regs
      .where('ownerId', isEqualTo: ownerId)
      .snapshots()
      .map(
        (s) => [
          for (final d in s.docs)
            EventRegistration.fromJson({...d.data(), 'id': d.id}),
        ],
      );

  @override
  Future<void> register(EventRegistration reg) async {
    final batch = _org.firestore.batch()..set(_regs.doc(reg.id), reg.toJson());
    for (final email in reg.emails) {
      batch.set(_locks.doc('${reg.eventId}_$email'), {
        'email': email,
        'regId': reg.id,
        'ownerId': reg.ownerId,
      });
    }
    batch.update(_events.doc(reg.eventId), {
      'guests': FieldValue.increment(1),
      'lastReg': reg.id,
    });
    try {
      await batch.commit();
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
      // The rules refused it: either the last seat just went, or an email is
      // already locked (writing an existing lock is an update, which is
      // never allowed). Tell the two apart from the public seat count.
      final now = await _events.doc(reg.eventId).get();
      final pe = PublicEvent.fromJson({...?now.data(), 'id': now.id});
      if (pe.spotsLeft == 0) throw const EventFull();
      if (pe.event.cancelled || !pe.event.isPublic || pe.event.isPast()) {
        throw const RegistrationClosed();
      }
      throw const AlreadyRegistered();
    }
  }

  @override
  Future<void> cancel(EventRegistration reg) async {
    final batch = _org.firestore.batch()..delete(_regs.doc(reg.id));
    for (final email in reg.emails) {
      batch.delete(_locks.doc('${reg.eventId}_$email'));
    }
    batch.update(_events.doc(reg.eventId), {
      'guests': FieldValue.increment(-1),
      'lastReg': reg.id,
    });
    await batch.commit();
  }

  @override
  Future<void> publish(SocietyEvent e) async {
    final doc = _events.doc(e.id);
    if (!e.isPublic) {
      // Keep the counter and registrations; hide it from visitors.
      await doc.set({'isPublic': false}, SetOptions(merge: true));
      return;
    }
    await doc.set(PublicEvent.mirrorOf(e), SetOptions(merge: true));
  }

  @override
  Future<void> setRsvp(
    String eventId,
    String memberId, {
    required bool going,
  }) => _org.firestore.runTransaction((tx) async {
    final ref = _org.collection(Collections.events).doc(eventId);
    final data = (await tx.get(ref)).data();
    final copy = await tx.get(_events.doc(eventId));
    if (data == null) return;
    final ids = [...(data['rsvpIds'] as List? ?? const []).cast<String>()];
    if (ids.contains(memberId) == going) return;
    going ? ids.add(memberId) : ids.remove(memberId);
    tx.update(ref, {'rsvpIds': ids});
    if (copy.exists) tx.update(_events.doc(eventId), {'rsvps': ids.length});
  });
}

// ── On-device (tests and offline demo) ───────────────────────────────────────

/// Same behaviour as the Firestore version, on the local store.
class LocalPublicEvents implements PublicEventsStore {
  LocalPublicEvents(this._store);

  final LocalStore _store;

  List<EventRegistration> get _all => [
    for (final j in _store.all(Collections.registrations))
      EventRegistration.fromJson(j),
  ];

  @override
  Stream<List<PublicEvent>> watchEvents() async* {
    List<PublicEvent> build() {
      final regs = _all;
      return [
        for (final j in _store.all(Collections.events))
          if (SocietyEvent.fromJson(j) case final e
              when e.isPublic && !e.cancelled)
            PublicEvent.of(
              e,
              guests: regs.where((r) => r.eventId == e.id).length,
            ),
      ];
    }

    yield build();
    await for (final _ in _changes()) {
      yield build();
    }
  }

  /// Either collection changing changes the seat counts.
  Stream<void> _changes() {
    late final StreamController<void> out;
    final subs = <StreamSubscription<Object?>>[];
    out = StreamController<void>(
      onListen: () {
        for (final c in [Collections.events, Collections.registrations]) {
          subs.add(_store.watch(c).skip(1).listen((_) => out.add(null)));
        }
      },
      onCancel: () async {
        for (final s in subs) {
          await s.cancel();
        }
      },
    );
    return out.stream;
  }

  @override
  Stream<List<EventRegistration>> watchMine(String ownerId) => _store
      .watch(Collections.registrations)
      .map(
        (docs) => [
          for (final j in docs)
            if (j['ownerId'] == ownerId) EventRegistration.fromJson(j),
        ],
      );

  @override
  Future<void> register(EventRegistration reg) async {
    final taken = {
      for (final r in _all.where((r) => r.eventId == reg.eventId)) ...r.emails,
    };
    if (reg.emails.any(taken.contains)) throw const AlreadyRegistered();
    await _store.put(Collections.registrations, reg.toJson());
  }

  @override
  Future<void> cancel(EventRegistration reg) =>
      _store.remove(Collections.registrations, reg.id);

  @override
  Future<void> publish(SocietyEvent e) async {}

  @override
  Future<void> setRsvp(
    String eventId,
    String memberId, {
    required bool going,
  }) async {
    final doc = _store.get(Collections.events, eventId);
    if (doc == null) return;
    final ids = [...(doc['rsvpIds'] as List? ?? const []).cast<String>()];
    if (ids.contains(memberId) == going) return;
    going ? ids.add(memberId) : ids.remove(memberId);
    await _store.put(Collections.events, {...doc, 'rsvpIds': ids});
  }
}
