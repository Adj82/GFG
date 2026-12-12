import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// The pages that are tabs of the app shell. Opening one switches tab (and
/// keeps the side panel); everything else opens on top of the current page.
const _tabRoots = {
  '/home',
  '/tasks',
  '/events',
  '/announcements',
  '/meetings',
  '/funds',
  '/more',
};

void openRoute(BuildContext context, String route) =>
    _tabRoots.contains(route) ? context.go(route) : context.push(route);
