import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/env.dart';
import '../domain/access.dart';
import '../domain/chapter_setup.dart';
import 'firebase/firebase_auth_repository.dart';
import 'firebase/firestore_repository.dart';
import 'local/local_repository.dart';
import 'local/local_store.dart';
import 'models/models.dart';
import 'repositories/repository.dart';

export '../app/env.dart' show kUseFirebase;

// Which backend: Firestore + Firebase Auth in every real build, the
// on-device store (with sample data) in tests. See lib/app/env.dart.

/// Overridden in main() once the store is opened.
final localStoreProvider = Provider<LocalStore>(
  (ref) => throw UnimplementedError('Open LocalStore in main()'),
);

// Repositories ──────────────────────────────────────────────────────────────

Provider<Repository<T>> _repo<T extends Entity>(
  String collection,
  T Function(Json) fromJson,
) => Provider<Repository<T>>(
  (ref) => kUseFirebase
      ? FirestoreRepository<T>(FirebaseFirestore.instance, collection, fromJson)
      : LocalRepository<T>(ref.watch(localStoreProvider), collection, fromJson),
);

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => kUseFirebase
      ? FirebaseAuthRepository()
      : LocalAuthRepository(ref.watch(localStoreProvider)),
);

final orgRepo = _repo<Organization>(
  Collections.organization,
  Organization.fromJson,
);
final domainRepo = _repo<Domain>(Collections.domains, Domain.fromJson);
final roleRepo = _repo<Role>(Collections.roles, Role.fromJson);
final memberRepo = _repo<Member>(Collections.members, Member.fromJson);
final applicationRepo = _repo<Application>(
  Collections.applications,
  Application.fromJson,
);
final taskRepo = _repo<SocietyTask>(Collections.tasks, SocietyTask.fromJson);
final eventRepo = _repo<SocietyEvent>(
  Collections.events,
  SocietyEvent.fromJson,
);
final attendanceRepo = _repo<AttendanceRecord>(
  Collections.attendance,
  AttendanceRecord.fromJson,
);
final announcementRepo = _repo<Announcement>(
  Collections.announcements,
  Announcement.fromJson,
);
final expenseRepo = _repo<Expense>(Collections.expenses, Expense.fromJson);
final incomeRepo = _repo<Income>(Collections.income, Income.fromJson);
final meetingRepo = _repo<Meeting>(Collections.meetings, Meeting.fromJson);
final vaultRepo = _repo<VaultItem>(Collections.vault, VaultItem.fromJson);
final commentRepo = _repo<Comment>(Collections.comments, Comment.fromJson);
final noticeRepo = _repo<Notice>(Collections.notices, Notice.fromJson);
final auditRepo = _repo<AuditEntry>(Collections.audit, AuditEntry.fromJson);
final registrationRepo = _repo<EventRegistration>(
  Collections.registrations,
  EventRegistration.fromJson,
);

final inviteRepo = _repo<Invite>(Collections.invites, Invite.fromJson);
final fileRepo = _repo<StoredFile>(Collections.files, StoredFile.fromJson);

// Live collections ──────────────────────────────────────────────────────────

/// What the signed-in account may read decides which query a list runs. With
/// Firestore, a query must be one the rules allow in full, or it fails; so
/// each collection asks for exactly its readable slice (see firestore.rules).
/// The on-device store has no rules and always returns everything.
typedef _Query<T extends Entity> =
    Stream<List<T>>? Function(Ref ref, Repository<T> repo);

Provider<List<T>> _live<T extends Entity>(
  Provider<Repository<T>> repo,
  _Query<T> query,
) {
  final stream = StreamProvider<List<T>>((ref) {
    final r = ref.watch(repo);
    if (!kUseFirebase) return r.watchAll();
    final q = query(ref, r);
    if (q == null) return Stream.value(<T>[]);
    // A refused or dropped listen keeps the last data on screen and is
    // reported once in the console, instead of breaking the screen.
    return q.handleError((Object e) => debugPrint('Could not load $T: $e'));
  });
  return Provider<List<T>>((ref) {
    final async = ref.watch(stream);
    return async.value ??
        (kUseFirebase ? <T>[] : ref.read(repo).cached ?? <T>[]);
  });
}

Stream<List<T>> _one<T extends Entity>(Repository<T> r, String id) =>
    r.watchOne(id).map((x) => x == null ? <T>[] : [x]);

/// Signed in with a member (Google) account.
bool _signedIn(Ref ref) => ref.watch(authUserIdProvider) != null;

/// Active member holding any of [perms]; with no perms, any active member.
bool _active(Ref ref, [Set<Permission> perms = const {}]) {
  final a = ref.watch(accessProvider);
  if (a == null) return false;
  return perms.isEmpty || perms.any(a.can);
}

Stream<List<T>>? _anyActive<T extends Entity>(Ref ref, Repository<T> r) =>
    _active(ref) ? r.watchAll() : null;

final organizationsProvider = _live<Organization>(
  orgRepo,
  (ref, r) => _signedIn(ref) ? r.watchAll() : null,
);
final _liveDomains = _live<Domain>(
  domainRepo,
  (ref, r) => _signedIn(ref) ? r.watchAll() : null,
);

/// The chapter's domains. Falls back to the built-in list (same ids as
/// firebase/bootstrap.mjs writes) while Firestore has none, so the join form
/// always offers them.
final domainsProvider = Provider<List<Domain>>((ref) {
  final live = ref.watch(_liveDomains);
  return live.isEmpty && kUseFirebase ? ChapterSetup.domains : live;
});
final rolesProvider = _live<Role>(
  roleRepo,
  (ref, r) => _signedIn(ref) ? r.watchAll() : null,
);
final membersProvider = _live<Member>(memberRepo, (ref, r) {
  if (_active(ref)) return r.watchAll();
  final uid = ref.watch(authUserIdProvider);
  return uid == null ? null : _one(r, uid);
});
final applicationsProvider = _live<Application>(applicationRepo, (ref, r) {
  final a = ref.watch(accessProvider);
  if (a != null && a.can(Permission.approveMembers)) {
    if (a.can(Permission.viewAllDomains) || a.isSocietyWide) {
      return r.watchAll();
    }
    final d = a.me.domainId;
    if (d != null) return r.watchWhere('domainId', d);
  }
  final uid = ref.watch(authUserIdProvider);
  return uid == null ? null : _one(r, uid);
});
final tasksProvider = _live<SocietyTask>(taskRepo, _anyActive);
final eventsProvider = _live<SocietyEvent>(eventRepo, _anyActive);
final attendanceProvider = _live<AttendanceRecord>(attendanceRepo, _anyActive);
final announcementsProvider = _live<Announcement>(announcementRepo, _anyActive);
final expensesProvider = _live<Expense>(expenseRepo, (ref, r) {
  if (_active(ref, _financeReaders)) return r.watchAll();
  final uid = ref.watch(authUserIdProvider);
  return _active(ref) && uid != null ? r.watchWhere('submittedBy', uid) : null;
});
const _financeReaders = {
  Permission.viewWallet,
  Permission.viewScopedFinance,
  Permission.reviewExpense,
  Permission.verifyExpense,
  Permission.approveExpense,
  Permission.reimburse,
};
final incomeProvider = _live<Income>(
  incomeRepo,
  (ref, r) =>
      _active(ref, {Permission.viewWallet, Permission.viewScopedFinance})
      ? r.watchAll()
      : null,
);
final meetingsProvider = _live<Meeting>(meetingRepo, _anyActive);
final vaultProvider = _live<VaultItem>(vaultRepo, _anyActive);
final commentsProvider = _live<Comment>(commentRepo, _anyActive);
final noticesProvider = _live<Notice>(noticeRepo, (ref, r) {
  final uid = ref.watch(authUserIdProvider);
  return uid == null ? null : r.watchWhere('recipientId', uid);
});
final auditProvider = _live<AuditEntry>(
  auditRepo,
  (ref, r) => _active(ref, {Permission.viewAudit}) ? r.watchAll() : null,
);
final registrationsProvider = _live<EventRegistration>(
  registrationRepo,
  (ref, r) => _active(ref, {Permission.manageEvents}) ? r.watchAll() : null,
);
final invitesProvider = _live<Invite>(
  inviteRepo,
  (ref, r) => _active(ref, {Permission.manageMembers}) ? r.watchAll() : null,
);

// Lookups ───────────────────────────────────────────────────────────────────

final organizationProvider = Provider<Organization?>((ref) {
  final orgs = ref.watch(organizationsProvider);
  return orgs.isEmpty ? null : orgs.first;
});

final domainMapProvider = Provider<Map<String, Domain>>(
  (ref) => {for (final d in ref.watch(domainsProvider)) d.id: d},
);

final roleMapProvider = Provider<Map<String, Role>>(
  (ref) => {for (final r in ref.watch(rolesProvider)) r.id: r},
);

final memberMapProvider = Provider<Map<String, Member>>(
  (ref) => {for (final m in ref.watch(membersProvider)) m.id: m},
);

final eventMapProvider = Provider<Map<String, SocietyEvent>>(
  (ref) => {for (final e in ref.watch(eventsProvider)) e.id: e},
);

final activeMembersProvider = Provider<List<Member>>((ref) {
  final roles = ref.watch(roleMapProvider);
  final list = ref.watch(membersProvider).where((m) => m.isActive).toList()
    ..sort((a, b) {
      final r = (roles[a.roleId]?.rank ?? 99).compareTo(
        roles[b.roleId]?.rank ?? 99,
      );
      return r != 0 ? r : a.name.compareTo(b.name);
    });
  return list;
});

// Session ───────────────────────────────────────────────────────────────────

final _authUserStream = StreamProvider<String?>(
  (ref) => ref.watch(authRepositoryProvider).watchUserId(),
);

final authUserIdProvider = Provider<String?>((ref) {
  final async = ref.watch(_authUserStream);
  return async.hasValue
      ? async.value
      : ref.read(authRepositoryProvider).currentUserId;
});

final _selfStream = StreamProvider<Member?>((ref) {
  final uid = ref.watch(authUserIdProvider);
  if (uid == null) return Stream.value(null);
  return ref.watch(memberRepo).watchOne(uid);
});

/// The signed-in member's record (any status), or null when signed out or
/// not yet a member. Read on its own, so permissions never wait for (or
/// depend on) the full member list.
final currentMemberProvider = Provider<Member?>((ref) {
  final uid = ref.watch(authUserIdProvider);
  if (uid == null) return null;
  final self = ref.watch(_selfStream);
  if (self.hasValue) return self.value;
  return kUseFirebase
      ? null
      : ref.read(memberRepo).cached?.where((m) => m.id == uid).firstOrNull;
});

/// Signed in, but the member record (or an invite being claimed) has not
/// arrived yet. The router shows a splash instead of guessing.
final sessionLoadingProvider = Provider<bool>((ref) {
  if (ref.watch(authUserIdProvider) == null) return false;
  if (ref.watch(claimingInviteProvider)) return true;
  if (!kUseFirebase) return false;
  final self = ref.watch(_selfStream);
  if (!self.hasValue && !self.hasError) return true;
  // Roles must be in before permissions can be worked out.
  final me = self.value;
  return me != null &&
      me.isActive &&
      ref.watch(roleMapProvider)[me.roleId] == null &&
      ref.watch(rolesProvider).isEmpty;
});

/// Whether the chapter's Firestore data (roles) is there and readable for the
/// signed-in account. Null while checking; a message when something is wrong.
final setupProblemProvider = FutureProvider<String?>((ref) async {
  if (!kUseFirebase || ref.watch(authUserIdProvider) == null) return null;
  try {
    final roles = await ref.read(roleRepo).fetchAll();
    if (roles.isEmpty) {
      return 'The chapter isn’t set up in Firebase yet, so roles and invites '
          'don’t exist. Whoever runs the app needs to run '
          'firebase/bootstrap.mjs once (see BACKEND.md).';
    }
    return null;
  } catch (e) {
    return 'This account can’t read the chapter data ($e). Check that the '
        'latest firestore.rules are deployed.';
  }
});

/// True while a first sign-in turns an invite into a member record.
final claimingInviteProvider = NotifierProvider<_Flag, bool>(_Flag.new);

/// Why the last sign-in was turned away (for example, not a campus
/// account). Shown on the sign-in screen, cleared by the next attempt.
final signInErrorProvider = NotifierProvider<_Message, String?>(_Message.new);

class _Message extends Notifier<String?> {
  @override
  String? build() => null;
  void set(String? v) => state = v;
}

class _Flag extends Notifier<bool> {
  @override
  bool build() => false;
  void set(bool v) => state = v;
}

/// Permissions for the signed-in, active member. Null if signed out or not active.
final accessProvider = Provider<Access?>((ref) {
  final me = ref.watch(currentMemberProvider);
  if (me == null || !me.isActive) return null;
  final role = ref.watch(roleMapProvider)[me.roleId];
  if (role == null) return null;
  return Access(
    me: me,
    role: role,
    domains: ref.watch(domainMapProvider),
    roles: ref.watch(roleMapProvider),
  );
});

/// Convenience for screens that only render inside the signed-in shell.
extension AccessRef on Ref {
  Access get access => read(accessProvider)!;
}
