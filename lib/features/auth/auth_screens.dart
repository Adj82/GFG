import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/errors.dart';
import '../../core/widgets/basics.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/page.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../data/seed/seed.dart';
import '../../domain/actions/people_actions.dart';

/// Split layout on wide screens: brand slab on the left, form on the right.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({super.key, required this.child, this.showBack = false});

  final Widget child;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final p = context.palette;
    return Scaffold(
      body: SafeArea(
        child: wide
            ? Row(
                children: [
                  const Expanded(child: _BrandSlab(tall: true)),
                  Expanded(
                    child: Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(Gap.xxl),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 420),
                          child: child,
                        ),
                      ),
                    ),
                  ),
                ],
              )
            : CustomScrollView(
                slivers: [
                  const SliverToBoxAdapter(child: _BrandSlab()),
                  SliverToBoxAdapter(
                    child: Container(
                      decoration: BoxDecoration(
                        color: p.background,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(Radii.xl),
                        ),
                      ),
                      transform: Matrix4.translationValues(0, -Gap.xl, 0),
                      padding: const EdgeInsets.fromLTRB(
                        Gap.page,
                        Gap.xl + Gap.lg,
                        Gap.page,
                        Gap.xxl,
                      ),
                      child: ContentWidth(max: 460, child: child),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _BrandSlab extends ConsumerWidget {
  const _BrandSlab({this.tall = false});

  final bool tall;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final org = ref.watch(organizationProvider);
    return Container(
      color: p.forest,
      padding: EdgeInsets.fromLTRB(
        Gap.page + 4,
        tall ? Gap.xxl : Gap.xl,
        Gap.page + 4,
        tall ? Gap.xxl : Gap.xxl + Gap.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: tall
            ? MainAxisAlignment.spaceBetween
            : MainAxisAlignment.start,
        mainAxisSize: tall ? MainAxisSize.max : MainAxisSize.min,
        children: [
          Row(
            children: [
              // After a refused sign-in the history is gone, so "back" goes
              // to the public home instead of disappearing.
              if (context.canPop() ||
                  GoRouterState.of(context).matchedLocation != '/welcome') ...[
                IconButton(
                  tooltip: 'Back',
                  onPressed: () =>
                      context.canPop() ? context.pop() : context.go('/welcome'),
                  icon: Icon(Icons.arrow_back_rounded, color: p.onForest),
                  style: IconButton.styleFrom(
                    backgroundColor: p.onForest.withValues(alpha: 0.1),
                  ),
                ),
                const SizedBox(width: Gap.md),
              ],
              const BrandMark(size: 40, onDark: true),
              const SizedBox(width: Gap.md),
              Text(
                'SocietyOS',
                style: context.text.titleLarge?.copyWith(color: p.onForest),
              ),
            ],
          ),
          if (!tall) const SizedBox(height: Gap.xl) else const Spacer(),
          Text(
            'Run the chapter,\nnot the group chats.',
            style: context.text.displaySmall?.copyWith(
              color: p.onForest,
              fontSize: tall ? 44 : 30,
            ),
          ),
          const SizedBox(height: Gap.md),
          Text(
            '${org?.name ?? 'GFG KIIT Student Chapter'}. Tasks, events, funds and handover in one place.',
            style: context.text.bodyLarge?.copyWith(
              color: p.onForest.withValues(alpha: 0.75),
            ),
          ),
          SizedBox(height: tall ? Gap.xxl : Gap.xl),
          const FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: GridTexture(),
          ),
          if (tall) const Spacer(),
        ],
      ),
    );
  }
}

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  var _busy = false;
  String? _error;

  /// [demoEmail] is used only by the sample-data build (tests, offline demo).
  Future<void> _google([String? demoEmail]) async {
    var simulated = demoEmail;
    if (kDemoMode && simulated == null) {
      // No real Google here: ask which account to pretend to use.
      simulated = await askDemoGoogleEmail(context);
      if (simulated == null) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(authActionsProvider)
          .signInWithGoogle(simulatedEmail: simulated);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final org = ref.watch(organizationProvider);
    final error = _error ?? ref.watch(signInErrorProvider);
    return AuthScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Sign in', style: context.text.headlineLarge),
          const SizedBox(height: 4),
          Text(
            'Use your @${org?.emailDomain ?? 'kiit.ac.in'} Google account.',
            style: context.text.bodyMedium?.copyWith(color: p.inkMuted),
          ),
          const SizedBox(height: Gap.xl),
          FilledButton.icon(
            onPressed: _busy ? null : _google,
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2.2),
                  )
                : const Icon(Icons.login_rounded),
            label: const Text('Continue with Google'),
          ),
          if (error != null) ...[
            const SizedBox(height: Gap.md),
            _ErrorBanner(error),
          ],
          const SizedBox(height: Gap.lg),
          Panel(
            color: p.greenTint,
            borderColor: Colors.transparent,
            child: Row(
              children: [
                Icon(Icons.group_add_rounded, color: p.greenStrong),
                const SizedBox(width: Gap.md),
                Expanded(
                  child: Text(
                    org?.recruitmentOpen == false
                        ? 'New here? Joining is closed right now.'
                        : 'New here? Continue with Google, then pick a domain to request.',
                    style: context.text.bodySmall,
                  ),
                ),
              ],
            ),
          ),
          if (kDemoMode) ...[
            const SizedBox(height: Gap.xl),
            Text('Demo accounts', style: context.text.titleSmall),
            const SizedBox(height: 2),
            Text(
              'Sample data only. Tap one to sign in.',
              style: context.text.bodySmall,
            ),
            const SizedBox(height: Gap.md),
            Wrap(
              spacing: Gap.sm,
              runSpacing: Gap.sm,
              children: [
                for (final a in Seed.demoAccounts)
                  ActionChip(
                    label: Text(a.label),
                    onPressed: _busy ? null : () => _google(a.email),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(Gap.md),
      decoration: BoxDecoration(
        color: p.redTint,
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline_rounded, color: p.red, size: 20),
          const SizedBox(width: Gap.sm),
          Expanded(
            child: Text(
              message,
              style: context.text.bodyMedium?.copyWith(color: p.red),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shown after sign-in when the account isn't active yet (or any more).
class AccountStatusScreen extends ConsumerWidget {
  const AccountStatusScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentMemberProvider);
    final domains = ref.watch(domainMapProvider);
    final app = me == null
        ? null
        : ref
              .watch(applicationsProvider)
              .where((a) => a.memberId == me.id)
              .firstOrNull;
    final p = context.palette;

    final (icon, title, message) = switch (me?.status) {
      MemberStatus.pending => (
        Icons.hourglass_top_rounded,
        'Your request is with the ${domains[me!.domainId]?.name ?? ''} lead and the core team',
        app?.stage == ApplicationStage.interview
            ? 'You’re invited to an interview${app?.interviewAt == null ? '' : ' — see the time below'}. We’ll notify you once there’s a decision.'
            : 'You’ll get access as soon as a lead accepts your request. This usually takes a few days.',
      ),
      MemberStatus.rejected => (
        Icons.do_not_disturb_on_outlined,
        'Your request wasn’t accepted this time',
        'Thanks for applying. If you’d like to be reconsidered, talk to a domain lead or the core team.',
      ),
      MemberStatus.disabled => (
        Icons.lock_outline_rounded,
        'This account is suspended',
        'Access is closed, either because your term ended or the core team suspended it. Your history is kept safe. Contact the core team if this looks wrong.',
      ),
      _ => (
        Icons.help_outline_rounded,
        'Account not found',
        'Sign out and try again.',
      ),
    };

    return AuthScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EmptyState(icon: icon, title: title, message: message, compact: true),
          if (app != null && me?.status == MemberStatus.pending) ...[
            Panel(
              child: Column(
                children: [
                  InfoRow(
                    icon: Icons.workspaces_rounded,
                    label: 'Domain',
                    value: domains[app.domainId]?.name ?? '',
                  ),
                  InfoRow(
                    icon: Icons.timeline_rounded,
                    label: 'Status',
                    value: app.stage.label,
                  ),
                  if (app.interviewAt != null)
                    InfoRow(
                      icon: Icons.event_available_rounded,
                      label: 'Interview',
                      value: _fmtDate(app.interviewAt!),
                    ),
                ],
              ),
            ),
            const SizedBox(height: Gap.lg),
          ],
          OutlinedButton.icon(
            onPressed: () => ref.read(authActionsProvider).signOut(),
            icon: Icon(Icons.logout_rounded, color: p.ink),
            label: const Text('Sign out'),
          ),
        ],
      ),
    );
  }

  String _fmtDate(DateTime d) {
    const m = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    return '${d.day} ${m[d.month - 1]}, $h:${d.minute.toString().padLeft(2, '0')} ${d.hour >= 12 ? 'PM' : 'AM'}';
  }
}

class NotFoundScreen extends StatelessWidget {
  const NotFoundScreen({super.key, required this.location});

  final String location;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: Center(
        child: EmptyState(
          icon: Icons.explore_off_rounded,
          title: 'That page doesn’t exist',
          message: 'The link may be old or mistyped.',
          actionLabel: 'Go home',
          onAction: () => context.go('/home'),
        ),
      ),
    );
  }
}

/// Demo only: stands in for Google's account picker.
Future<String?> askDemoGoogleEmail(BuildContext context) {
  final controller = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Pretend Google account'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Demo mode has no real Google. Type the account to sign in with, for example 2105101@kiit.ac.in. Anything outside kiit.ac.in is refused, as it will be for real.',
          ),
          const SizedBox(height: Gap.md),
          TextField(
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'Google email'),
            onSubmitted: (v) => Navigator.pop(c, v),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(c, controller.text),
          child: const Text('Continue'),
        ),
      ],
    ),
  );
}

/// Between signing in and knowing who you are.
class SessionSplash extends StatelessWidget {
  const SessionSplash({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          BrandMark(size: 56),
          SizedBox(height: Gap.xl),
          SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(strokeWidth: 3),
          ),
        ],
      ),
    ),
  );
}
