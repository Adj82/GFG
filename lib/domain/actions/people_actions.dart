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
    if (!access.canAssignRole(roleId)) {
      throw StateError('Only the President can add someone to a core seat.');
    }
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
    if (!access.canChangeRole(m) || !access.canAssignRole(roleId)) {
      throw StateError(
        'Only the President can change a core member or give a core seat.',
      );
    }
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

  /// Hand your own seat (core position or domain lead) to [to], who takes it
  /// over at once while you step down to a plain member of your domain. Both
  /// changes are one atomic write, so the seat is never empty or doubled. A
  /// core member picks any active non-core member; a lead picks a plain
  /// member of their own domain.
  Future<void> handOver(Member to) async {
    final a = access;
    final me = a.me;
    if (!a.canHandOverTo(to)) {
      throw StateError('You can’t hand your position to ${to.name}.');
    }
    final roles = ref.read(roleMapProvider);
    final domains = ref.read(domainMapProvider);
    final term = ref.read(organizationProvider)?.currentTerm ?? '';
    final myRole = roles[me.roleId];
    final roleName = myRole?.name ?? me.roleId;
    final lead = myRole?.tier == RoleTier.lead;

    List<Map<String, Object?>> past(Member m) => [
      for (final h in [
        ...m.history,
        PastRole(term: term, roleId: m.roleId, domainId: m.domainId),
      ])
        h.toJson(),
    ];

    // The person leaving keeps their domain and everything they did.
    final outgoing = <String, Object?>{
      'roleId': DefaultRoles.member,
      'department': domains[me.domainId]?.department.name,
      'leadOf': <String>[],
      'history': past(me),
      'handedOverTo': to.id,
    };
    // The successor keeps their own domain; if they led one, it stays shown
    // as "also leads" so that domain is not left without someone looking
    // after it.
    final wasLead = roles[to.roleId]?.tier == RoleTier.lead;
    final incoming = <String, Object?>{
      'roleId': me.roleId,
      'department': lead
          ? domains[me.domainId]?.department.name
          : DefaultRoles.departmentOf(me.roleId)?.name,
      'leadOf': lead
          ? <String>[]
          : {
              ...to.leadOf,
              if (wasLead && to.domainId != null) to.domainId!,
            }.toList(),
      if (wasLead) 'history': past(to),
    };
    await ref.read(memberRepo).patchAll({me.id: outgoing, to.id: incoming});

    final where = lead
        ? ' of ${domains[me.domainId]?.name ?? 'the domain'}'
        : '';
    await notify(
      [to.id],
      kind: NoticeKind.people,
      title: 'You’re the new $roleName$where',
      body: '${me.name} handed their position over to you.',
      route: '/profile',
    );
    await audit(
      'member.handover',
      '${me.name} handed over $roleName$where to ${to.name}',
      targetId: to.id,
    );
  }

  /// Make [newLead] the lead of [domain]. The core team can do this for any
  /// domain. With [replace] the current lead(s) step down to plain members
  /// of the domain; without it, [newLead] joins them as a co-lead.
  Future<void> appointLead(
    Domain domain,
    Member newLead, {
    bool replace = true,
  }) async {
    final a = access;
    if (!a.can(Permission.manageMembers) || !a.canChangeRole(newLead)) {
      throw StateError('You can’t change ${newLead.name}’s role.');
    }
    if (!newLead.isActive) {
      throw StateError('${newLead.name} isn’t an active member.');
    }
    final term = ref.read(organizationProvider)?.currentTerm ?? '';
    final members = ref.read(activeMembersProvider);
    final stepDown = replace
        ? members
              .where(
                (m) =>
                    m.roleId == DefaultRoles.domainLead &&
                    m.domainId == domain.id &&
                    m.id != newLead.id,
              )
              .toList()
        : <Member>[];
    final patches = <String, Map<String, Object?>>{
      for (final m in stepDown)
        m.id: {
          'roleId': DefaultRoles.member,
          'history': [
            for (final h in [
              ...m.history,
              PastRole(term: term, roleId: m.roleId, domainId: m.domainId),
            ])
              h.toJson(),
          ],
        },
      newLead.id: {
        'roleId': DefaultRoles.domainLead,
        'domainId': domain.id,
        'department': domain.department.name,
        'leadOf': newLead.leadOf.where((d) => d != domain.id).toList(),
      },
    };
    await ref.read(memberRepo).patchAll(patches);
    await notify(
      [newLead.id],
      kind: NoticeKind.people,
      title: 'You’re now a lead of ${domain.name}',
      body: '${access.me.name} made you Domain Lead of ${domain.name}.',
      route: '/domains/${domain.id}',
    );
    await notify(
      stepDown.map((m) => m.id),
      kind: NoticeKind.people,
      title: '${domain.name} has a new lead',
      body: '${newLead.name} is now leading ${domain.name}. You’re a member.',
      route: '/domains/${domain.id}',
    );
    await audit(
      'member.lead_appointed',
      '${access.me.name} made ${newLead.name} lead of ${domain.name}'
          '${stepDown.isEmpty ? '' : ' (replacing ${stepDown.map((m) => m.name).join(', ')})'}',
      targetId: newLead.id,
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
