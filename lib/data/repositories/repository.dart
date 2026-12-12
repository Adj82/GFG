import '../models/json.dart';

/// Collection names. With Firestore these become sub-collections of
/// `orgs/{orgId}/…` (see BACKEND.md), which keeps every society isolated.
abstract final class Collections {
  static const organization = 'organization';
  static const domains = 'domains';
  static const roles = 'roles';
  static const members = 'members';
  static const applications = 'applications';
  static const tasks = 'tasks';
  static const events = 'events';
  static const attendance = 'attendance';
  static const announcements = 'announcements';
  static const expenses = 'expenses';
  static const income = 'income';
  static const meetings = 'meetings';
  static const vault = 'vault';
  static const comments = 'comments';
  static const notices = 'notices';
  static const audit = 'audit';
  static const registrations = 'registrations';
  static const invites = 'invites';
  static const files = 'files';

  /// Local-only: stands in for Firebase Auth. Not created in Firestore.
  static const credentials = 'credentials';

  static const all = [
    organization,
    domains,
    roles,
    members,
    applications,
    tasks,
    events,
    attendance,
    announcements,
    expenses,
    income,
    meetings,
    vault,
    comments,
    notices,
    audit,
    registrations,
    invites,
    files,
    credentials,
  ];
}

/// The only contract the app depends on for data.
///
/// `FirestoreRepository` in real builds, `LocalRepository` (device storage)
/// in tests; `data/providers.dart` picks one.
abstract interface class Repository<T extends Entity> {
  /// Live list of every record in the collection.
  Stream<List<T>> watchAll();

  /// Live list of the records whose [field] equals [value]. With Firestore
  /// this is a query, so it works where the rules allow only matching docs.
  Stream<List<T>> watchWhere(String field, Object value);

  /// One record, live; null while it does not exist.
  Stream<T?> watchOne(String id);

  /// Last value seen by [watchAll], if any. Lets the first frame render
  /// without a loading flash.
  List<T>? get cached;

  Future<List<T>> fetchAll();

  Future<T?> fetch(String id);

  Future<void> save(T item);

  Future<void> saveAll(Iterable<T> items);

  /// Changes only the given fields of one record. Prefer this to [save] for
  /// edits the security rules limit to certain fields: a full save also
  /// writes every field the stored record doesn't have yet (for example one
  /// created by an older version of the app), which the rules refuse.
  Future<void> patch(String id, Map<String, Object?> fields);

  /// [patch] for many records at once.
  Future<void> patchAll(Map<String, Map<String, Object?>> fieldsById);

  /// Adds [value] to the list in [field] without rewriting the record, so two
  /// people doing it at once never undo each other (and the write is exactly
  /// "one more entry", which is what the security rules allow).
  Future<void> addToList(String id, String field, String value);

  Future<void> delete(String id);
}

class AuthFailure implements Exception {
  const AuthFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Mirrors the parts of Firebase Auth the app uses.
abstract interface class AuthRepository {
  /// Signed-in member account id, or null. Visitor (anonymous) sessions do
  /// not count.
  String? get currentUserId;

  Stream<String?> watchUserId();

  /// Verified email of the signed-in member account, or null.
  String? get currentEmail;

  /// Display name Google gave the signed-in account, if any.
  String? get currentName;

  /// Google sign-in. Does not decide who may use the app: that is
  /// `AuthActions.completeSignIn`, which also runs after a web redirect.
  /// [simulatedEmail] is read only by the on-device implementation.
  Future<void> signInWithGoogle({
    required String allowedDomain,
    String? simulatedEmail,
  });

  /// Id for a visitor who registers for an event without a member account.
  /// Creates a silent anonymous account on first use.
  Future<String> guestId();

  /// The visitor id if one exists already, else null.
  String? get currentGuestId;

  Future<void> signOut();
}
