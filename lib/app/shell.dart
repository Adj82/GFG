import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/app_theme.dart';
import '../core/theme/palette.dart';
import '../core/widgets/brand.dart';
import '../data/derived.dart';
import '../data/providers.dart';
import '../domain/expense_rules.dart';

/// Width from which the side panel replaces the bottom bar.
const kRailBreakpoint = 840.0;

class _Dest {
  const _Dest(this.label, this.icon, this.selectedIcon, {this.onPhone = true});
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  /// Phones have room for five tabs; the rest live under More there.
  final bool onPhone;
}

/// One per branch of the shell route, in the same order (see router.dart).
const _dests = [
  _Dest('Home', Icons.home_outlined, Icons.home_rounded),
  _Dest(
    'Tasks',
    Icons.check_circle_outline_rounded,
    Icons.check_circle_rounded,
  ),
  _Dest('Events', Icons.event_outlined, Icons.event_rounded),
  _Dest(
    'Announcements',
    Icons.campaign_outlined,
    Icons.campaign_rounded,
    onPhone: false,
  ),
  _Dest(
    'Meetings',
    Icons.groups_outlined,
    Icons.groups_rounded,
    onPhone: false,
  ),
  _Dest(
    'Funds',
    Icons.account_balance_wallet_outlined,
    Icons.account_balance_wallet_rounded,
  ),
  _Dest('More', Icons.grid_view_outlined, Icons.grid_view_rounded),
];

/// Announcements this person hasn't read yet. Drives that tab's badge.
final unreadAnnouncementsProvider = Provider<int>((ref) {
  final me = ref.watch(authUserIdProvider);
  return ref
      .watch(visibleAnnouncementsProvider)
      .where((x) => !x.readBy.contains(me))
      .length;
});

/// Number of expenses waiting on the signed-in person. Drives the Funds badge.
final pendingApprovalsProvider = Provider<int>((ref) {
  final a = ref.watch(accessProvider);
  if (a == null) return 0;
  return ref
      .watch(expensesProvider)
      .where((e) => ExpenseRules.canAct(a, e))
      .length;
});

final unreadNoticesProvider = Provider<int>((ref) {
  final me = ref.watch(authUserIdProvider);
  return ref
      .watch(noticesProvider)
      .where((n) => n.recipientId == me && !n.read)
      .length;
});

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  void _go(int i) =>
      shell.goBranch(i, initialLocation: i == shell.currentIndex);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final wide = MediaQuery.sizeOf(context).width >= kRailBreakpoint;
    final pending = ref.watch(pendingApprovalsProvider);
    final unreadPosts = ref.watch(unreadAnnouncementsProvider);
    final org = ref.watch(organizationProvider);

    Widget icon(int i, bool selected) {
      final d = _dests[i];
      final base = Icon(selected ? d.selectedIcon : d.icon);
      final count = switch (d.label) {
        'Funds' => pending,
        'Announcements' => unreadPosts,
        _ => 0,
      };
      if (count > 0) {
        return Badge(
          label: Text('$count'),
          backgroundColor: d.label == 'Funds' ? p.red : p.green,
          textColor: Colors.white,
          child: base,
        );
      }
      return base;
    }

    // Phones show five tabs; Announcements and Meetings sit under More there,
    // so those two pages keep More highlighted.
    final phone = [
      for (var i = 0; i < _dests.length; i++)
        if (_dests[i].onPhone) i,
    ];
    final phoneSelected = phone.contains(shell.currentIndex)
        ? phone.indexOf(shell.currentIndex)
        : phone.length - 1;

    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              extended: MediaQuery.sizeOf(context).width >= 1100,
              selectedIndex: shell.currentIndex,
              onDestinationSelected: _go,
              minExtendedWidth: 208,
              leading: Padding(
                padding: const EdgeInsets.symmetric(vertical: Gap.lg),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const BrandMark(size: 40),
                    if (MediaQuery.sizeOf(context).width >= 1100) ...[
                      const SizedBox(width: Gap.md),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('SocietyOS', style: context.text.titleMedium),
                          Text(
                            org?.shortName ?? '',
                            style: context.text.bodySmall,
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              destinations: [
                for (var i = 0; i < _dests.length; i++)
                  NavigationRailDestination(
                    icon: icon(i, false),
                    selectedIcon: icon(i, true),
                    label: Text(_dests[i].label),
                  ),
              ],
            ),
            VerticalDivider(width: 1, color: p.line),
            Expanded(child: shell),
          ],
        ),
      );
    }

    return Scaffold(
      body: shell,
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: p.line)),
        ),
        child: NavigationBar(
          selectedIndex: phoneSelected,
          onDestinationSelected: (n) => _go(phone[n]),
          destinations: [
            for (final i in phone)
              NavigationDestination(
                icon: icon(i, false),
                selectedIcon: icon(i, true),
                label: _dests[i].label,
              ),
          ],
        ),
      ),
    );
  }
}

/// Used by screens inside the shell that want the top-right inbox + search.
class TopActions extends ConsumerWidget {
  const TopActions({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadNoticesProvider);
    final p = context.palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Search',
          icon: const Icon(Icons.search_rounded),
          onPressed: () => context.push('/search'),
        ),
        IconButton(
          tooltip: unread == 0 ? 'Inbox' : 'Inbox, $unread unread',
          icon: Badge(
            isLabelVisible: unread > 0,
            label: Text('$unread'),
            backgroundColor: p.red,
            textColor: Colors.white,
            child: const Icon(Icons.notifications_none_rounded),
          ),
          onPressed: () => context.push('/inbox'),
        ),
      ],
    );
  }
}
