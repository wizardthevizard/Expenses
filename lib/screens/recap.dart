import 'package:flutter/material.dart';

import '../core/dates.dart';
import '../core/money.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../ui/tokens.dart';
import '../ui/widgets.dart';
import 'add_txn.dart';
import 'filtered_txns.dart';

class _RD {
  final int spent;
  final int prevSpent;
  final int income;
  final int count;
  final List<CategoryTotal> byCat;
  final Map<int, int> byFor;
  final Txn? biggest;
  final int owedToMe;
  final int fees;
  final List<Goal> goals;
  final int budget;
  final Map<int, Category> cats;
  final Map<int, Person> people;
  const _RD(this.spent, this.prevSpent, this.income, this.count, this.byCat, this.byFor, this.biggest, this.owedToMe, this.fees,
      this.goals, this.budget, this.cats, this.people);
}

/// One month at a glance: total, change, where it went, biggest payment,
/// money owed back, goals.
class RecapScreen extends StatelessWidget {
  final DateTime month;
  const RecapScreen({super.key, required this.month});

  Future<_RD> _load() async {
    final r = Repo.i;
    final s = monthStart(month);
    final e = nextMonthStart(month);
    final prev = DateTime(s.year, s.month - 1);
    final cats = await r.categoriesById();
    final byCat = await r.spendByCategory(s, e);
    final feeId = await r.categoryIdByIcon('fees');
    var owed = 0;
    for (final b in (await r.balances()).values) {
      if (b.net > 0) owed += b.net;
    }
    return _RD(
      await r.spendBetween(s, e),
      await r.spendBetween(prev, s),
      await r.incomeBetween(s, e),
      await r.spendCount(s, e),
      byCat,
      await r.spendByFor(s, e),
      await r.biggestSpend(s, e),
      owed,
      byCat.where((c) => c.categoryId != null && c.categoryId == feeId).fold<int>(0, (a, c) => a + c.total),
      (await r.goals()).where((g) => !g.done).toList(),
      await r.getInt('monthly_budget') ?? 0,
      cats,
      await r.peopleById(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final name = monthsLong[month.month - 1];
    // Opening the recap counts as seeing it (hides the card on Home).
    Repo.i.getBool('recap_seen_${month.year}${month.month}').then((seen) {
      if (!seen) Repo.i.setBool('recap_seen_${month.year}${month.month}', true);
    });
    return Scaffold(
      backgroundColor: C.ground,
      body: SafeArea(
        child: Column(children: [
          ScreenHeader('$name ${month.year}'),
          Expanded(
            child: Live<_RD>(
              load: _load,
              builder: (context, d) {
                final diff = d.spent - d.prevSpent;
                final days = monthStart(month) == monthStart(DateTime.now()) ? DateTime.now().day : daysInMonth(month);
                final maxCat = d.byCat.isEmpty ? 0 : d.byCat.first.total;
                final forTotal = d.byFor.values.fold<int>(0, (a, b) => a + b);
                String changeLine() {
                  if (d.prevSpent == 0) return 'Nothing to compare with last month';
                  final pct = (diff.abs() * 100 / d.prevSpent).round();
                  return diff == 0
                      ? 'Same as last month'
                      : '${diff > 0 ? '▲' : '▼'} ${inr(diff.abs())} ($pct%) ${diff > 0 ? 'more' : 'less'} than last month';
                }

                return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
                  Panel(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('You spent', style: T.label),
                      const SizedBox(height: 4),
                      FittedBox(fit: BoxFit.scaleDown, child: Text(inr(d.spent), style: T.display(56))),
                      const SizedBox(height: 6),
                      Text(changeLine(), style: T.label),
                      if (d.budget > 0) ...[
                        const SizedBox(height: 2),
                        Text(
                          d.spent <= d.budget
                              ? '${inr(d.budget - d.spent)} under your ${inr(d.budget)} budget'
                              : '${inr(d.spent - d.budget)} over your ${inr(d.budget)} budget',
                          style: T.label,
                        ),
                      ],
                      const SizedBox(height: 16),
                      Row(children: [
                        Expanded(child: StatTile(icon: Icons.south, label: 'Came in', value: inr(d.income))),
                        const SizedBox(width: 8),
                        Expanded(child: StatTile(icon: Icons.receipt_long_outlined, label: 'Payments', value: '${d.count}')),
                        const SizedBox(width: 8),
                        Expanded(child: StatTile(icon: Icons.today_outlined, label: 'Per day', value: inr(d.spent ~/ days))),
                      ]),
                    ]),
                  ),
                  if (d.byCat.isNotEmpty) ...[
                    const SectionHeader('Where it went'),
                    Panel(
                      radius: R.card,
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      child: Column(children: [
                        for (final c in d.byCat.take(6))
                          ShareBar(
                            label: d.cats[c.categoryId]?.name ?? 'Uncategorised',
                            value: c.total,
                            max: maxCat,
                            leading: CategoryBadge(iconFor(d.cats[c.categoryId]?.icon ?? 'other'), size: 34),
                            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) => FilteredTxnsScreen(
                                title: d.cats[c.categoryId]?.name ?? 'Uncategorised',
                                month: month,
                                categoryId: c.categoryId,
                                uncategorised: c.categoryId == null,
                              ),
                            )),
                          ),
                      ]),
                    ),
                  ],
                  if (d.biggest != null) ...[
                    const SectionHeader('Biggest payment'),
                    RowsCard(children: [
                      TxnRow(
                        t: d.biggest!,
                        people: d.people,
                        cats: d.cats,
                        showDate: true,
                        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AddTxnScreen(existing: d.biggest))),
                      ),
                    ]),
                  ],
                  const SectionHeader('Also'),
                  RowsCard(children: [
                    if (forTotal > 0)
                      ListItem(
                        icon: Icons.people_outline,
                        title: 'Spent for others',
                        value: [
                          for (final e in d.byFor.entries.take(3)) '${d.people[e.key]?.name ?? 'Someone'} ${inr(e.value)}',
                        ].join(' · '),
                        trailing: Text(inr(forTotal), style: T.amountStrong),
                      ),
                    ListItem(
                      icon: Icons.south_west,
                      title: 'Owed to you now',
                      value: d.owedToMe == 0 ? 'Nobody owes you anything' : 'Money people still have to pay back',
                      trailing: Text(inr(d.owedToMe), style: T.amountStrong),
                    ),
                    if (d.fees > 0)
                      ListItem(
                        icon: Icons.gavel_outlined,
                        title: 'Bank charges & fines',
                        value: 'Keep the minimum balance to avoid these',
                        trailing: Text(inr(d.fees), style: T.amountStrong),
                      ),
                    for (final g in d.goals)
                      ListItem(
                        icon: Icons.flag_outlined,
                        title: g.name,
                        value: '${(g.progress * 100).round()}% saved',
                        trailing: Text('${inr(g.saved)} / ${inr(g.target)}', style: T.amount),
                      ),
                  ]),
                ]);
              },
            ),
          ),
        ]),
      ),
    );
  }
}
