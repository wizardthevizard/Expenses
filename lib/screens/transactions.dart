import 'package:flutter/material.dart';

import '../core/dates.dart';
import '../core/money.dart';
import '../data/csv_export.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../ui/tokens.dart';
import '../ui/widgets.dart';
import 'add_txn.dart';

class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TxData {
  final List<Txn> txns;
  final Map<int, Person> people;
  final Map<int, Category> cats;
  final int spent;
  final int income;
  const _TxData(this.txns, this.people, this.cats, this.spent, this.income);
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  DateTime _month = monthStart(DateTime.now());
  String _search = '';
  String? _kind;

  Future<_TxData> _load() async {
    final r = Repo.i;
    final end = nextMonthStart(_month);
    return _TxData(
      await r.txnsBetween(_month, end, search: _search, kind: _kind),
      await r.peopleById(),
      await r.categoriesById(),
      await r.spendBetween(_month, end),
      await r.incomeBetween(_month, end),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isCurrent = _month == monthStart(DateTime.now());
    return Scaffold(
      backgroundColor: C.ground,
      body: SafeArea(
        child: Column(children: [
          ScreenHeader('All entries', actions: [
            RoundButton(
              icon: Icons.file_download_outlined,
              tooltip: 'Export this month as CSV',
              onTap: () async {
                final ok = await CsvExport.save(
                    from: _month, to: nextMonthStart(_month), label: '${_month.year}-${two(_month.month)}');
                if (context.mounted) toast(context, ok ? 'CSV saved' : 'Export cancelled');
              },
            ),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Row(children: [
              RoundButton(
                icon: Icons.chevron_left,
                tooltip: 'Previous month',
                size: 44,
                onTap: () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
              ),
              Expanded(
                child: Text('${monthsLong[_month.month - 1]} ${_month.year}',
                    textAlign: TextAlign.center, style: T.section),
              ),
              RoundButton(
                icon: Icons.chevron_right,
                tooltip: 'Next month',
                size: 44,
                onTap: isCurrent ? null : () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              style: T.body,
              decoration: fieldDecoration('Search', hint: 'Note, merchant or #tag', suffix: const Icon(Icons.search, color: C.muted)),
              onChanged: (v) => setState(() => _search = v),
            ),
          ),
          SizedBox(
            height: 46,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                ChoiceChips<String?>(
                  options: const [null, TxnKind.expense, TxnKind.income, TxnKind.lend, TxnKind.borrow, TxnKind.repayIn, TxnKind.repayOut, TxnKind.emi],
                  selected: _kind,
                  label: (k) => k == null ? 'All' : TxnKind.label(k),
                  onSelected: (k) => setState(() => _kind = k),
                ),
              ],
            ),
          ),
          Expanded(
            child: Live<_TxData>(
              load: _load,
              builder: (context, d) => ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  Row(children: [
                    Expanded(child: StatTile(icon: Icons.north, label: 'Spent', value: inr(d.spent))),
                    const SizedBox(width: 8),
                    Expanded(child: StatTile(icon: Icons.south, label: 'Income', value: inr(d.income))),
                    const SizedBox(width: 8),
                    Expanded(child: StatTile(icon: Icons.receipt_long_outlined, label: 'Entries', value: '${d.txns.length}')),
                  ]),
                  const SizedBox(height: 12),
                  if (d.txns.isEmpty)
                    const Panel(radius: R.card, child: EmptyNote('No entries here.'))
                  else
                    ..._grouped(context, d),
                ],
              ),
            ),
          ),
        ]),
      ),
    );
  }

  List<Widget> _grouped(BuildContext context, _TxData d) {
    final out = <Widget>[];
    final byDay = <DateTime, List<Txn>>{};
    for (final t in d.txns) {
      byDay.putIfAbsent(dayStart(t.at), () => []).add(t);
    }
    for (final e in byDay.entries) {
      final dayOut = e.value.where((t) => t.kind == TxnKind.expense || t.kind == TxnKind.emi).fold<int>(0, (a, t) => a + t.amount);
      out.add(Padding(
        padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
        child: Row(children: [
          Expanded(child: Text(relativeDay(e.key), style: T.bodyStrong)),
          if (dayOut > 0) Text('−${inr(dayOut)}', style: T.label),
        ]),
      ));
      out.add(RowsCard(children: [
        for (final t in e.value)
          TxnRow(
            t: t,
            people: d.people,
            cats: d.cats,
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AddTxnScreen(existing: t))),
          ),
      ]));
    }
    return out;
  }
}
