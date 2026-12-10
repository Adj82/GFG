import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_theme.dart';
import '../core/utils/errors.dart';
import '../data/providers.dart';
import '../domain/actions/people_actions.dart';
import 'router.dart';

export 'env.dart';

class ThemeModeController extends Notifier<ThemeMode> {
  static const _key = 'themeMode';

  @override
  ThemeMode build() {
    final saved = ref.read(localStoreProvider).setting(_key);
    return ThemeMode.values.firstWhere(
      (m) => m.name == saved,
      orElse: () => ThemeMode.system,
    );
  }

  void set(ThemeMode mode) {
    state = mode;
    ref.read(localStoreProvider).setSetting(_key, mode.name);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(
  ThemeModeController.new,
);

/// For messages that are not tied to one screen (a failed sign-in after a
/// redirect, for example).
final appMessenger = GlobalKey<ScaffoldMessengerState>();

class SocietyApp extends ConsumerWidget {
  const SocietyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final mode = ref.watch(themeModeProvider);
    // Finish every sign-in, including one that came back from a web redirect.
    ref.listen(authUserIdProvider, (prev, next) {
      if (next == null || next == prev) return;
      // A refusal is shown on the sign-in screen (signInErrorProvider).
      ref.read(authActionsProvider).completeSignIn().catchError((Object e) {
        if (ref.read(signInErrorProvider) == null) {
          appMessenger.currentState?.showSnackBar(
            SnackBar(content: Text(friendlyError(e))),
          );
        }
      });
    });
    return MaterialApp.router(
      scaffoldMessengerKey: appMessenger,
      title: 'SocietyOS · GFG KIIT',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: mode,
      routerConfig: router,
      builder: (context, child) {
        final dark = Theme.of(context).brightness == Brightness.dark;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
          child: child!,
        );
      },
    );
  }
}
