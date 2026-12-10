import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gfghub/app/app.dart';
import 'package:gfghub/app/router.dart';
import 'package:gfghub/data/local/local_store.dart';
import 'package:gfghub/data/models/models.dart';
import 'package:gfghub/data/providers.dart';
import 'package:gfghub/data/seed/seed.dart';
import 'package:gfghub/domain/actions/guest_actions.dart';
import 'package:gfghub/domain/actions/people_actions.dart';
import 'package:gfghub/domain/registration_rules.dart';
import 'package:gfghub/domain/snake_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

SocietyEvent _event({
  int? capacity,
  List<String> rsvps = const [],
  bool isPublic = true,
  bool cancelled = false,
  Duration start = const Duration(days: 2),
}) {
  final at = DateTime.now().add(start);
  return SocietyEvent(
    id: 'e1',
    title: 'Test',
    type: EventType.workshop,
    startsAt: at,
    endsAt: at.add(const Duration(hours: 2)),
    venue: 'Hall',
    createdBy: 'u',
    createdAt: DateTime.now(),
    checkInSecret: 's',
    capacity: capacity,
    rsvpIds: rsvps,
    isPublic: isPublic,
    cancelled: cancelled,
  );
}

SnakeEngine _running() {
  final e = SnakeEngine()..start();
  return e;
}

void main() {
  group('snake', () {
    test('every word fits the board and sits inside it', () {
      for (final w in SnakeEngine.words) {
        expect(
          Glyphs.widthOf(w),
          lessThanOrEqualTo(SnakeEngine.cols),
          reason: w,
        );
        final cells = Glyphs.layout(
          w,
          cols: SnakeEngine.cols,
          top: SnakeEngine.foodTop,
        );
        expect(cells, isNotEmpty);
        for (final (x, y) in cells) {
          expect(x, inInclusiveRange(0, SnakeEngine.cols - 1), reason: w);
          expect(
            y,
            inInclusiveRange(SnakeEngine.foodTop, SnakeEngine.foodTop + 5),
            reason: w,
          );
        }
      }
      expect(
        Glyphs.layout('GFG', cols: 23, top: SnakeEngine.foodTop),
        hasLength(43),
      );
    });

    test('starts on the bottom row, clear of the letters', () {
      final e = SnakeEngine();
      expect(e.status, SnakeStatus.ready);
      expect(e.snake, hasLength(3));
      expect(e.snake.first, (4, SnakeEngine.rows - 1));
      expect(e.snake.toSet().intersection(e.food), isEmpty);
      expect(e.word, 'GFG');
    });

    test('moves, ignores reversing, and wraps at the edges', () {
      final e = _running();
      e.step();
      expect(e.snake.first, (5, SnakeEngine.rows - 1));
      e.turn(Dir.left); // straight back into itself
      e.step();
      expect(e.dir, Dir.right);
      expect(e.snake.first, (6, SnakeEngine.rows - 1));

      const last = SnakeEngine.rows - 1;
      e.snake = [(22, last), (21, last), (20, last)];
      e.step();
      expect(e.snake.first, (0, last));
      e.turn(Dir.down);
      e.step();
      expect(e.snake.first, (0, 0)); // wrapped bottom to top
    });

    test('two quick swipes both land, one per move', () {
      final e = _running();
      e.turn(Dir.up);
      e.turn(Dir.left);
      e.step();
      expect(e.dir, Dir.up);
      e.step();
      expect(e.dir, Dir.left);
    });

    test('eating a lit square grows the snake and scores', () {
      final e = _running()..food = {(5, SnakeEngine.rows - 1), (9, 9)};
      e.step();
      expect(e.snake, hasLength(4));
      expect(e.food, {(9, 9)});
      expect(e.score, 10);
      expect(e.status, SnakeStatus.running);
    });

    test('eating the last square clears the word and unlocks the next', () {
      final e = _running()
        ..food = {(5, SnakeEngine.rows - 1)}
        ..foodAtStart = 1;
      e.step();
      expect(e.status, SnakeStatus.cleared);
      expect(e.score, 60); // 10 + level-one bonus of 50
      expect(e.best, 60);
      e.start();
      expect(e.level, 2);
      expect(e.word, 'KIIT');
      expect(e.status, SnakeStatus.running);
      expect(e.snake, hasLength(3));
      expect(e.tickMs, lessThan(190));
    });

    test('biting yourself ends the run and records the best', () {
      final e = _running();
      e.score = 120;
      e.snake = [(5, 14), (5, 15), (6, 15), (6, 14), (7, 14)];
      e.dir = Dir.right;
      e.step();
      expect(e.status, SnakeStatus.over);
      expect(e.best, 120);
      e.start(); // play again resets everything but the best
      expect(e.status, SnakeStatus.running);
      expect(e.score, 0);
      expect(e.level, 1);
      expect(e.best, 120);
    });

    test('chasing your own tail is fine', () {
      final e = _running();
      e.snake = [(5, 14), (5, 15), (6, 15), (6, 14)];
      e.dir = Dir.right;
      e.step();
      expect(e.status, SnakeStatus.running);
    });

    test('speed has a floor', () {
      final e = SnakeEngine()..level = 40;
      expect(e.tickMs, 85);
    });
  });

  group('registration rules', () {
    test('seats are shared between member RSVPs and guests', () {
      final e = _event(capacity: 10, rsvps: ['a', 'b', 'c']);
      expect(PublicEvent.of(e, guests: 4).spotsLeft, 3);
      expect(PublicEvent.of(_event(), guests: 99).spotsLeft, isNull);
      expect(PublicEvent.of(e, guests: 50).spotsLeft, 0);
    });

    test('blocks cancelled, finished, members-only and full', () {
      RegistrationBlock? b(
        SocietyEvent e, {
        int guests = 0,
        bool has = false,
      }) => RegistrationRules.blockFor(
        PublicEvent.of(e, guests: guests),
        alreadyRegistered: has,
      );
      expect(b(_event()), isNull);
      expect(b(_event(cancelled: true)), RegistrationBlock.cancelled);
      expect(
        b(_event(start: const Duration(days: -3))),
        RegistrationBlock.ended,
      );
      expect(b(_event(isPublic: false)), RegistrationBlock.closed);
      expect(
        b(_event(capacity: 2, rsvps: ['a']), guests: 1),
        RegistrationBlock.full,
      );
      // Someone who already has a seat isn't told it's full.
      expect(
        b(_event(capacity: 2, rsvps: ['a']), guests: 1, has: true),
        isNull,
      );
    });

    test('the visitor copy leaves out private fields', () {
      final j = PublicEvent.of(
        _event(capacity: 5, rsvps: ['a', 'b']).copyWith(budget: 5000),
        guests: 1,
      ).toJson();
      for (final k in ['budget', 'organizerIds', 'rsvpIds', 'checkInSecret']) {
        expect(j.containsKey(k), isFalse, reason: k);
      }
      expect(j['rsvps'], 2);
      expect(j['guests'], 1);
      expect(PublicEvent.mirrorOf(_event()).containsKey('guests'), isFalse);
      final back = PublicEvent.fromJson(j);
      expect(back.taken, 3);
      expect(back.spotsLeft, 2);
    });

    test('team size and members are checked', () {
      final e = _event().copyWith(teamMin: 2, teamMax: 3);
      TeamMember m(String n, String mail) => TeamMember(name: n, email: mail);
      String? v(String team, List<TeamMember> ms) =>
          RegistrationRules.validateTeam(
            e,
            leaderEmail: 'lead@x.com',
            teamName: team,
            members: ms,
          );
      expect(v('', [m('Amy', 'a@x.com')]), 'Give your team a name.');
      expect(v('Bytes', []), contains('at least 2'));
      expect(v('Bytes', [m('Amy', 'a@x.com')]), isNull);
      expect(v('Bytes', [m('Amy', 'a@x.com'), m('Bob', 'b@x.com')]), isNull);
      expect(
        v('Bytes', [
          m('Amy', 'a@x.com'),
          m('Bob', 'b@x.com'),
          m('Cat', 'c@x.com'),
        ]),
        contains('at most 3'),
      );
      expect(v('Bytes', [m('Amy', 'nope')]), contains('Teammate details'));
      expect(v('Bytes', [m('Amy', 'LEAD@x.com')]), contains('twice'));
      expect(
        v('Bytes', [m('Amy', 'a@x.com'), m('Bob', 'A@x.com')]),
        contains('twice'),
      );
      // Solo events ignore team fields.
      expect(
        RegistrationRules.validateTeam(
          _event(),
          leaderEmail: 'l@x.com',
          teamName: '',
          members: const [],
        ),
        isNull,
      );
      expect(e.teamLabel, 'Teams of 2 to 3');
      expect(_event().teamLabel, 'Solo');
    });

    test('validates name and email', () {
      expect(RegistrationRules.validateName(' '), isNotNull);
      expect(RegistrationRules.validateName('Asha'), isNull);
      expect(RegistrationRules.validateEmail('nope'), isNotNull);
      expect(RegistrationRules.validateEmail('asha@gmail.com'), isNull);
    });
  });

  group('guest registration', () {
    Future<ProviderContainer> boot() async {
      SharedPreferences.setMockInitialValues({});
      final store = await LocalStore.open();
      await Seed.run(store);
      final c = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      addTearDown(c.dispose);
      for (final p in [
        eventsProvider,
        registrationsProvider,
        organizationProvider,
        publicEventsProvider,
        myRegistrationsProvider,
      ]) {
        c.listen(p, (_, _) {});
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
      return c;
    }

    const asha = GuestProfile(
      name: 'Asha Rao',
      email: 'Asha@Gmail.com',
      college: 'KIIT',
    );
    const ravi = GuestProfile(name: 'Ravi', email: 'ravi@gmail.com');

    PublicEvent upcoming(ProviderContainer c) =>
        c.read(publicEventsProvider).firstWhere((e) => !e.event.isPast());

    PublicEvent fresh(ProviderContainer c, String id) =>
        c.read(publicEventProvider(id))!;

    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 30));

    test('registers once per email and this device can cancel', () async {
      final c = await boot();
      final e = upcoming(c);
      final actions = c.read(guestActionsProvider);
      await actions.register(e, asha);
      await settle();
      await expectLater(
        actions.register(fresh(c, e.id), asha.copyWithName('Asha R')),
        throwsStateError,
      );

      final regs = c.read(eventRegistrationsProvider(e.id));
      expect(regs, hasLength(1));
      expect(regs.single.email, 'asha@gmail.com');
      expect(regs.single.ownerId, isNotEmpty);
      expect(c.read(guestProfileProvider)?.email, 'Asha@Gmail.com');
      expect(c.read(myRegistrationProvider(e.id)), isNotNull);
      expect(regs.single.reference, hasLength(6));
      expect(fresh(c, e.id).guests, 1);

      await actions.cancel(regs.single);
      await settle();
      expect(c.read(eventRegistrationsProvider(e.id)), isEmpty);
      expect(c.read(myRegistrationProvider(e.id)), isNull);
      expect(fresh(c, e.id).guests, 0);
    });

    test('the last seat goes to one person, and frees up on cancel', () async {
      final c = await boot();
      final e = upcoming(c);
      await c
          .read(eventRepo)
          .save(
            c.read(eventMapProvider)[e.id]!.copyWith(capacity: e.rsvps + 1),
          );
      await settle();
      final actions = c.read(guestActionsProvider);

      await actions.register(fresh(c, e.id), asha);
      await settle();
      expect(fresh(c, e.id).spotsLeft, 0);
      await expectLater(
        actions.register(fresh(c, e.id), ravi),
        throwsA(
          isA<StateError>().having(
            (x) => x.message,
            'message',
            'All seats are taken.',
          ),
        ),
      );
      await actions.cancel(c.read(eventRegistrationsProvider(e.id)).single);
      await settle();
      await actions.register(fresh(c, e.id), ravi);
    });

    test(
      'team registration holds the whole team and blocks double booking',
      () async {
        final c = await boot();
        final e = upcoming(c);
        await c
            .read(eventRepo)
            .save(
              c.read(eventMapProvider)[e.id]!.copyWith(teamMin: 2, teamMax: 3),
            );
        await settle();
        final actions = c.read(guestActionsProvider);
        const mate = TeamMember(name: 'Ravi', email: 'Ravi@gmail.com');

        await expectLater(
          actions.register(fresh(c, e.id), asha, teamName: 'Bytes'),
          throwsStateError,
        );
        final reg = await actions.register(
          fresh(c, e.id),
          asha,
          teamName: 'Bytes',
          members: [mate],
        );
        await settle();
        expect(reg.size, 2);
        expect(reg.members.single.email, 'ravi@gmail.com');
        expect(reg.emails, ['asha@gmail.com', 'ravi@gmail.com']);

        // A teammate is on it already, so can't join a second team.
        await expectLater(
          actions.register(
            fresh(c, e.id),
            const GuestProfile(name: 'New', email: 'new@gmail.com'),
            teamName: 'Other',
            members: [
              const TeamMember(name: 'Ravi K', email: 'ravi@gmail.com'),
            ],
          ),
          throwsA(
            isA<StateError>().having(
              (x) => x.message,
              'message',
              contains('already registered'),
            ),
          ),
        );
        await expectLater(
          actions.register(
            fresh(c, e.id),
            ravi,
            teamName: 'Solo?',
            members: [const TeamMember(name: 'Zed', email: 'z@gmail.com')],
          ),
          throwsStateError,
        );
        expect(c.read(myRegistrationProvider(e.id))?.teamName, 'Bytes');
      },
    );

    test('finished and members-only events refuse guests', () async {
      final c = await boot();
      final past = c
          .read(publicEventsProvider)
          .firstWhere((e) => e.event.isPast());
      await expectLater(
        c.read(guestActionsProvider).register(past, asha),
        throwsStateError,
      );

      final e = upcoming(c);
      await c
          .read(eventRepo)
          .save(c.read(eventMapProvider)[e.id]!.copyWith(isPublic: false));
      await settle();
      expect(
        c.read(publicEventsProvider).map((x) => x.id),
        isNot(contains(e.id)),
      );
      await expectLater(
        c
            .read(guestActionsProvider)
            .register(PublicEvent.of(c.read(eventMapProvider)[e.id]!), asha),
        throwsStateError,
      );
    });
  });

  group('visitor screens', () {
    Future<ProviderContainer> open(WidgetTester tester, Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Future<void> load(String family, List<String> files) async {
        final l = FontLoader(family);
        for (final f in files) {
          l.addFont(rootBundle.load('assets/fonts/$f'));
        }
        await l.load();
      }

      await load('Bricolage', [
        'BricolageGrotesque-600.ttf',
        'BricolageGrotesque-700.ttf',
        'BricolageGrotesque-800.ttf',
      ]);
      await load('Figtree', [
        'Figtree-400.ttf',
        'Figtree-500.ttf',
        'Figtree-600.ttf',
        'Figtree-700.ttf',
        'Figtree-800.ttf',
      ]);
      SharedPreferences.setMockInitialValues({});
      final store = await LocalStore.open();
      await Seed.run(store);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [localStoreProvider.overrideWithValue(store)],
          child: const SocietyApp(),
        ),
      );
      await tester.pumpAndSettle();
      return ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
    }

    for (final size in [const Size(430, 932), const Size(1280, 900)]) {
      testWidgets(
        'visitor can browse, register and reach member login at ${size.width.toInt()}px',
        (tester) async {
          final c = await open(tester, size);
          final router = c.read(routerProvider);

          // Lands on the public home, not the login form.
          expect(router.state.matchedLocation, '/welcome');
          expect(find.text('Member login'), findsOneWidget);
          expect(tester.takeException(), isNull);

          for (final path in ['/welcome/study', '/welcome/play', '/welcome']) {
            router.go(path);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: path);
          }

          // Private pages bounce back to the public home.
          router.go('/funds');
          await tester.pumpAndSettle();
          expect(router.state.matchedLocation, '/welcome');

          // Every public event opens.
          for (final e in c.read(publicEventsProvider)) {
            router.go('/welcome/events/${e.id}');
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: e.id);
          }

          // Register through the UI.
          final e = c
              .read(publicEventsProvider)
              .firstWhere((x) => !x.event.isPast());
          router.go('/welcome/events/${e.id}');
          await tester.pumpAndSettle();
          await tester.tap(find.byType(FilledButton).last);
          await tester.pumpAndSettle();
          await tester.enterText(find.byType(TextFormField).at(0), 'Asha Rao');
          await tester.enterText(
            find.byType(TextFormField).at(1),
            'asha@gmail.com',
          );
          await tester.tap(
            find.widgetWithText(FilledButton, 'Confirm my seat'),
          );
          await tester.pumpAndSettle();
          expect(find.text('You’re registered'), findsOneWidget);
          expect(c.read(eventRegistrationsProvider(e.id)), hasLength(1));

          // Member login leads to the sign-in form, then into the panel.
          router.go('/welcome');
          await tester.pumpAndSettle();
          await tester.tap(find.text('Member login'));
          await tester.pumpAndSettle();
          expect(router.state.matchedLocation, '/login');
          await tester.tap(find.text('Continue with Google'));
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byType(TextField).last,
            '2305318@kiit.ac.in',
          );
          await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
          await tester.pumpAndSettle();
          expect(router.state.matchedLocation, '/home');

          // The game is also reachable from inside.
          router.go('/play');
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          // Signing out returns to the public home.
          await c.read(authActionsProvider).signOut();
          await tester.pumpAndSettle();
          expect(router.state.matchedLocation, '/welcome');
        },
      );
    }

    testWidgets('a team registers through the form and the leader can cancel', (
      tester,
    ) async {
      final c = await open(tester, const Size(430, 932));
      c.listen(registrationsProvider, (_, _) {});
      final router = c.read(routerProvider);
      final e = c
          .read(publicEventsProvider)
          .firstWhere((x) => !x.event.isPast())
          .event;
      await c
          .read(eventRepo)
          .save(
            c.read(eventMapProvider)[e.id]!.copyWith(teamMin: 2, teamMax: 3),
          );
      await tester.pumpAndSettle();

      router.go('/welcome/events/${e.id}');
      await tester.pumpAndSettle();
      expect(find.text('Teams of 2 to 3'), findsWidgets);
      await tester.tap(find.byType(FilledButton).last);
      await tester.pumpAndSettle();
      expect(find.text('Register your team'), findsOneWidget);
      expect(find.text('Teammate 1'), findsOneWidget);

      // Submitting empty shows what's missing instead of registering.
      await tester.tap(find.widgetWithText(FilledButton, 'Register team'));
      await tester.pumpAndSettle();
      expect(find.text('Give your team a name.'), findsWidgets);
      expect(c.read(eventRegistrationsProvider(e.id)), isEmpty);

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Bytes');
      await tester.enterText(fields.at(1), 'Asha Rao');
      await tester.enterText(fields.at(2), 'asha@gmail.com');
      await tester.enterText(fields.at(5), 'Ravi K');
      await tester.enterText(fields.at(6), 'ravi@gmail.com');
      await tester.tap(find.widgetWithText(FilledButton, 'Register team'));
      await tester.pumpAndSettle();

      final regs = c.read(eventRegistrationsProvider(e.id));
      expect(regs, hasLength(1));
      expect(regs.single.members.single.name, 'Ravi K');
      expect(find.text('Team Bytes is registered'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('snake plays from the Play tab and pauses when you leave', (
      tester,
    ) async {
      final c = await open(tester, const Size(430, 932));
      final router = c.read(routerProvider);
      router.go('/welcome/play');
      await tester.pumpAndSettle();
      expect(find.text('Ready?'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Play'));
      await tester.pump();
      expect(find.text('Ready?'), findsNothing);
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull);

      // The on-screen arrows steer the snake.
      await tester.tap(find.bySemanticsLabel('Up'));
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull);

      // Switching tab pauses it rather than leaving it running unseen.
      router.go('/welcome');
      await tester.pumpAndSettle();
      router.go('/welcome/play');
      await tester.pumpAndSettle();
      expect(find.text('Paused'), findsOneWidget);
    });
  });
}

extension on GuestProfile {
  GuestProfile copyWithName(String n) =>
      GuestProfile(name: n, email: email, rollNo: rollNo, college: college);
}
