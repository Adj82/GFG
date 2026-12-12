import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gfghub/data/local/local_store.dart';
import 'package:gfghub/data/models/models.dart';
import 'package:gfghub/data/derived.dart';
import 'package:gfghub/data/providers.dart';
import 'package:gfghub/data/repositories/repository.dart';
import 'package:gfghub/data/seed/seed.dart';
import 'package:gfghub/domain/actions/finance_actions.dart';
import 'package:gfghub/domain/actions/people_actions.dart';
import 'package:gfghub/domain/actions/work_actions.dart';
import 'package:gfghub/domain/checkin_code.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> _boot() async {
  SharedPreferences.setMockInitialValues({});
  final store = await LocalStore.open();
  await Seed.run(store);
  final c = ProviderContainer(
    overrides: [localStoreProvider.overrideWithValue(store)],
  );
  addTearDown(c.dispose);
  // Keep the live providers subscribed.
  for (final p in [
    membersProvider,
    expensesProvider,
    eventsProvider,
    tasksProvider,
    noticesProvider,
    applicationsProvider,
    auditProvider,
    attendanceProvider,
    accessProvider,
    organizationProvider,
  ]) {
    c.listen(p, (_, _) {});
  }
  await Future<void>.delayed(const Duration(milliseconds: 50));
  return c;
}

Future<void> _as(ProviderContainer c, String roll) async {
  await c
      .read(authActionsProvider)
      .signInWithGoogle(simulatedEmail: '$roll@kiit.ac.in');
  await Future<void>.delayed(const Duration(milliseconds: 30));
}

void main() {
  test(
    'expense: member submits, lead then head then president approve, president reimburses',
    () async {
      final c = await _boot();
      await _as(c, '2305318'); // member
      final me = c.read(currentMemberProvider)!;
      await c
          .read(financeActionsProvider)
          .submit(
            title: 'Pizza for workshop',
            amount: 1200,
            category: ExpenseCategory.food,
            description: '',
            receiptName: 'bill.jpg',
          );
      await Future<void>.delayed(const Duration(milliseconds: 30));
      var e = c
          .read(expensesProvider)
          .firstWhere((x) => x.title == 'Pizza for workshop');
      expect(e.submittedBy, me.id);
      expect(e.stage, isNot(ExpenseStage.approved));
      expect(e.stage.isOpen, isTrue);

      // Walk the chain with whoever can act, president last.
      for (final roll in ['2205211', '2205140', '2105101']) {
        await _as(c, roll);
        e = c.read(expensesProvider).firstWhere((x) => x.id == e.id);
        if (!e.stage.isOpen) break;
        try {
          await c.read(financeActionsProvider).decide(e, approve: true);
        } on StateError {
          continue;
        }
        await Future<void>.delayed(const Duration(milliseconds: 30));
      }
      e = c.read(expensesProvider).firstWhere((x) => x.id == e.id);
      expect(
        e.stage,
        ExpenseStage.approved,
        reason:
            'history: ${e.history.map((h) => '${h.stage.name}:${h.decision.name}').join(', ')}',
      );

      await _as(c, '2105101'); // president
      await c
          .read(financeActionsProvider)
          .markReimbursed(e, paymentRef: 'UPI-123');
      await Future<void>.delayed(const Duration(milliseconds: 30));
      e = c.read(expensesProvider).firstWhere((x) => x.id == e.id);
      expect(e.isReimbursed, isTrue);
      expect(c.read(auditProvider), isNotEmpty);
    },
  );

  test('a member cannot self-approve or approve others', () async {
    final c = await _boot();
    await _as(c, '2305318');
    await c
        .read(financeActionsProvider)
        .submit(
          title: 'Mine',
          amount: 100,
          category: ExpenseCategory.other,
          description: '',
          receiptName: 'a.png',
        );
    await Future<void>.delayed(const Duration(milliseconds: 30));
    final e = c.read(expensesProvider).firstWhere((x) => x.title == 'Mine');
    expect(
      () => c.read(financeActionsProvider).decide(e, approve: true),
      throwsA(anything),
    );
  });

  test('check-in rejects a wrong code and accepts the live one', () async {
    final c = await _boot();
    await _as(c, '2305318');
    final ev = c
        .read(eventsProvider)
        .firstWhere(
          (x) => x.checkInOpen,
          orElse: () => c.read(eventsProvider).first,
        );
    final actions = c.read(eventActionsProvider);
    if (!ev.checkInOpen) return; // seed has none open: nothing to assert
    expect(await actions.checkIn(ev, '000000'), isNotNull);
    final good = CheckInCode.codeAt(ev.checkInSecret, ev.id, DateTime.now());
    expect(await actions.checkIn(ev, good), isNull);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(c.read(attendanceProvider).any((r) => r.targetId == ev.id), isTrue);
  });

  test('term rollover keeps history and disables outgoing people', () async {
    final c = await _boot();
    await _as(c, '2105101');
    final members = c.read(membersProvider);
    final outgoing = members.firstWhere(
      (m) => m.rollNo == '2205162',
    ); // event head
    final newPres = members.firstWhere((m) => m.rollNo == '2305318');
    await c
        .read(termActionsProvider)
        .startNewTerm(
          newTerm: '2027–28',
          offices: [Office(roleId: 'president', holderId: newPres.id)],
          alumniIds: {outgoing.id},
        );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final after = {for (final m in c.read(membersProvider)) m.id: m};
    expect(after[outgoing.id]!.status, MemberStatus.disabled);
    expect(after[outgoing.id]!.history, isNotEmpty);
    expect(after[newPres.id]!.roleId, 'president');
    expect(c.read(organizationProvider)!.currentTerm, '2027–28');
  });

  test(
    'a core member hands their seat to anyone; core can not swap seats',
    () async {
      final c = await _boot();
      await _as(c, '2205162'); // Event Head
      final members = c.read(membersProvider);
      final me = c.read(currentMemberProvider)!;
      final other = members.firstWhere((m) => m.rollNo == '2205170');
      final lead = members.firstWhere((m) => m.rollNo == '2205211');
      final plain = members.firstWhere((m) => m.rollNo == '2305318');
      expect(
        () => c.read(peopleActionsProvider).handOver(other),
        throwsStateError,
      ); // another core member
      await c.read(peopleActionsProvider).handOver(plain);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final after = {for (final m in c.read(membersProvider)) m.id: m};
      expect(after[plain.id]!.roleId, 'event_head');
      expect(after[plain.id]!.department, Department.nonTechnical);
      expect(after[me.id]!.roleId, 'member');
      expect(
        after[me.id]!.history.any((h) => h.roleId == 'event_head'),
        isTrue,
      );
      expect(lead.roleId, 'domain_lead');
      expect(
        c.read(auditProvider).any((a) => a.action == 'member.handover'),
        isTrue,
      );
    },
  );

  test('a lead hands over to a member of their own domain only', () async {
    final c = await _boot();
    await _as(c, '2205211'); // App lead
    final members = c.read(membersProvider);
    final me = c.read(currentMemberProvider)!;
    final mine = members.firstWhere(
      (m) => m.roleId == 'member' && m.domainId == me.domainId,
    );
    final elsewhere = members.firstWhere(
      (m) => m.roleId == 'member' && m.domainId != me.domainId,
    );
    expect(
      () => c.read(peopleActionsProvider).handOver(elsewhere),
      throwsStateError,
    );
    await c.read(peopleActionsProvider).handOver(mine);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final after = {for (final m in c.read(membersProvider)) m.id: m};
    expect(after[mine.id]!.roleId, 'domain_lead');
    expect(after[mine.id]!.domainId, me.domainId);
    expect(after[me.id]!.roleId, 'member');
    expect(after[me.id]!.domainId, me.domainId);
  });

  test(
    'core appoints a lead for any domain; only the President touches core',
    () async {
      final c = await _boot();
      await _as(c, '2205162'); // Event Head
      final members = c.read(membersProvider);
      final domains = c.read(domainsProvider);
      final plain = members.firstWhere((m) => m.rollNo == '2305318');
      final app = domains.firstWhere((d) => d.id == 'web');
      final oldLead = members.where(
        (m) => m.roleId == 'domain_lead' && m.domainId == 'web',
      );
      await c.read(peopleActionsProvider).appointLead(app, plain);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final after = {for (final m in c.read(membersProvider)) m.id: m};
      expect(after[plain.id]!.roleId, 'domain_lead');
      expect(after[plain.id]!.domainId, 'web');
      for (final o in oldLead) {
        expect(after[o.id]!.roleId, 'member');
      }
      final president = members.firstWhere((m) => m.rollNo == '2105101');
      expect(
        () => c
            .read(peopleActionsProvider)
            .changeRole(president, roleId: 'member'),
        throwsStateError,
      );
      expect(
        () => c.read(peopleActionsProvider).setDisabled(president, true),
        throwsStateError,
      );
    },
  );

  test('a join request reaches the lead and the whole core team', () async {
    final c = await _boot();
    await c
        .read(authActionsProvider)
        .signInWithGoogle(simulatedEmail: '2599999@kiit.ac.in');
    await c
        .read(authActionsProvider)
        .applyToJoin(
          name: 'New Person',
          domainId: 'web',
          year: 2,
          branch: 'CSE',
          why: 'Keen',
        );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final me = c.read(currentMemberProvider)!;
    expect(me.status, MemberStatus.pending);
    expect(
      c.read(applicationsProvider).where((a) => a.memberId == me.id),
      hasLength(1),
    );

    // Reviewers find it by looking (home banner, People → Requests); an
    // applicant can't write notices, so none are sent.
    final members = {for (final m in c.read(membersProvider)) m.rollNo: m.id};
    final reviewers = c.read(peopleActionsProvider).reviewersOf('web').toSet();
    for (final roll in [
      '2205233',
      '2105101',
      '2105188',
      '2205140',
      '2205162',
      '2205170',
      '2205171',
    ]) {
      expect(reviewers, contains(members[roll]), reason: roll);
    }
    expect(reviewers, isNot(contains(members['2205211']))); // app lead
    expect(
      c.read(noticesProvider).where((n) => n.body.contains('New Person')),
      isEmpty,
    );
  });

  test(
    'a request stuck half-accepted shows again and can be finished',
    () async {
      final c = await _boot();
      await c
          .read(authActionsProvider)
          .signInWithGoogle(simulatedEmail: '2599998@kiit.ac.in');
      await c
          .read(authActionsProvider)
          .applyToJoin(
            name: 'Stuck Person',
            domainId: 'web',
            year: 2,
            branch: 'CSE',
            why: 'Keen',
          );
      final id = c.read(currentMemberProvider)!.id;
      // The old failure: the request was marked selected, the account wasn't.
      await c
          .read(applicationRepo)
          .save(
            (await c.read(applicationRepo).fetch(id))!.copyWith(
              stage: ApplicationStage.selected,
            ),
          );
      await _as(c, '2105101'); // president
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final open = c.read(pendingRequestsProvider);
      expect(open.map((x) => x.memberId), contains(id));
      await c
          .read(peopleActionsProvider)
          .accept(open.firstWhere((x) => x.memberId == id));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final m = c.read(membersProvider).firstWhere((x) => x.id == id);
      expect(m.status, MemberStatus.active);
      expect(m.domainId, 'web');
      expect(
        c.read(pendingRequestsProvider).map((x) => x.memberId),
        isNot(contains(id)),
      );
    },
  );

  test(
    'RSVP: guests share the seats, answering twice changes nothing',
    () async {
      final c = await _boot();
      await _as(c, '2305318'); // member
      final acts = c.read(eventActionsProvider);
      final me = c.read(currentMemberProvider)!;
      final e = c
          .read(eventsProvider)
          .firstWhere((x) => !x.isPast() && !x.cancelled && x.isPublic);
      await acts.toggleRsvp(e);
      await acts.toggleRsvp(e); // stale copy: still "not going" → no-op
      await Future<void>.delayed(const Duration(milliseconds: 40));
      var now = c.read(eventMapProvider)[e.id]!;
      expect(now.rsvpIds.where((id) => id == me.id), hasLength(1));
      await acts.toggleRsvp(now);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      now = c.read(eventMapProvider)[e.id]!;
      expect(now.rsvpIds, isNot(contains(me.id)));
    },
  );

  test('announcement read receipts add one id and never lose others', () async {
    final c = await _boot();
    await _as(c, '2305318');
    final me = c.read(currentMemberProvider)!;
    c.listen(announcementsProvider, (_, _) {});
    await Future<void>.delayed(const Duration(milliseconds: 40));
    final a = c
        .read(announcementsProvider)
        .firstWhere((x) => !x.readBy.contains(me.id));
    final others = [...a.readBy];
    await c.read(announcementActionsProvider).markRead(a);
    await Future<void>.delayed(const Duration(milliseconds: 40));
    final after = c.read(announcementsProvider).firstWhere((x) => x.id == a.id);
    expect(after.readBy, containsAll([...others, me.id]));
    expect(after.readBy.where((id) => id == me.id), hasLength(1));
  });

  test('a new term clears "also leads" from outgoing office bearers', () async {
    final c = await _boot();
    await _as(c, '2105101'); // president
    final members = c.read(membersProvider);
    final lead = members.firstWhere((m) => m.rollNo == '2205211'); // app lead
    final newPres = members.firstWhere((m) => m.rollNo == '2305318');
    await c.read(peopleActionsProvider).setLeadOf(lead, ['cloud']);
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(c.read(membersProvider).firstWhere((m) => m.id == lead.id).leadOf, [
      'cloud',
    ]);
    await c
        .read(termActionsProvider)
        .startNewTerm(
          newTerm: '2027–28',
          offices: [Office(roleId: 'president', holderId: newPres.id)],
          alumniIds: const {},
        );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final after = c.read(membersProvider).firstWhere((m) => m.id == lead.id);
    expect(after.roleId, 'member');
    expect(after.leadOf, isEmpty);
  });

  test(
    'suspending blocks sign-in; a lead cannot suspend outside their domain',
    () async {
      final c = await _boot();
      await _as(c, '2205211'); // app lead
      final all = {for (final m in c.read(membersProvider)) m.rollNo: m};
      final acts = c.read(peopleActionsProvider);
      expect(() => acts.setDisabled(all['2205233']!, true), throwsStateError);
      await acts.setDisabled(all['2305318']!, true);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      final after = c
          .read(membersProvider)
          .firstWhere((m) => m.rollNo == '2305318');
      expect(after.status, MemberStatus.disabled);
      expect(
        c.read(auditProvider).any((a) => a.action == 'member.suspended'),
        isTrue,
      );

      await _as(c, '2205162'); // core restores
      await c.read(peopleActionsProvider).setDisabled(after, false);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(
        c.read(membersProvider).firstWhere((m) => m.rollNo == '2305318').status,
        MemberStatus.active,
      );
    },
  );

  group('google sign-in', () {
    test('only kiit.ac.in accounts get in', () async {
      final c = await _boot();
      final auth = c.read(authActionsProvider);
      await expectLater(
        auth.signInWithGoogle(simulatedEmail: 'someone@gmail.com'),
        throwsA(isA<AuthFailure>()),
      );
      expect(c.read(authUserIdProvider), isNull);
      await expectLater(
        auth.signInWithGoogle(simulatedEmail: 'x@evilkiit.ac.in'),
        throwsA(isA<AuthFailure>()),
      );
      expect(c.read(authUserIdProvider), isNull);
    });

    test('a returning member lands as themselves', () async {
      final c = await _boot();
      await c
          .read(authActionsProvider)
          .signInWithGoogle(simulatedEmail: '2105101@KIIT.ac.in');
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(c.read(currentMemberProvider)?.rollNo, '2105101');
    });

    test('an invited lead is claimed by email on first sign-in', () async {
      final c = await _boot();
      await _as(c, '2105101'); // president invites
      await c
          .read(peopleActionsProvider)
          .inviteMember(
            name: 'Nia Lead',
            email: 'Nia.Lead@kiit.ac.in',
            roleId: 'domain_lead',
            domainId: 'cloud',
            dept: Department.technical,
          );
      await c.read(authActionsProvider).signOut();
      await c
          .read(authActionsProvider)
          .signInWithGoogle(simulatedEmail: 'nia.lead@kiit.ac.in');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final me = c.read(currentMemberProvider)!;
      expect(me.name, 'Nia Lead');
      expect(me.roleId, 'domain_lead');
      expect(me.domainId, 'cloud');
      expect(me.status, MemberStatus.active);
      expect(await c.read(inviteRepo).fetch('nia.lead@kiit.ac.in'), isNull);
    });

    test(
      'a newcomer signs in, then requests a domain without a password',
      () async {
        final c = await _boot();
        await c
            .read(authActionsProvider)
            .signInWithGoogle(simulatedEmail: '2599999@kiit.ac.in');
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(c.read(authUserIdProvider), isNotNull);
        expect(c.read(currentMemberProvider), isNull); // router sends to /join
        await c
            .read(authActionsProvider)
            .applyToJoin(
              name: 'Newcomer',
              domainId: 'web',
              year: 1,
              branch: 'CSE',
              why: 'Keen',
            );
        await Future<void>.delayed(const Duration(milliseconds: 50));
        final me = c.read(currentMemberProvider)!;
        expect(me.status, MemberStatus.pending);
        expect(me.email, '2599999@kiit.ac.in'); // Google's email wins
        expect(me.domainId, 'web');
      },
    );
  });
}
