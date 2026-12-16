import 'package:flutter/material.dart';

import '../core/dates.dart';
import '../core/money.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../ui/tokens.dart';
import '../ui/widgets.dart';
import 'filtered_txns.dart';
import 'recap.dart';

class _ID {
  final int spent;
  final int income;
  final int prevSpent;
  final List<CategoryTotal> byCat;
  final Map<int, int> byFor;
  final List<int> months;
  final Map<int, Category> cats;
  final Map<int, Person> people;
  final int budget;
  final Map<int, int> catBudgets;
  const _ID(this.spent, this.income, this.prevSpent, this.byCat, this.byFor, this.months, this.cats, this.people, this.budget,
      this.catBudgets);
}

class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key});

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  DateTime _month = monthStart(DateTime.now());

  Future<_ID> _load() async {
    final r = Repo.i;
    final end = nextMonthStart(_month);
    final prev = DateTime(_month.year, _month.month - 1);
    return _ID(
      await r.spendBetween(_month, end),
      await r.incomeBetween(_month, end),
      await r.spendBetween(prev, _month),
      await r.spendByCategory(_month, end),
      await r.spendByFor(_month, end),
      await r.monthlySpend(6),
      await r.categoriesById(),
      await r.peopleById(),
      await r.getInt('monthly_budget') ?? 0,
      await r.categoryBudgets(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isCurrent = _month == monthStart(DateTime.now());
    return Live<_ID>(
      load: _load,
      builder: (context, d) {
        final diff = d.spent - d.prevSpent;
        final maxCat = d.byCat.isEmpty ? 0 : d.byCat.first.total;
        final maxFor = d.byFor.isEmpty ? 0 : d.byFor.values.reduce((a, b) => a > b ? a : b);
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
          children: [
            Row(children: [
              const Expanded(child: Text('Insights', style: T.title)),
              RoundButton(
                icon: Icons.auto_graph,
                tooltip: 'Month recap',
                size: 44,
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => RecapScreen(month: _month))),
              ),
              const SizedBox(width: 8),
              RoundButton(
                icon: Icons.chevron_left,
                tooltip: 'Previous month',
                size: 44,
                onTap: () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
              ),
              const SizedBox(width: 8),
              RoundButton(
                icon: Icons.chevron_right,
                tooltip: 'Next month',
                size: 44,
                onTap: isCurrent ? null : () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
              ),
            ]),
            const SizedBox(height: 14),
            Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${monthsLong[_month.month - 1]} ${_month.year}', style: T.label),
                const SizedBox(height: 4),
                FittedBox(fit: BoxFit.scaleDown, child: Text(inr(d.spent), style: T.display(52))),
                const SizedBox(height: 6),
                Text(
                  d.prevSpent == 0
                      ? 'Spent this month'
                      : '${diff >= 0 ? '▲' : '▼'} ${inr(diff.abs())} vs last month',
                  style: T.label,
                ),
                const SizedBox(height: 16),
                Row(children: [
                  Expanded(child: StatTile(icon: Icons.south, label: 'Income', value: inr(d.income))),
                  const SizedBox(width: 8),
                  Expanded(
                    child: StatTile(
                      icon: Icons.savings_outlined,
                      label: 'Budget left',
                      value: d.budget == 0 ? '—' : inr(d.budget - d.spent),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: StatTile(
                      icon: Icons.today_outlined,
                      label: 'Per day',
                      value: inr(d.spent ~/ (isCurrent ? DateTime.now().day : daysInMonth(_month))),
                    ),
                  ),
                ]),
              ]),
            ),
            const SectionHeader('Last 6 months'),
            Panel(radius: R.card, padding: const EdgeInsets.fromLTRB(16, 16, 16, 12), child: _MonthBars(values: d.months)),
            const SectionHeader('By category'),
            if (d.byCat.isEmpty)
              const Panel(radius: R.card, child: EmptyNote('No spending this month.'))
            else
              Panel(
                radius: R.card,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Column(children: [
                  for (final c in d.byCat)
                    ShareBar(
                      label: d.cats[c.categoryId]?.name ?? 'Uncategorised',
                      value: c.total,
                      max: maxCat,
                      leading: CategoryBadge(iconFor(d.cats[c.categoryId]?.icon ?? 'other'), size: 34),
                      budget: d.catBudgets[c.categoryId],
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => FilteredTxnsScreen(
                          title: d.cats[c.categoryId]?.name ?? 'Uncategorised',
                          month: _month,
                          categoryId: c.categoryId,
                          uncategorised: c.categoryId == null,
                        ),
                      )),
                    ),
                ]),
              ),
            if (d.byFor.isNotEmpty) ...[
              const SectionHeader('Spent for others'),
              Panel(
                radius: R.card,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Column(children: [
                  for (final e in d.byFor.entries)
                    ShareBar(
                      label: d.people[e.key]?.name ?? 'Someone',
                      value: e.value,
                      max: maxFor,
                      leading: Avatar(person: d.people[e.key], size: 34),
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => FilteredTxnsScreen(
                          title: 'Spent for ${d.people[e.key]?.name ?? 'someone'}',
                          month: _month,
                          forPersonId: e.key,
                        ),
                      )),
                    ),
                ]),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _MonthBars extends StatelessWidget {
  final List<int> values;
  const _MonthBars({required this.values});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final maxV = values.fold<int>(1, (a, b) => a > b ? a : b);
    const barMax = 90.0;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < values.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            child: Column(children: [
              Text(values[i] == 0 ? '' : inrCompact(values[i]), style: T.small.copyWith(fontSize: 11)),
              const SizedBox(height: 4),
              Container(
                height: (barMax * values[i] / maxV).clamp(3.0, barMax).toDouble(),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  gradient: i == values.length - 1 ? whiteGradient : warmGradient,
                ),
              ),
              const SizedBox(height: 6),
              Text(monthsShort[DateTime(now.year, now.month - (values.length - 1 - i)).month - 1], style: T.small),
            ]),
          ),
        ],
      ],
    );
  }
}
