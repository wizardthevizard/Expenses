import 'package:flutter/material.dart';

import '../core/dates.dart';
import '../core/money.dart';
import '../data/models.dart';
import '../data/native.dart';
import '../data/repo.dart';
import '../domain/loans.dart';
import '../sms/sms_ingest.dart';
import '../ui/tokens.dart';
import '../ui/widgets.dart';
import 'add_txn.dart';
import 'loans.dart';
import 'review.dart';
import 'settings.dart';
import 'balance.dart';
import 'goals.dart';
import 'recap.dart';
import 'sms_setup.dart';
import 'transactions.dart';

class _HomeData {
  final int monthSpend;
  final int budget;
  final List<int> week;
  final int theyOwe;
  final int iOwe;
  final int drafts;
  final DateTime? nextEmi;
  final bool hasLoans;
  final List<Txn> recent;
  final Map<int, Person> people;
  final Map<int, Category> cats;
  final bool smsOn;
  final bool hide;
  final int? balance;
  final BalanceCheck? check;
  final int? cash;
  final List<Goal> goals;
  final DateTime? recap; // last month, shown early in the month until dismissed
  const _HomeData(this.monthSpend, this.budget, this.week, this.theyOwe, this.iOwe, this.drafts, this.nextEmi, this.hasLoans,
      this.recent, this.people, this.cats, this.smsOn, this.hide, this.balance, this.check, this.cash, this.goals, this.recap);
}

Future<_HomeData> _load() async {
  final r = Repo.i;
  final now = DateTime.now();
  final spend = await r.spendBetween(monthStart(now), nextMonthStart(now));
  final budget = await r.getInt('monthly_budget') ?? 0;
  final week = await r.dailySpend(7);
  final bal = await r.balances();
  var they = 0, i = 0;
  for (final b in bal.values) {
    if (b.net > 0) they += b.net;
    if (b.net < 0) i += -b.net;
  }
  final drafts = await r.draftCount();
  DateTime? next;
  final loans = await allLoanStatus();
  for (final l in loans) {
    if (l.loan.closed || l.loan.direction != 'taken') continue;
    final n = l.next;
    if (n != null && (next == null || n.due.isBefore(next))) next = n.due;
  }
  final last = DateTime(now.year, now.month - 1);
  DateTime? recap;
  if (now.day <= 7 && !await r.getBool('recap_seen_${last.year}${last.month}') && await r.spendCount(last, monthStart(now)) > 0) {
    recap = last;
  }
  return _HomeData(spend, budget, week, they, i, drafts, next, loans.isNotEmpty, await r.recent(limit: 6),
      await r.peopleById(), await r.categoriesById(), await r.getBool(SmsIngest.enabledKey) && await Native.hasSmsPermission(), await r.getBool('hide_amounts'), await r.currentBalance(),
      await r.balanceCheck(), await r.cashSeparate() ? await r.cashBalance() : null, (await r.goals()).where((g) => !g.done).toList(), recap);
}

class HomeScreen extends StatelessWidget {
  final ValueChanged<int> onOpenTab;
  const HomeScreen({super.key, required this.onOpenTab});

  void _push(BuildContext context, Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));

  @override
  Widget build(BuildContext context) {
    return Live<_HomeData>(
      load: _load,
      builder: (context, d) {
        final now = DateTime.now();
        final pct = d.budget > 0 ? (d.monthSpend * 100 / d.budget).round() : null;
        final pace = d.budget > 0 ? d.budget ~/ daysInMonth(now) : null;
        String m(int v) => d.hide ? '₹ ••••' : inr(v);
        return RefreshIndicator(
          color: C.white,
          backgroundColor: C.raised,
          onRefresh: () async {
            await SmsIngest.scan();
            Repo.i.notifyChanged();
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
            children: [
              if (d.recap != null) ...[
                Panel(
                  radius: R.card,
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                  child: Row(children: [
                    const Icon(Icons.auto_graph, color: C.text, size: 22),
                    const SizedBox(width: 12),
                    Expanded(
                      child: InkWell(
                        onTap: () => _push(context, RecapScreen(month: d.recap!)),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Your ${monthsLong[d.recap!.month - 1]} recap', style: T.bodyStrong),
                          const Text('Where the money went, and how it compares', style: T.small),
                        ]),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Dismiss',
                      icon: const Icon(Icons.close, size: 18, color: C.muted),
                      onPressed: () => Repo.i.setBool('recap_seen_${d.recap!.year}${d.recap!.month}', true),
                    ),
                  ]),
                ),
                const SizedBox(height: 12),
              ],
              Panel(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Icon(Icons.calendar_today_outlined, size: 16, color: C.muted),
                    const SizedBox(width: 8),
                    Text(monthsLong[now.month - 1], style: T.body.copyWith(fontSize: 16, color: const Color(0xFFA3A3A0))),
                    const SizedBox(width: 6),
                    Text('Day ${now.day}', style: T.bodyStrong.copyWith(fontSize: 16)),
                    const Spacer(),
                    RoundButton(
                      icon: d.hide ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                      tooltip: d.hide ? 'Show amounts' : 'Hide amounts',
                      onTap: () => Repo.i.setBool('hide_amounts', !d.hide),
                    ),
                    const SizedBox(width: 8),
                    RoundButton(icon: Icons.tune, tooltip: 'Settings', onTap: () => _push(context, const SettingsScreen())),
                  ]),
                  const SizedBox(height: 14),
                  const Text('Spent this month', style: T.label),
                  const SizedBox(height: 4),
                  GestureDetector(
                    onTap: () => _push(context, const TransactionsScreen()),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(m(d.monthSpend), style: T.display(60)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  InkWell(
                    borderRadius: BorderRadius.circular(R.tile),
                    onTap: () => d.balance == null ? editBalanceStart(context) : _push(context, const BalanceScreen()),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: C.field,
                        borderRadius: BorderRadius.circular(R.tile),
                        border: Border.all(color: const Color(0xFF262626)),
                      ),
                      child: Row(children: [
                        const Icon(Icons.account_balance_wallet_outlined, size: 18, color: C.textSecondary),
                        const SizedBox(width: 10),
                        Expanded(child: Text(d.cash != null ? 'In the bank' : 'Balance now', style: T.body)),
                        if (d.check != null && !d.check!.matches) ...[
                          const Icon(Icons.error_outline, size: 16, color: C.textSecondary),
                          const SizedBox(width: 6),
                        ],
                        Text(
                          d.balance == null ? 'Set starting balance' : m(d.balance!),
                          style: d.balance == null ? T.label : T.amountStrong.copyWith(fontSize: 17),
                        ),
                      ]),
                    ),
                  ),
                  if (d.cash != null) ...[
                    const SizedBox(height: 8),
                    InkWell(
                      borderRadius: BorderRadius.circular(R.tile),
                      onTap: () => _push(context, const BalanceScreen()),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: C.field,
                          borderRadius: BorderRadius.circular(R.tile),
                          border: Border.all(color: const Color(0xFF262626)),
                        ),
                        child: Row(children: [
                          const Icon(Icons.payments_outlined, size: 18, color: C.textSecondary),
                          const SizedBox(width: 10),
                          const Expanded(child: Text('Cash in hand', style: T.body)),
                          Text(m(d.cash!), style: T.amountStrong.copyWith(fontSize: 17)),
                        ]),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                      child: Text(
                        pct != null ? (d.hide ? '$pct% of budget' : '$pct% of ${inr(d.budget)} budget') : 'No budget set',
                        style: T.label,
                      ),
                    ),
                    const Text('Last 7 days', style: T.label),
                  ]),
                  const SizedBox(height: 14),
                  if (!d.hide) WeekBars(values: d.week, pace: pace) else const SizedBox(height: 8),
                  const SizedBox(height: 16),
                  ToggleRow(
                    icon: Icons.mail_outline,
                    label: 'Auto-capture SMS',
                    sub: d.smsOn ? null : 'Reads bank SMS on this phone only',
                    value: d.smsOn,
                    onChanged: (v) async {
                      if (v) {
                        await _push2(context, const SmsSetupScreen());
                      } else {
                        await Repo.i.setBool(SmsIngest.enabledKey, false);
                      }
                    },
                  ),
                ]),
              ),
              if (d.check != null && !d.check!.matches && !d.hide) ...[
                const SizedBox(height: 12),
                BalanceCheckCard(check: d.check),
              ],
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: StatTile(
                    icon: Icons.south,
                    label: "You'll get",
                    value: m(d.theyOwe),
                    onTap: () => onOpenTab(2),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: StatTile(icon: Icons.north, label: 'You owe', value: m(d.iOwe), onTap: () => onOpenTab(2)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: StatTile(
                    icon: Icons.checklist,
                    label: 'Review',
                    value: d.drafts == 0 ? 'All done' : '${d.drafts} new',
                    highlight: d.drafts > 0,
                    onTap: () => _push(context, const ReviewScreen()),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: StatTile(
                    icon: Icons.account_balance_outlined,
                    label: 'Next EMI',
                    value: d.nextEmi != null ? dayMonth(d.nextEmi!) : (d.hasLoans ? 'None' : 'Add loan'),
                    onTap: () => _push(context, const LoansScreen()),
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              _GoalsRow(goals: d.goals, hide: d.hide),
              SectionHeader('Recent', action: 'See all', onAction: () => _push(context, const TransactionsScreen())),
              if (d.recent.isEmpty)
                const Panel(
                  radius: R.card,
                  child: EmptyNote('Nothing yet. Tap + to add an expense, or turn on SMS capture.', icon: Icons.receipt_long_outlined),
                )
              else
                RowsCard(children: [
                  for (final t in d.recent)
                    TxnRow(
                      t: t,
                      people: d.people,
                      cats: d.cats,
                      showDate: true,
                      hideAmount: d.hide,
                      onTap: () => _push(context, AddTxnScreen(existing: t)),
                    ),
                ]),
            ],
          ),
        );
      },
    );
  }

  Future<void> _push2(BuildContext context, Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
}

class _GoalsRow extends StatelessWidget {
  final List<Goal> goals;
  final bool hide;
  const _GoalsRow({required this.goals, required this.hide});

  @override
  Widget build(BuildContext context) {
    final saved = goals.fold<int>(0, (a, g) => a + g.saved);
    final target = goals.fold<int>(0, (a, g) => a + g.target);
    final pct = target == 0 ? 0.0 : (saved / target).clamp(0, 1).toDouble();
    return InkWell(
      borderRadius: BorderRadius.circular(R.card),
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GoalsScreen())),
      child: Panel(
        radius: R.card,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.flag_outlined, size: 20, color: C.textSecondary),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                goals.isEmpty ? 'Savings goals' : (goals.length == 1 ? goals.first.name : '${goals.length} savings goals'),
                style: T.body,
              ),
            ),
            Text(
              goals.isEmpty ? 'Start one' : (hide ? '${(pct * 100).round()}%' : '${inr(saved)} of ${inr(target)}'),
              style: goals.isEmpty ? T.label : T.amount,
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right, color: C.muted, size: 20),
          ]),
          if (goals.isNotEmpty) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: pct, minHeight: 6, color: C.text, backgroundColor: C.border),
            ),
          ],
        ]),
      ),
    );
  }
}
