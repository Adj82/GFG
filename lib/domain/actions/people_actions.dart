import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../data/repositories/repository.dart';
import '../default_roles.dart';
import 'base.dart';

final authActionsProvider = Provider((ref) => AuthActions(ref));
final peopleActionsProvider = Provider((ref) => PeopleActions(ref));
final termActionsProvider = Provider((ref) => TermActions(ref));

class AuthActions extends ActionsBase {
  AuthActions(super.ref);

  AuthRepository get _auth => ref.read(authRepositoryProvider);

  String? validateCampusEmail(String email) {
    final org = ref.read(organizationProvider);
    final domain = org?.emailDomain ?? 'kiit.ac.in';
    final e = email.trim().toLowerCase();
    if (e.isEmpty) return 'Enter your email.';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(e)) {
      return 'That doesn’t look like an email address.';
    }
    if (!e.endsWith('@$domain')) return 'Use your @$domain email.';
    return null;
  }

  /// Campus email domain. Read from the organisation once it is loaded;
  /// before sign-in nothing is readable yet, so KIIT is the fallback.
  String get _domain =>
      ref.read(organizationProvider)?.emailDomain ?? 'kiit.ac.in';

  /// Google sign-in, then [completeSignIn].
  Future<void> signInWithGoogle({String? simulatedEmail}) async {
    ref.read(signInErrorProvider.notifier).set(null);
    await _auth.signInWithGoogle(
      allowedDomain: _domain,
      simulatedEmail: simulatedEmail,
    );
    await completeSignIn();
  }

  Future<void>? _completing;

  /// Runs after every sign-in, including a web redirect that reloads the page
  /// (the app calls it whenever the signed-in account changes):
  /// - any address outside the campus domain is signed out again;
  /// - someone the President or VP added beforehand (an [Invite]) becomes a
  ///   member with that role on the spot;
  /// - anyone else stays signed in without a record, and the router sends
  ///   them to the join form.
  Future<void> completeSignIn() =>
      _completing ??= _complete().whenComplete(() => _completing = null);

  Future<void> _complete() async {
    final uid = _auth.currentUserId;
    if (uid == null) return;
    final email = _auth.currentEmail ?? '';
    if (!email.endsWith('@$_domain')) {
      final why = email.isEmpty
          ? 'Google did not share an email address.'
          : '$email is not a campus account. Use your @$_domain Google account.';
      ref.read(signInErrorProvider.notifier).set(why);
      await _auth.signOut();
      throw AuthFailure(why);
    }
    final flag = ref.read(claimingInviteProvider.notifier);
    flag.set(true);
    try {
      final members = ref.read(memberRepo);
      if (await members.fetch(uid) != null) return;
      final invite = await ref.read(inviteRepo).fetch(email);
      if (invite == null) return;
      final fromGoogle = _auth.currentName?.trim() ?? '';
      await members.save(
        Member(
          id: uid,
          name: invite.name.trim().isNotEmpty
              ? invite.name.trim()
              : (fromGoogle.isNotEmpty ? fromGoogle : email.split('@').first),
          email: email,
          roleId: invite.roleId,
          status: MemberStatus.active,
          joinedAt: now,
          domainId: invite.domainId,
          department: invite.department,
          leadOf: invite.leadOf,
        ),
      );
      await ref.read(inviteRepo).delete(invite.id);
    } finally {
      flag.set(false);
    }
  }

  Future<void> signOut() => _auth.signOut();

  /// Member sign-up (doc §4): campus email, pick a domain, wait for a lead.
  Future<void> applyToJoin({
    required String name,
    required String domainId,
    required int year,
    required String branch,
    required String why,
    String experience = '',
    String portfolio = '',
  }) async {
    // Always the signed-in Google account; the email is Google's.
    final uid = _auth.currentUserId;
    final email = _auth.currentEmail;
    if (uid == null || email == null) {
      throw const AuthFailure('Sign in with Google first.');
    }
    final at = now;
    await ref
        .read(memberRepo)
        .save(
          Member(
            id: uid,
            name: name.trim(),
            email: email.trim().toLowerCase(),
            roleId: DefaultRoles.member,
            status: MemberStatus.pending,
            joinedAt: at,
            domainId: domainId,
            year: year,
            branch: branch.trim(),
          ),
        );
    await ref
        .read(applicationRepo)
        .save(
          Application(
            id: uid,
            memberId: uid,
            domainId: domainId,
            year: year,
            branch: branch.trim(),
            why: why.trim(),
            experience: experience.trim(),
            portfolio: portfolio.trim(),
            createdAt: at,
          ),
        );
    // Reviewers are not notified here: an applicant is not a member yet, so
    // the rules (rightly) don't let them write notices. Reviewers see new
    // requests on their home screen and under People → Requests.
  }

  /// Only the profile fields change, which is all the rules allow.
  Future<void> updateProfile(Member u) => ref.read(memberRepo).patch(u.id, {
    'name': u.name,
    'phone': u.phone,
    'year': u.year,
    'branch': u.branch,
    'github': u.github,
    'linkedin': u.linkedin,
    'bio': u.bio,
    'skills': u.skills,
  });
}

class PeopleActions extends ActionsBase {
  PeopleActions(super.ref);

  Future<void> moveApplication(
    Application a,
    ApplicationStage stage, {
    DateTime? interviewAt,
  }) async {
    await ref
        .read(applicationRepo)
        .save(a.copyWith(stage: stage, interviewAt: interviewAt));
    if (stage == ApplicationStage.interview) {
      await notify(
        [a.memberId],
        kind: NoticeKind.people,
        title: 'You’re invited to an interview',
        body: interviewAt == null
            ? 'Your lead will share the time with you.'
            : 'Interview on ${interviewAt.day}/${interviewAt.month} at ${interviewAt.hour}:${interviewAt.minute.toString().padLeft(2, '0')}.',
        route: '/status',
      );
    }
  }

  Future<void> addNote(Application a, String text) => ref
      .read(applicationRepo)
      .save(
        a.copyWith(
          notes: [
            ...a.notes,
            ReviewNote(authorId: myId, text: text.trim(), at: now),
          ],
        ),
      );

  Future<void> accept(Application a) async {
    final member = ref.read(memberMapProvider)[a.memberId];
    if (member == null) return;
    // The member first: if this fails the request stays open to try again.
    await ref.read(memberRepo).patch(member.id, {
      'status': MemberStatus.active.name,
      'domainId': a.domainId,
    });
    await ref
        .read(applicationRepo)
        .save(
          a.copyWith(
            stage: ApplicationStage.selected,
            decidedBy: myId,
            decidedAt: now,
          ),
        );
    final domain = ref.read(domainMapProvider)[a.domainId]?.name ?? '';
    await notify(
      [member.id],
      kind: NoticeKind.people,
      title: 'Welcome to the chapter',
      body: 'You’re in $domain. Say hi on the announcements board.',
      route: '/home',
    );
    await notify(
      holdersOf(Permission.assignTasks, domainId: a.domainId),
      kind: NoticeKind.people,
      title: 'New member in $domain',
      body: '${member.name} was accepted by ${access.me.name}.',
      route: '/people/${member.id}',
    );
    await audit(
      'member.accepted',
      '${access.me.name} accepted ${member.name} into $domain',
      targetId: member.id,
    );
  }

  Future<void> decline(Application a, {String note = ''}) async {
    final member = ref.read(memberMapProvider)[a.memberId];
    if (member != null) {
      await ref.read(memberRepo).patch(member.id, {
        'status': MemberStatus.rejected.name,
      });
    }
    await ref
        .read(applicationRepo)
        .save(
          a.copyWith(
            stage: ApplicationStage.rejected,
            decidedBy: myId,
            decidedAt: now,
            notes: note.trim().isEmpty
                ? a.notes
                : [
                    ...a.notes,
                    ReviewNote(authorId: myId, text: note.trim(), at: now),
                  ],
          ),
        );
    if (member != null) {
      await audit(
        'member.declined',
        '${access.me.name} declined ${member.name}',
        targetId: member.id,
      );
    }
  }

  /// President/VP adds a core member or lead ahead of time. They get access
  /// the first time they sign in with Google using this email.
  Future<void> inviteMember({
    required String name,
    required String email,
    required String roleId,
    String? domainId,
    Department? dept,
  }) async {
    final e = email.trim().toLowerCase();
    if (ref.read(membersProvider).any((m) => m.email.toLowerCase() == e)) {
      throw const AuthFailure('That email already has an account.');
    }
    final role = ref.read(roleMapProvider)[roleId];
    await ref
        .read(inviteRepo)
        .save(
          Invite(
            id: e,
            name: name.trim(),
            roleId: roleId,
            domainId: domainId,
            department: dept,
            createdBy: myId,
            createdAt: now,
          ),
        );
    await audit(
      'member.invited',
      '${access.me.name} added ${name.trim()} as ${role?.name ?? roleId}',
    );
  }

  Future<void> changeRole(
    Member m, {
    required String roleId,
    String? domainId,
    Department? dept,
  }) async {
    final roles = ref.read(roleMapProvider);
    final from = roles[m.roleId]?.name ?? m.roleId;
    final to = roles[roleId]?.name ?? roleId;
    await ref.read(memberRepo).patch(m.id, {
      'roleId': roleId,
      'domainId': domainId,
      'department': dept?.name,
    });
    await notify(
      [m.id],
      kind: NoticeKind.people,
      title: 'Your role changed',
      body: 'You’re now $to.',
      route: '/profile',
    );
    await audit(
      'member.role_changed',
      '${access.me.name} changed ${m.name} from $from to $to',
      targetId: m.id,
    );
  }

  /// The domains [m] leads on top of their role (President/VP only).
  Future<void> setLeadOf(Member m, List<String> domainIds) async {
    if (!access.can(Permission.manageMembers)) {
      throw StateError(
        'Only the President or VP can change who leads a domain.',
      );
    }
    await ref.read(memberRepo).patch(m.id, {'leadOf': domainIds});
    final names = ref.read(domainMapProvider);
    final list = [for (final id in domainIds) names[id]?.name ?? id].join(', ');
    await audit(
      'member.lead_of',
      domainIds.isEmpty
          ? '${access.me.name} removed ${m.name}’s extra domain leads'
          : '${access.me.name} made ${m.name} lead of $list',
      targetId: m.id,
    );
  }

  /// Suspend or restore an account. History is always kept.
  Future<void> setDisabled(Member m, bool disabled) async {
    if (!access.canSuspend(m)) {
      throw StateError('You can’t suspend ${m.name}.');
    }
    await ref.read(memberRepo).patch(m.id, {
      'status': (disabled ? MemberStatus.disabled : MemberStatus.active).name,
      'disabledAt': disabled ? writeDate(now) : null,
    });
    await audit(
      disabled ? 'member.suspended' : 'member.restored',
      '${access.me.name} ${disabled ? 'suspended' : 'restored'} ${m.name}',
      targetId: m.id,
    );
  }

  Future<void> setRecruitment({required bool open, String note = ''}) async {
    final org = ref.read(organizationProvider);
    if (org == null) return;
    await ref
        .read(orgRepo)
        .save(
          org.copyWith(recruitmentOpen: open, recruitmentNote: note.trim()),
        );
    await audit(
      'recruitment.${open ? 'opened' : 'closed'}',
      '${access.me.name} ${open ? 'opened' : 'closed'} recruitment',
    );
  }
}

/// One office in the new cabinet: a role, optionally tied to a domain or department.
class Office {
  const Office({
    required this.roleId,
    this.domainId,
    this.dept,
    required this.holderId,
  });

  final String roleId;
  final String? domainId;
  final Department? dept;
  final String? holderId;

  String get key => '$roleId|${domainId ?? ''}|${dept?.name ?? ''}';
}

/// Term rollover (doc §7): reassign offices, keep everyone's history, and
/// disable — never delete — outgoing office bearers who are moving on.
class TermActions extends ActionsBase {
  TermActions(super.ref);

  Future<void> startNewTerm({
    required String newTerm,
    required List<Office> offices,
    required Set<String> alumniIds,
  }) async {
    final org = ref.read(organizationProvider)!;
    final roles = ref.read(roleMapProvider);
    final members = ref.read(memberMapProvider);
    final updated = <String, Member>{};

    Member current(String id) => updated[id] ?? members[id]!;

    // 1. Record the outgoing term for every current office bearer.
    for (final m in members.values.where(
      (m) => m.isActive && (roles[m.roleId]?.isOfficeBearer ?? false),
    )) {
      updated[m.id] = m.copyWith(
        history: [
          ...m.history,
          PastRole(
            term: org.currentTerm,
            roleId: m.roleId,
            domainId: m.domainId,
          ),
        ],
      );
    }

    // 2. Everyone who held an office drops to member unless reassigned below.
    for (final id in updated.keys.toList()) {
      updated[id] = current(id).copyWith(
        roleId: DefaultRoles.member,
        department: null,
        leadOf: const [], // "also leads" belongs to the outgoing term
      );
    }

    // 3. Seat the new cabinet.
    for (final o in offices) {
      final id = o.holderId;
      if (id == null || members[id] == null) continue;
      updated[id] = current(id).copyWith(
        roleId: o.roleId,
        domainId: o.domainId ?? current(id).domainId,
        department: o.dept,
        status: MemberStatus.active,
      );
    }

    // 4. Outgoing people moving on become alumni (disabled, history kept).
    for (final id in alumniIds) {
      if (offices.any((o) => o.holderId == id)) continue;
      updated[id] = current(
        id,
      ).copyWith(status: MemberStatus.disabled, disabledAt: now);
    }

    await ref.read(memberRepo).patchAll({
      for (final m in updated.values)
        m.id: {
          'roleId': m.roleId,
          'domainId': m.domainId,
          'department': m.department?.name,
          'history': [for (final h in m.history) h.toJson()],
          'status': m.status.name,
          'disabledAt': writeDate(m.disabledAt),
          'leadOf': m.leadOf,
        },
    });
    await ref
        .read(orgRepo)
        .save(org.copyWith(currentTerm: newTerm, termStartedAt: now));
    await notify(
      ref.read(activeMembersProvider).map((m) => m.id),
      kind: NoticeKind.system,
      title: 'Welcome to the $newTerm term',
      body: 'The new cabinet is in place. Check your role on your profile.',
      route: '/profile',
      includeSelf: true,
    );
    await audit(
      'term.rollover',
      '${access.me.name} started the $newTerm term (${offices.length} offices assigned)',
    );
  }
}
