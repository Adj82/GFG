import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/palette.dart';
import '../../core/widgets/basics.dart';
import '../../core/widgets/forms.dart';
import '../../data/models/models.dart';
import '../../data/providers.dart';
import '../../domain/actions/people_actions.dart';
import '../../domain/default_roles.dart';

/// Hand your own seat (core position or domain lead) to someone else.
Future<void> showHandoverSheet(BuildContext context) =>
    showFormSheet<void>(context, builder: (_) => const _HandoverForm());

/// Core team: make someone the lead of [domain].
Future<void> showAppointLeadSheet(BuildContext context, Domain domain) =>
    showFormSheet<void>(
      context,
      builder: (_) => _AppointLeadForm(domain: domain),
    );

/// A searchable single-choice list of people.
class _PersonPicker extends StatefulWidget {
  const _PersonPicker({
    required this.people,
    required this.selected,
    required this.onChanged,
    required this.subtitleOf,
  });

  final List<Member> people;
  final String? selected;
  final ValueChanged<String> onChanged;
  final String Function(Member) subtitleOf;

  @override
  State<_PersonPicker> createState() => _PersonPickerState();
}

class _PersonPickerState extends State<_PersonPicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final q = _q.trim().toLowerCase();
    final shown = [
      for (final m in widget.people)
        if (q.isEmpty ||
            m.name.toLowerCase().contains(q) ||
            m.rollNo.toLowerCase().contains(q))
          m,
    ]..sort((a, b) => a.name.compareTo(b.name));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          decoration: const InputDecoration(
            labelText: 'Search by name or roll number',
            prefixIcon: Icon(Icons.search_rounded),
          ),
          onChanged: (v) => setState(() => _q = v),
        ),
        const SizedBox(height: Gap.sm),
        Container(
          height: 260,
          decoration: BoxDecoration(
            border: Border.all(color: p.line),
            borderRadius: BorderRadius.circular(12),
          ),
          child: shown.isEmpty
              ? const Center(child: Text('Nobody matches'))
              : ListView.builder(
                  itemCount: shown.length,
                  itemBuilder: (_, i) {
                    final m = shown[i];
                    final on = m.id == widget.selected;
                    return ListTile(
                      dense: true,
                      selected: on,
                      leading: Avatar(m.name, size: 32),
                      title: Text(m.name),
                      subtitle: Text(widget.subtitleOf(m)),
                      trailing: on
                          ? Icon(Icons.check_circle_rounded, color: p.green)
                          : null,
                      onTap: () => widget.onChanged(m.id),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _HandoverForm extends ConsumerStatefulWidget {
  const _HandoverForm();

  @override
  ConsumerState<_HandoverForm> createState() => _HandoverFormState();
}

class _HandoverFormState extends ConsumerState<_HandoverForm> {
  String? _to;

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(accessProvider)!;
    final roles = ref.watch(roleMapProvider);
    final domains = ref.watch(domainMapProvider);
    final roleName = roles[a.me.roleId]?.name ?? 'your position';
    final lead = !a.isCore;
    final people = [
      for (final m in ref.watch(activeMembersProvider))
        if (a.canHandOverTo(m)) m,
    ];
    final p = context.palette;
    return FormSheet(
      title: 'Hand over $roleName',
      subtitle: lead
          ? 'Pick a member of ${domains[a.me.domainId]?.name ?? 'your domain'}. '
                'They become lead right away and you stay on as a member.'
          : 'Pick any active member. They take over right away and you step '
                'down to a member of your domain.',
      submitLabel: 'Hand over',
      onSubmit: () async {
        final to = people.where((m) => m.id == _to).firstOrNull;
        if (to == null) {
          return Toast.show(context, 'Pick who takes over', error: true);
        }
        final ok = await confirmDialog(
          context,
          title: 'Hand over to ${to.name}?',
          message:
              '${to.name} becomes $roleName now and you become a member. '
              'You can’t undo this yourself — ${to.name}'
              '${lead ? ' or a core member' : ' or the President'} would have to give it back.',
          confirmLabel: 'Hand over',
          destructive: true,
        );
        if (!ok || !context.mounted) return;
        await ref.read(peopleActionsProvider).handOver(to);
        if (!context.mounted) return;
        Navigator.pop(context);
        context.go('/home');
        Toast.show(context, '${to.name} is now $roleName');
      },
      children: [
        _PersonPicker(
          people: people,
          selected: _to,
          onChanged: (id) => setState(() => _to = id),
          subtitleOf: (m) => [
            roles[m.roleId]?.name ?? m.roleId,
            if (domains[m.domainId] != null) domains[m.domainId]!.name,
          ].join(' · '),
        ),
        if (!lead)
          Text(
            'Your history is kept. Core seats can’t be swapped between core '
            'members, so the list shows members and domain leads.',
            style: context.text.bodySmall?.copyWith(color: p.inkMuted),
          ),
      ],
    );
  }
}

class _AppointLeadForm extends ConsumerStatefulWidget {
  const _AppointLeadForm({required this.domain});

  final Domain domain;

  @override
  ConsumerState<_AppointLeadForm> createState() => _AppointLeadFormState();
}

class _AppointLeadFormState extends ConsumerState<_AppointLeadForm> {
  String? _who;
  bool _replace = true;

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(accessProvider)!;
    final roles = ref.watch(roleMapProvider);
    final domains = ref.watch(domainMapProvider);
    final d = widget.domain;
    final all = ref.watch(activeMembersProvider);
    final current = [
      for (final m in all)
        if (m.roleId == DefaultRoles.domainLead && m.domainId == d.id) m,
    ];
    final people = [
      for (final m in all)
        if (a.canChangeRole(m) && !current.any((c) => c.id == m.id)) m,
    ];
    final picked = people.where((m) => m.id == _who).firstOrNull;
    final movesLead =
        picked != null &&
        picked.roleId == DefaultRoles.domainLead &&
        picked.domainId != d.id;
    final p = context.palette;
    return FormSheet(
      title: 'Lead of ${d.name}',
      subtitle: current.isEmpty
          ? 'This domain has no lead yet.'
          : 'Now: ${current.map((m) => m.name).join(', ')}',
      submitLabel: 'Make lead',
      onSubmit: () async {
        if (picked == null) {
          return Toast.show(context, 'Pick a member', error: true);
        }
        await ref
            .read(peopleActionsProvider)
            .appointLead(d, picked, replace: _replace);
        if (!context.mounted) return;
        Navigator.pop(context);
        Toast.show(context, '${picked.name} now leads ${d.name}');
      },
      children: [
        _PersonPicker(
          people: people,
          selected: _who,
          onChanged: (id) => setState(() => _who = id),
          subtitleOf: (m) => [
            roles[m.roleId]?.name ?? m.roleId,
            if (domains[m.domainId] != null) domains[m.domainId]!.name,
          ].join(' · '),
        ),
        if (current.isNotEmpty)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _replace,
            onChanged: (v) => setState(() => _replace = v),
            title: const Text('Replace the current lead'),
            subtitle: Text(
              _replace
                  ? '${current.map((m) => m.name).join(', ')} becomes a '
                        'member of ${d.name}.'
                  : 'Both lead ${d.name} together.',
            ),
          ),
        if (movesLead)
          Text(
            '${picked.name} currently leads '
            '${domains[picked.domainId]?.name ?? 'another domain'}. That '
            'domain will have no lead until you appoint one.',
            style: context.text.bodySmall?.copyWith(color: p.amber),
          ),
      ],
    );
  }
}
