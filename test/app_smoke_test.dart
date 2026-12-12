import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gfghub/app/app.dart';
import 'package:gfghub/app/router.dart';
import 'package:gfghub/data/local/local_store.dart';
import 'package:gfghub/data/providers.dart';
import 'package:gfghub/data/seed/seed.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _loadFonts() async {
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
}

void main() {
  Future<ProviderContainer> boot(
    WidgetTester tester,
    String email,
    Size size,
  ) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _loadFonts();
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
    // Signed-out visitors land on the public home; members use the login button.
    await tester.tap(find.text('Member login'));
    await tester.pumpAndSettle();
    // Through the real button; the demo build asks which account to use.
    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, email);
    await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    return ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
  }

  Future<void> visit(
    WidgetTester tester,
    ProviderContainer c,
    String path,
  ) async {
    c.read(routerProvider).go(path);
    await tester.pumpAndSettle();
    final err = tester.takeException();
    expect(err, isNull, reason: 'Route $path threw: $err');
  }

  for (final (who, email) in [
    ('President', '2105101@kiit.ac.in'),
    ('Member', '2305318@kiit.ac.in'),
    ('App Dev Lead', '2205211@kiit.ac.in'),
  ]) {
    for (final size in [const Size(430, 932), const Size(1280, 900)]) {
      testWidgets('$who walks every screen at ${size.width.toInt()}px', (
        tester,
      ) async {
        final c = await boot(tester, email, size);
        for (final path in [
          '/home',
          '/tasks',
          '/events',
          '/funds',
          '/more',
          '/funds/approvals',
          '/announcements',
          '/meetings',
          '/people',
          '/people/requests',
          '/vault',
          '/analytics',
          '/settings',
          '/audit',
          '/handover',
          '/domains',
          '/inbox',
          '/search',
          '/profile',
          '/profile/edit',
        ]) {
          await visit(tester, c, path);
        }
        final t = c.read(tasksProvider);
        final ev = c.read(eventsProvider);
        final ex = c.read(expensesProvider);
        final mt = c.read(meetingsProvider);
        final ap = c.read(applicationsProvider);
        for (final x in t.take(12)) {
          await visit(tester, c, '/tasks/${x.id}');
        }
        for (final e in ev) {
          await visit(tester, c, '/events/${e.id}');
        }
        if (ev.isNotEmpty) {
          await visit(tester, c, '/events/${ev.first.id}/check-in');
        }
        for (final e in ex) {
          await visit(tester, c, '/funds/expense/${e.id}');
        }
        for (final d in c.read(domainsProvider)) {
          await visit(tester, c, '/domains/${d.id}');
        }
        if (mt.isNotEmpty) await visit(tester, c, '/meetings/${mt.first.id}');
        if (ap.isNotEmpty) {
          await visit(tester, c, '/people/requests/${ap.first.id}');
        }
        await visit(
          tester,
          c,
          '/people/${c.read(activeMembersProvider).first.id}',
        );
      });
    }
  }

  testWidgets('side panel has Announcements and Meetings as tabs', (
    tester,
  ) async {
    final c = await boot(tester, '2305318@kiit.ac.in', const Size(1280, 900));
    expect(find.byType(NavigationRail), findsOneWidget);
    for (final label in [
      'Home',
      'Tasks',
      'Events',
      'Announcements',
      'Meetings',
    ]) {
      expect(
        find.descendant(
          of: find.byType(NavigationRail),
          matching: find.text(label),
        ),
        findsOneWidget,
        reason: label,
      );
    }
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationRail),
        matching: find.text('Meetings'),
      ),
    );
    await tester.pumpAndSettle();
    expect(c.read(routerProvider).state.uri.path, '/meetings');
    expect(find.byType(NavigationRail), findsOneWidget);
    // More no longer repeats them.
    await visit(tester, c, '/more');
    expect(find.text('Updates from your leads'), findsNothing);
  });

  testWidgets('on a phone they stay under More and the bar keeps five tabs', (
    tester,
  ) async {
    final c = await boot(tester, '2305318@kiit.ac.in', const Size(430, 932));
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationDestination), findsNWidgets(5));
    await visit(tester, c, '/more');
    await tester.tap(find.text('Announcements'));
    await tester.pumpAndSettle();
    expect(c.read(routerProvider).state.uri.path, '/announcements');
    expect(find.byType(NavigationBar), findsOneWidget);
  });
}
