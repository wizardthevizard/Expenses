import 'package:flutter/material.dart';

import '../core/dates.dart';
import '../core/money.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../ui/pickers.dart';
import '../ui/tokens.dart';
import '../ui/widgets.dart';

/// Savings goals: money you set aside (on paper) for something.
class GoalsScreen extends StatelessWidget {
  const GoalsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.ground,
      body: SafeArea(
        child: Column(children: [
          ScreenHeader('Savings goals', actions: [
            RoundButton(icon: Icons.add, tooltip: 'New goal', onTap: () => editGoal(context, null)),
          ]),
          Expanded(
            child: Live<List<Goal>>(
              load: () => Repo.i.goals(),
              builder: (context, goals) {
                if (goals.isEmpty) {
                  return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
                    const Panel(
                      radius: R.card,
                      child: EmptyNote(
                        'Save up for something: a phone, a trip, a fund for emergencies. '
                        "Add money to a goal whenever you put some aside; it stays in your account but is shown as set aside.",
                        icon: Icons.flag_outlined,
                      ),
                    ),
                    const SizedBox(height: 12),
                    PillButton(label: 'New goal', icon: Icons.add, onTap: () => editGoal(context, null)),
                  ]);
                }
                final active = goals.where((g) => !g.done).toList();
                final done = goals.where((g) => g.done).toList();
                return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
                  for (final g in active) ...[_GoalCard(goal: g), const SizedBox(height: 10)],
                  if (done.isNotEmpty) ...[
                    const SectionHeader('Reached'),
                    for (final g in done) ...[_GoalCard(goal: g), const SizedBox(height: 10)],
                  ],
                ]);
              },
            ),
          ),
        ]),
      ),
    );
  }
}

class _GoalCard extends StatelessWidget {
  final Goal goal;
  const _GoalCard({required this.goal});

  @override
  Widget build(BuildContext context) {
    final g = goal;
    final per = g.perMonth(DateTime.now());
    return InkWell(
      borderRadius: BorderRadius.circular(R.card),
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => GoalDetailScreen(goalId: g.id!))),
      child: Panel(
        radius: R.card,
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(g.name, style: T.bodyStrong)),
            Text('${(g.progress * 100).round()}%', style: T.label),
          ]),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(value: g.progress, minHeight: 8, color: C.text, backgroundColor: C.border),
          ),
          const SizedBox(height: 10),
          Text(
            g.done
                ? 'Reached · ${inr(g.saved)}'
                : '${inr(g.saved)} of ${inr(g.target)}'
                    '${g.deadline != null ? ' · by ${fullDate(g.deadline!)}' : ''}'
                    '${per != null ? ' · ${inr(per)}/month to get there' : ''}',
            style: T.label,
          ),
        ]),
      ),
    );
  }
}

class GoalDetailScreen extends StatelessWidget {
  final int goalId;
  const GoalDetailScreen({super.key, required this.goalId});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.ground,
      body: SafeArea(
        child: Live<(Goal?, List<GoalMove>)>(
          load: () async => (await Repo.i.goal(goalId), await Repo.i.goalMoves(goalId)),
          builder: (context, d) {
            final g = d.$1;
            if (g == null) return const Column(children: [ScreenHeader('Goal')]);
            final per = g.perMonth(DateTime.now());
            return Column(children: [
              ScreenHeader(g.name, actions: [
                RoundButton(icon: Icons.edit_outlined, tooltip: 'Edit goal', onTap: () => editGoal(context, g)),
              ]),
              Expanded(
                child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
                  Panel(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Saved', style: T.label),
                      const SizedBox(height: 4),
                      FittedBox(fit: BoxFit.scaleDown, child: Text(inr(g.saved), style: T.display(52))),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(value: g.progress, minHeight: 8, color: C.text, backgroundColor: C.border),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        g.left == 0
                            ? 'Target of ${inr(g.target)} reached'
                            : '${inr(g.left)} to go of ${inr(g.target)}'
                                '${g.deadline != null ? ' · by ${fullDate(g.deadline!)}' : ''}',
                        style: T.label,
                      ),
                      if (per != null) ...[
                        const SizedBox(height: 2),
                        Text('Put aside ${inr(per)} a month to make it', style: T.label),
                      ],
                      const SizedBox(height: 16),
                      Row(children: [
                        Expanded(
                          child: PillButton(
                            label: 'Add money',
                            icon: Icons.add,
                            onTap: () async {
                              final a = await askAmount(context, 'Add to ${g.name}', save: 'Add');
                              if (a == null || a <= 0) return;
                              await Repo.i.addGoalMove(g.id!, a);
                              final now = await Repo.i.goal(g.id!);
                              if (now != null && !now.done && now.saved >= now.target && context.mounted) {
                                if (await confirm(context, 'Goal reached!', 'You saved ${inr(now.saved)} for ${now.name}. Mark it as reached?',
                                    yes: 'Mark reached')) {
                                  await Repo.i.saveGoal(Goal(
                                      id: now.id, name: now.name, target: now.target, deadline: now.deadline, createdAt: now.createdAt, done: true));
                                }
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: PillButton(
                            label: 'Take out',
                            primary: false,
                            onTap: g.saved <= 0
                                ? null
                                : () async {
                                    final a = await askAmount(context, 'Take out of ${g.name}',
                                        help: 'For when you spend from this goal or need the money back.', save: 'Take out');
                                    if (a == null || a <= 0) return;
                                    await Repo.i.addGoalMove(g.id!, -(a > g.saved ? g.saved : a));
                                  },
                          ),
                        ),
                      ]),
                    ]),
                  ),
                  const SectionHeader('History'),
                  if (d.$2.isEmpty)
                    const Panel(radius: R.card, child: EmptyNote('Nothing added yet.'))
                  else
                    RowsCard(children: [
                      for (final m in d.$2)
                        ListItem(
                          icon: m.amount >= 0 ? Icons.south : Icons.north,
                          title: '${m.amount >= 0 ? 'Added' : 'Took out'} ${inr(m.amount.abs())}',
                          value: relativeDay(m.at),
                          trailing: const Icon(Icons.close, size: 18, color: C.muted),
                          onTap: () async {
                            if (await confirm(context, 'Remove this entry?', 'The goal total changes back.', yes: 'Remove')) {
                              await Repo.i.deleteGoalMove(m.id!);
                            }
                          },
                        ),
                    ]),
                ]),
              ),
            ]);
          },
        ),
      ),
    );
  }
}

/// Create or edit a goal.
Future<void> editGoal(BuildContext context, Goal? g) async {
  final name = TextEditingController(text: g?.name ?? '');
  final target = TextEditingController(
      text: g == null ? '' : (g.target / 100).toStringAsFixed(g.target % 100 == 0 ? 0 : 2));
  DateTime? by = g?.deadline;
  var done = g?.done ?? false;
  final action = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, setSt) => Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(sheet).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(g == null ? 'New goal' : 'Edit goal', style: T.title),
          const SizedBox(height: 14),
          TextField(
            controller: name,
            autofocus: g == null,
            textCapitalization: TextCapitalization.sentences,
            style: T.body,
            decoration: fieldDecoration('What for', hint: 'New phone'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: target,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: T.body,
            decoration: fieldDecoration('Target', prefix: '₹ '),
          ),
          const SizedBox(height: 10),
          PickerField(
            label: 'By (optional)',
            value: by == null ? 'No date' : fullDate(by!),
            onTap: () async {
              final now = DateTime.now();
              final d = await pickDate(sheet, by ?? DateTime(now.year, now.month + 6, now.day), first: now, last: DateTime(now.year + 10));
              if (d != null) setSt(() => by = d);
            },
            onClear: by == null ? null : () => setSt(() => by = null),
          ),
          if (g != null) ...[
            const SizedBox(height: 8),
            ToggleRow(icon: Icons.flag_outlined, label: 'Reached', value: done, onChanged: (v) => setSt(() => done = v)),
          ],
          const SizedBox(height: 14),
          Row(children: [
            if (g != null) ...[
              Expanded(child: PillButton(label: 'Delete', primary: false, onTap: () => Navigator.pop(sheet, 'delete'))),
              const SizedBox(width: 8),
            ],
            Expanded(child: PillButton(label: 'Save', onTap: () => Navigator.pop(sheet, 'save'))),
          ]),
        ]),
      ),
    ),
  );
  if (action == 'delete' && g != null) {
    if (context.mounted && await confirm(context, 'Delete ${g.name}?', 'Its history goes too.')) {
      await Repo.i.deleteGoal(g.id!);
      if (context.mounted) Navigator.of(context).maybePop();
    }
    return;
  }
  if (action != 'save') return;
  final t = parsePaise(target.text);
  if (name.text.trim().isEmpty || t == null || t <= 0) {
    if (context.mounted) toast(context, 'Enter a name and a target');
    return;
  }
  await Repo.i.saveGoal(Goal(
    id: g?.id,
    name: name.text.trim(),
    target: t,
    deadline: by,
    createdAt: g?.createdAt ?? DateTime.now(),
    done: done,
  ));
}
