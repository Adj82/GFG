import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/app.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/errors.dart';
import '../../core/widgets/basics.dart';
import '../../core/widgets/forms.dart';
import '../../core/widgets/icons.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../domain/actions/people_actions.dart';
import 'auth_screens.dart';

/// Member sign-up (doc §4): campus email, choose a domain, wait for approval.
class JoinScreen extends ConsumerStatefulWidget {
  const JoinScreen({super.key});

  @override
  ConsumerState<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends ConsumerState<JoinScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _branch = TextEditingController();
  final _why = TextEditingController();
  final _experience = TextEditingController();
  final _portfolio = TextEditingController();
  String? _domainId;
  int _year = 1;
  var _seeded = false;

  var _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _email, _branch, _why, _experience, _portfolio]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _google() async {
    String? simulated;
    if (kDemoMode) {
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

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (_domainId == null) {
      setState(() => _error = 'Pick the domain you want to join.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(authActionsProvider)
          .applyToJoin(
            name: _name.text,
            domainId: _domainId!,
            year: _year,
            branch: _branch.text,
            why: _why.text,
            experience: _experience.text,
            portfolio: _portfolio.text,
          );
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
    final domains = ref.watch(domainsProvider);
    final closed = org != null && !org.recruitmentOpen;
    final uid = ref.watch(authUserIdProvider);
    final googleEmail = ref.read(authRepositoryProvider).currentEmail;
    final signedIn = uid != null;
    if (signedIn && !_seeded) {
      _seeded = true;
      _email.text = googleEmail ?? '';
      final googleName = ref.read(authRepositoryProvider).currentName;
      if (_name.text.isEmpty && googleName != null) _name.text = googleName;
    }
    if (!signedIn) {
      return AuthScaffold(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Request to join', style: context.text.headlineLarge),
            const SizedBox(height: 4),
            Text(
              'First sign in with your @${org?.emailDomain ?? 'kiit.ac.in'} Google account, then pick a domain.',
              style: context.text.bodyMedium?.copyWith(color: p.inkMuted),
            ),
            const SizedBox(height: Gap.xl),
            FilledButton.icon(
              onPressed: _busy ? null : _google,
              icon: const Icon(Icons.login_rounded),
              label: const Text('Continue with Google'),
            ),
            if (_error != null) ...[
              const SizedBox(height: Gap.md),
              Text(_error!, style: TextStyle(color: p.red)),
            ],
          ],
        ),
      );
    }

    final setupProblem = ref.watch(setupProblemProvider).value;
    if (setupProblem != null) {
      return AuthScaffold(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            EmptyState(
              icon: Icons.build_circle_outlined,
              title: 'Almost there',
              message: setupProblem,
              compact: true,
            ),
            OutlinedButton(
              onPressed: () async {
                await ref.read(authActionsProvider).signOut();
                if (context.mounted) context.go('/login');
              },
              child: const Text('Sign out'),
            ),
          ],
        ),
      );
    }

    return AuthScaffold(
      child: closed
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const EmptyState(
                  icon: Icons.event_busy_rounded,
                  title: 'Joining is closed right now',
                  message:
                      'Induction opens at the start of each term. Follow the chapter’s announcements to catch the next one.',
                  compact: true,
                ),
                OutlinedButton(
                  onPressed: () => context.go('/login'),
                  child: const Text('Back to sign in'),
                ),
              ],
            )
          : Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () async {
                        if (signedIn) {
                          await ref.read(authActionsProvider).signOut();
                        }
                        if (context.mounted) context.go('/login');
                      },
                      icon: const Icon(Icons.arrow_back_rounded, size: 18),
                      label: Text(
                        signedIn ? 'Use a different account' : 'Sign in',
                      ),
                    ),
                  ),
                  Text('Request to join', style: context.text.headlineLarge),
                  const SizedBox(height: 4),
                  Text(
                    org?.recruitmentNote.isNotEmpty == true
                        ? org!.recruitmentNote
                        : 'Your domain lead and the core team will review your request.',
                    style: context.text.bodyMedium?.copyWith(color: p.inkMuted),
                  ),
                  const SizedBox(height: Gap.xl),
                  TextFormField(
                    controller: _name,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Full name',
                      prefixIcon: Icon(Icons.badge_outlined),
                    ),
                    validator: (v) => requiredText(v, 'Enter your name.'),
                  ),
                  const SizedBox(height: Gap.lg),
                  TextFormField(
                    controller: _email,
                    readOnly: true,
                    decoration: const InputDecoration(
                      labelText: 'Campus email',
                      prefixIcon: Icon(Icons.alternate_email_rounded),
                    ),
                  ),
                  const SizedBox(height: Gap.xl),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: _year,
                          decoration: const InputDecoration(labelText: 'Year'),
                          items: [
                            for (final y in [1, 2, 3, 4])
                              DropdownMenuItem(
                                value: y,
                                child: Text('Year $y'),
                              ),
                          ],
                          onChanged: (v) => setState(() => _year = v ?? 1),
                        ),
                      ),
                      const SizedBox(width: Gap.md),
                      Expanded(
                        child: TextFormField(
                          controller: _branch,
                          textCapitalization: TextCapitalization.characters,
                          decoration: const InputDecoration(
                            labelText: 'Branch',
                            hintText: 'CSE',
                          ),
                          validator: (v) => requiredText(v, 'Add your branch.'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Gap.xl),
                  DropdownButtonFormField<String>(
                    initialValue: _domainId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Which domain do you want to join?',
                      prefixIcon: Icon(Icons.hub_outlined),
                    ),
                    items: [
                      for (final dept in Department.values) ...[
                        DropdownMenuItem<String>(
                          enabled: false,
                          child: Text(
                            dept.label.toUpperCase(),
                            style: context.text.labelSmall?.copyWith(
                              color: p.inkFaint,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                        for (final d in domains.where(
                          (d) => d.department == dept,
                        ))
                          DropdownMenuItem<String>(
                            value: d.id,
                            child: Row(
                              children: [
                                Icon(AppIcons.domain(d.icon), size: 18),
                                const SizedBox(width: Gap.sm),
                                Flexible(
                                  child: Text(
                                    d.name,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ],
                    onChanged: (v) => setState(() => _domainId = v),
                    validator: (v) =>
                        v == null ? 'Pick the domain you want to join.' : null,
                  ),
                  const SizedBox(height: Gap.xl),
                  TextFormField(
                    controller: _why,
                    minLines: 3,
                    maxLines: 5,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Why do you want to join?',
                      alignLabelWithHint: true,
                    ),
                    validator: (v) => (v == null || v.trim().length < 20)
                        ? 'Write at least a couple of sentences.'
                        : null,
                  ),
                  const SizedBox(height: Gap.lg),
                  TextFormField(
                    controller: _experience,
                    minLines: 2,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'What have you built or learned? (optional)',
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: Gap.lg),
                  TextFormField(
                    controller: _portfolio,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'GitHub, portfolio or profile link (optional)',
                      prefixIcon: Icon(Icons.link_rounded),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: Gap.md),
                    Container(
                      padding: const EdgeInsets.all(Gap.md),
                      decoration: BoxDecoration(
                        color: p.redTint,
                        borderRadius: BorderRadius.circular(Radii.md),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            color: p.red,
                            size: 20,
                          ),
                          const SizedBox(width: Gap.sm),
                          Expanded(
                            child: Text(
                              _error!,
                              style: context.text.bodyMedium?.copyWith(
                                color: p.red,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: Gap.xl),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: _busy
                        ? SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.4,
                              color: p.inkMuted,
                            ),
                          )
                        : const Text('Send request'),
                  ),
                ],
              ),
            ),
    );
  }
}
