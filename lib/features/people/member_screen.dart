import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/palette.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/basics.dart';
import '../../core/widgets/contribution_grid.dart';
import '../../core/widgets/forms.dart';
import '../../core/widgets/page.dart';
import '../../data/derived.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../domain/default_roles.dart';
import '../../domain/actions/people_actions.dart';
import '../../domain/activity.dart';

import 'handover_sheets.dart';

class MyProfileScreen extends ConsumerWidget {
  const MyProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = ref.watch(authUserIdProvider);
    if (id == null) return const SizedBox.shrink();
    return MemberScreen(memberId: id, mine: true);
  }
}

class MemberScreen extends ConsumerWidget {
  const MemberScreen({super.key, required this.memberId, this.mine = false});

  final String memberId;
  final bool mine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(accessProvider);
    final m = ref.watch(memberMapProvider)[memberId];
    if (a == null) return const SizedBox.shrink();
    if (m == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(
          child: EmptyState(
            icon: Icons.person_off_rounded,
            title: 'Member not found',
          ),
        ),
      );
    }
    final p = context.palette;
    final roles = ref.watch(roleMapProvider);
    final domains = ref.watch(domainMapProvider);
    final role = roles[m.roleId];
    final days = ref.watch(activityProvider(m.id));
    final events = ref.watch(attendedEventsProvider(m.id));
    final done = ref
        .watch(tasksProvider)
        .where(
          (t) => t.assigneeIds.contains(m.id) && t.status == TaskStatus.done,
        )
        .length;
    final streak = Activity.streak(days);
    final total = days.values.fold<int>(0, (s, v) => s + v);
    final canManage = a.canManageMember(m);
    final isMe = m.id == a.me.id;

    return AppPage(
      title: isMe ? 'My profile' : 'Profile',
      subtitle: isMe ? null : m.name,
      actions: [
        if (isMe)
          IconButton(
            tooltip: 'Edit profile',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => context.push('/profile/edit'),
          ),
      ],
      slivers: [
        PagePad(
          child: ContentWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Avatar(m.name, size: 72),
                    const SizedBox(width: Gap.lg),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(m.name, style: context.text.headlineSmall),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              if (role != null)
                                Pill(role.name, tone: Tone.green(context)),
                              if (domains[m.domainId] != null)
                                Pill(
                                  domains[m.domainId]!.name,
                                  tone: Tone.neutral(context),
                                ),
                              if (m.status == MemberStatus.disabled)
                                Pill(
                                  'Suspended / alumni',
                                  tone: Tone.amber(context),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (m.bio.isNotEmpty) ...[
                  const SizedBox(height: Gap.lg),
                  Text(
                    m.bio,
                    style: context.text.bodyLarge?.copyWith(
                      color: p.inkMuted,
                      height: 1.5,
                    ),
                  ),
                ],
                const SizedBox(height: Gap.xl),
                Row(
                  children: [
                    Expanded(
                      child: Panel(
                        child: Stat(value: '$streak', label: 'Day streak'),
                      ),
                    ),
                    const SizedBox(width: Gap.md),
                    Expanded(
                      child: Panel(
                        child: Stat(value: '$done', label: 'Tasks done'),
                      ),
                    ),
                    const SizedBox(width: Gap.md),
                    Expanded(
                      child: Panel(
                        child: Stat(value: '${events.length}', label: 'Events'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Gap.xl),
                Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$total contributions this term',
                        style: context.text.titleSmall,
                      ),
                      const SizedBox(height: Gap.md),
                      ContributionGrid(days: days),
                      const SizedBox(height: Gap.sm),
                      const Align(
                        alignment: Alignment.centerRight,
                        child: HeatLegend(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Gap.xl),
                Panel(
                  child: Column(
                    children: [
                      InfoRow(
                        icon: Icons.badge_outlined,
                        label: 'Roll number',
                        value: m.rollNo,
                      ),
                      InfoRow(
                        icon: Icons.mail_outline_rounded,
                        label: 'Email',
                        value: m.email,
                      ),
                      if (m.phone.isNotEmpty)
                        InfoRow(
                          icon: Icons.phone_outlined,
                          label: 'Phone',
                          value: m.phone,
                        ),
                      if (m.branch.isNotEmpty || m.year != null)
                        InfoRow(
                          icon: Icons.school_outlined,
                          label: 'Studying',
                          value: [
                            if (m.year != null) 'Year ${m.year}',
                            if (m.branch.isNotEmpty) m.branch,
                          ].join(' · '),
                        ),
                      if (m.github.isNotEmpty)
                        InfoRow(
                          icon: Icons.code_rounded,
                          label: 'GitHub',
                          value: m.github,
                          onTap: () => launchUrl(
                            Uri.parse(
                              m.github.startsWith('http')
                                  ? m.github
                                  : 'https://github.com/${m.github}',
                            ),
                          ),
                        ),
                      if (m.linkedin.isNotEmpty)
                        InfoRow(
                          icon: Icons.link_rounded,
                          label: 'LinkedIn',
                          value: m.linkedin,
                          onTap: () => launchUrl(
                            Uri.parse(
                              m.linkedin.startsWith('http')
                                  ? m.linkedin
                                  : 'https://linkedin.com/in/${m.linkedin}',
                            ),
                          ),
                        ),
                      InfoRow(
                        icon: Icons.calendar_today_outlined,
                        label: 'Joined',
                        value: Fmt.monthYear(m.joinedAt),
                      ),
                    ],
                  ),
                ),
                if (m.skills.isNotEmpty) ...[
                  const SizedBox(height: Gap.xl),
                  Text('Skills', style: context.text.titleMedium),
                  const SizedBox(height: Gap.md),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final s in m.skills)
                        Pill(s, tone: Tone.neutral(context)),
                    ],
                  ),
                ],
                if (m.history.isNotEmpty) ...[
                  const SizedBox(height: Gap.xl),
                  Text('Past roles', style: context.text.titleMedium),
                  const SizedBox(height: Gap.md),
                  Panel(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (var i = 0; i < m.history.length; i++) ...[
                          if (i > 0) Divider(color: p.line, height: 1),
                          ListTile(
                            leading: const Icon(Icons.history_rounded),
                            title: Text(
                              roles[m.history[i].roleId]?.name ??
                                  m.history[i].roleId,
                            ),
                            subtitle: Text(
                              '${m.history[i].term}${domains[m.history[i].domainId] == null ? '' : ' · ${domains[m.history[i].domainId]!.name}'}',
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                if (events.isNotEmpty) ...[
                  const SizedBox(height: Gap.xl),
                  Text('Events attended', style: context.text.titleMedium),
                  const SizedBox(height: Gap.md),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final e in events.take(12))
                        ActionChip(
                          label: Text(e.title),
                          onPressed: () => context.push('/events/${e.id}'),
                        ),
                    ],
                  ),
                ],
                if (isMe && a.canHandOver) ...[
                  const SizedBox(height: Gap.xl),
                  Text('Your position', style: context.text.titleMedium),
                  const SizedBox(height: Gap.md),
                  Panel(
                    padding: EdgeInsets.zero,
                    child: ListTile(
                      leading: const Icon(Icons.swap_horizontal_circle_rounded),
                      title: Text('Hand over ${role?.name ?? 'my position'}'),
                      subtitle: Text(
                        a.isCore
                            ? 'Pass your seat to any active member and step down to member.'
                            : 'Pass the lead to a member of your domain.',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => showHandoverSheet(context),
                    ),
                  ),
                ],
                if (canManage) ...[
                  const SizedBox(height: Gap.xl),
                  Text('Manage', style: context.text.titleMedium),
                  const SizedBox(height: Gap.md),
                  _ManageCard(member: m),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ManageCard extends ConsumerWidget {
  const _ManageCard({required this.member});

  final Member member;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(accessProvider)!;
    final p = context.palette;
    final acts = ref.read(peopleActionsProvider);
    final m = member;
    return Panel(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          if (a.canChangeRole(m))
            ListTile(
              leading: const Icon(Icons.swap_horiz_rounded),
              title: const Text('Change role'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => showFormSheet<void>(
                context,
                builder: (_) => _RoleForm(member: m),
              ),
            ),
          if (a.can(Permission.manageMembers)) ...[
            if (a.canChangeRole(m)) Divider(color: p.line, height: 1),
            ListTile(
              leading: const Icon(Icons.hub_outlined),
              title: const Text('Also leads'),
              subtitle: Text(
                m.leadOf.isEmpty
                    ? 'No extra domains'
                    : [
                        for (final id in m.leadOf)
                          ref.watch(domainMapProvider)[id]?.name ?? id,
                      ].join(', '),
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => showFormSheet<void>(
                context,
                builder: (_) => _LeadOfForm(member: m),
              ),
            ),
            Divider(color: p.line, height: 1),
          ],
          if (a.canSuspend(m))
            ListTile(
              leading: Icon(
                m.status == MemberStatus.disabled
                    ? Icons.lock_open_rounded
                    : Icons.block_rounded,
                color: m.status == MemberStatus.disabled ? null : p.red,
              ),
              title: Text(
                m.status == MemberStatus.disabled
                    ? 'Restore account'
                    : 'Suspend account',
                style: TextStyle(
                  color: m.status == MemberStatus.disabled ? null : p.red,
                ),
              ),
              subtitle: const Text('Blocks sign-in. History is always kept.'),
              onTap: () async {
                final off = m.status != MemberStatus.disabled;
                final ok = await confirmDialog(
                  context,
                  title: off ? 'Suspend ${m.name}?' : 'Restore ${m.name}?',
                  message: off
                      ? 'They are signed out and can’t sign back in until restored. Tasks, attendance and history stay.'
                      : 'They can sign in again.',
                  confirmLabel: off ? 'Suspend' : 'Restore',
                  destructive: off,
                );
                if (ok) await acts.setDisabled(m, off);
              },
            ),
        ],
      ),
    );
  }
}

class _RoleForm extends ConsumerStatefulWidget {
  const _RoleForm({required this.member});

  final Member member;

  @override
  ConsumerState<_RoleForm> createState() => _RoleFormState();
}

class _RoleFormState extends ConsumerState<_RoleForm> {
  late String _roleId = widget.member.roleId;
  late String? _domainId = widget.member.domainId;

  @override
  Widget build(BuildContext context) {
    final access = ref.watch(accessProvider)!;
    final roles =
        ref
            .watch(rolesProvider)
            .where((r) => access.canAssignRole(r.id))
            .toList()
          ..sort((a, b) => b.rank.compareTo(a.rank));
    final domains = ref.watch(domainsProvider);
    final domainMap = ref.watch(domainMapProvider);
    return FormSheet(
      title: 'Change role',
      subtitle: widget.member.name,
      submitLabel: 'Save role',
      onSubmit: () async {
        final dept =
            DefaultRoles.departmentOf(_roleId) ??
            domainMap[_domainId]?.department;
        await ref
            .read(peopleActionsProvider)
            .changeRole(
              widget.member,
              roleId: _roleId,
              domainId: _domainId,
              dept: dept,
            );
        if (!context.mounted) return;
        Navigator.pop(context);
        Toast.show(context, 'Role updated');
      },
      children: [
        DropdownButtonFormField<String>(
          initialValue: _roleId,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Role'),
          items: [
            for (final r in roles)
              DropdownMenuItem(value: r.id, child: Text(r.name)),
          ],
          onChanged: (v) => setState(() => _roleId = v ?? _roleId),
        ),
        DropdownButtonFormField<String?>(
          initialValue: _domainId,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Domain'),
          items: [
            const DropdownMenuItem(value: null, child: Text('No domain')),
            for (final d in domains)
              DropdownMenuItem(value: d.id, child: Text(d.name)),
          ],
          onChanged: (v) => setState(() => _domainId = v),
        ),
      ],
    );
  }
}

class _LeadOfForm extends ConsumerStatefulWidget {
  const _LeadOfForm({required this.member});

  final Member member;

  @override
  ConsumerState<_LeadOfForm> createState() => _LeadOfFormState();
}

class _LeadOfFormState extends ConsumerState<_LeadOfForm> {
  late final _picked = {...widget.member.leadOf};

  @override
  Widget build(BuildContext context) {
    final domains = ref.watch(domainsProvider);
    return FormSheet(
      title: 'Also leads',
      subtitle:
          '${widget.member.name} keeps their role and is shown as lead of these domains.',
      submitLabel: 'Save',
      onSubmit: () async {
        await ref.read(peopleActionsProvider).setLeadOf(widget.member, [
          for (final d in domains)
            if (_picked.contains(d.id)) d.id,
        ]);
        if (context.mounted) Navigator.pop(context);
      },
      children: [
        Wrap(
          spacing: Gap.sm,
          runSpacing: Gap.sm,
          children: [
            for (final d in domains)
              FilterChip(
                label: Text(d.name),
                selected: _picked.contains(d.id),
                onSelected: (on) => setState(
                  () => on ? _picked.add(d.id) : _picked.remove(d.id),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
