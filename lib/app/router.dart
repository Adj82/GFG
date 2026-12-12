import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/models/models.dart';
import '../data/providers.dart';
import '../features/analytics/analytics_screen.dart';
import '../features/announcements/announcements_screen.dart';
import '../features/auth/auth_screens.dart';
import '../features/auth/join_screen.dart';
import '../features/events/checkin_screens.dart';
import '../features/events/event_detail_screen.dart';
import '../features/events/events_screen.dart';
import '../features/funds/approvals_screen.dart';
import '../features/funds/expense_detail_screen.dart';
import '../features/funds/funds_screen.dart';
import '../features/guest/guest_event_screen.dart';
import '../features/guest/guest_events_screen.dart';
import '../features/guest/guest_shell.dart';
import '../features/guest/play_screen.dart';
import '../features/guest/study_screen.dart';
import '../features/handover/handover_screen.dart';
import '../features/home/home_screen.dart';
import '../features/inbox/inbox_screen.dart';
import '../features/meetings/meeting_detail_screen.dart';
import '../features/domains/domains_screen.dart';
import '../features/meetings/meetings_screen.dart';
import '../features/more/more_screen.dart';
import '../features/people/member_screen.dart';
import '../features/people/people_screen.dart';
import '../features/people/requests_screens.dart';
import '../features/profile/edit_profile_screen.dart';
import '../features/search/search_screen.dart';
import '../features/settings/settings_screens.dart';
import '../features/tasks/task_detail_screen.dart';
import '../features/tasks/tasks_screen.dart';
import '../features/vault/vault_screen.dart';
import 'shell.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

const _public = {'/login', '/join'};

/// The visitor area: events, study help and the game. Open to anyone who
/// isn't signed in; members are sent to their own panel instead.
bool _isGuestArea(String loc) =>
    loc == '/welcome' || loc.startsWith('/welcome/');

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier(0);
  ref.onDispose(refresh.dispose);
  ref.listen(authUserIdProvider, (_, _) => refresh.value++);
  ref.listen(sessionLoadingProvider, (_, _) => refresh.value++);
  ref.listen(currentMemberProvider, (a, b) {
    if (a?.status != b?.status || (a == null) != (b == null)) {
      refresh.value++;
    }
  });

  GoRoute detail(
    String path,
    Widget Function(GoRouterState s) build, {
    List<RouteBase> routes = const [],
  }) => GoRoute(
    path: path,
    parentNavigatorKey: rootNavigatorKey,
    builder: (context, s) => build(s),
    routes: routes,
  );

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/home',
    refreshListenable: refresh,
    redirect: (context, state) {
      final loc = state.matchedLocation;
      final uid = ref.read(authUserIdProvider);
      final me = ref.read(currentMemberProvider);
      final isPublic = _public.contains(loc) || _isGuestArea(loc);

      if (uid == null) {
        if (isPublic) return null;
        // Turned away mid sign-in: back to the sign-in screen, which says why.
        return loc == '/loading' || ref.read(signInErrorProvider) != null
            ? '/login'
            : '/welcome';
      }
      if (ref.read(sessionLoadingProvider)) {
        return loc == '/loading' ? null : '/loading';
      }
      // Signed in with Google but no record yet: straight to the join form.
      if (me == null) return loc == '/join' ? null : '/join';
      if (me.status != MemberStatus.active) {
        return loc == '/status' ? null : '/status';
      }
      if (isPublic || loc == '/status' || loc == '/loading') {
        return '/home';
      }
      return null;
    },
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => GuestShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/welcome',
                builder: (_, _) => const GuestEventsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/welcome/study',
                builder: (_, _) => const StudyScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/welcome/play',
                builder: (_, _) => const PlayScreen(),
              ),
            ],
          ),
        ],
      ),
      detail(
        '/welcome/events/:id',
        (s) => GuestEventScreen(eventId: s.pathParameters['id']!),
      ),
      GoRoute(path: '/loading', builder: (_, _) => const SessionSplash()),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/join', builder: (_, _) => const JoinScreen()),
      GoRoute(path: '/status', builder: (_, _) => const AccountStatusScreen()),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/home', builder: (_, _) => const HomeScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/tasks',
                builder: (_, _) => const TasksScreen(),
                routes: [
                  detail(
                    ':id',
                    (s) => TaskDetailScreen(taskId: s.pathParameters['id']!),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/events',
                builder: (_, _) => const EventsScreen(),
                routes: [
                  detail(
                    ':id',
                    (s) => EventDetailScreen(eventId: s.pathParameters['id']!),
                    routes: [
                      detail(
                        'host',
                        (s) =>
                            CheckInHostScreen(eventId: s.pathParameters['id']!),
                      ),
                      detail(
                        'check-in',
                        (s) => CheckInScreen(eventId: s.pathParameters['id']!),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/announcements',
                builder: (_, _) => const AnnouncementsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/meetings',
                builder: (_, _) => const MeetingsScreen(),
                routes: [
                  detail(
                    ':id',
                    (s) =>
                        MeetingDetailScreen(meetingId: s.pathParameters['id']!),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/funds',
                builder: (_, _) => const FundsScreen(),
                routes: [
                  detail('approvals', (_) => const ApprovalsScreen()),
                  detail(
                    'expense/:id',
                    (s) =>
                        ExpenseDetailScreen(expenseId: s.pathParameters['id']!),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/more', builder: (_, _) => const MoreScreen()),
            ],
          ),
        ],
      ),
      detail('/inbox', (_) => const InboxScreen()),
      detail('/search', (_) => const SearchScreen()),
      detail(
        '/domains',
        (_) => const DomainsScreen(),
        routes: [
          detail(
            ':id',
            (s) => DomainDetailScreen(domainId: s.pathParameters['id']!),
          ),
        ],
      ),
      detail(
        '/people',
        (_) => const PeopleScreen(),
        routes: [
          detail(
            'requests',
            (_) => const RequestsScreen(),
            routes: [
              detail(
                ':id',
                (s) =>
                    RequestDetailScreen(applicationId: s.pathParameters['id']!),
              ),
            ],
          ),
          detail(':id', (s) => MemberScreen(memberId: s.pathParameters['id']!)),
        ],
      ),
      detail(
        '/profile',
        (_) => const MyProfileScreen(),
        routes: [detail('edit', (_) => const EditProfileScreen())],
      ),
      detail('/play', (_) => const MemberPlayScreen()),
      detail('/vault', (_) => const VaultScreen()),
      detail('/analytics', (_) => const AnalyticsScreen()),
      detail('/settings', (_) => const SettingsScreen()),
      detail('/audit', (_) => const AuditLogScreen()),
      detail('/handover', (_) => const HandoverScreen()),
    ],
    errorBuilder: (context, state) =>
        NotFoundScreen(location: state.uri.toString()),
  );
});
