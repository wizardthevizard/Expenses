import 'package:flutter/material.dart';

import '../core/dates.dart';
import '../core/money.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../ui/tokens.dart';
import '../ui/widgets.dart';
import 'add_txn.dart';

class _FD {
  final List<Txn> txns;
  final Map<int, Person> people;
  final Map<int, Category> cats;
  const _FD(this.txns, this.people, this.cats);
}

/// Payments in one category, or made for one person, in a month.
class FilteredTxnsScreen extends StatefulWidget {
  final String title;
  final DateTime month;
  final int? categoryId;
  final bool uncategorised;
  final int? forPersonId;
  const FilteredTxnsScreen({
    super.key,
    required this.title,
    required this.month,
    this.categoryId,
    this.uncategorised = false,
    this.forPersonId,
  });

  @override
  State<FilteredTxnsScreen> createState() => _FilteredTxnsScreenState();
}

class _FilteredTxnsScreenState extends State<FilteredTxnsScreen> {
  late DateTime _month = monthStart(widget.month);

  Future<_FD> _load() async => _FD(
        await Repo.i.spendingFiltered(_month, nextMonthStart(_month),
            categoryId: widget.categoryId, uncategorised: widget.uncategorised, forPersonId: widget.forPersonId),
        await Repo.i.peopleById(),
        await Repo.i.categoriesById(),
      );

  @override
  Widget build(BuildContext context) {
    final isCurrent = _month == monthStart(DateTime.now());
    return Scaffold(
      backgroundColor: C.ground,
      body: SafeArea(
        child: Column(children: [
          ScreenHeader(widget.title),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(children: [
              RoundButton(
                icon: Icons.chevron_left,
                tooltip: 'Previous month',
                size: 44,
                onTap: () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
              ),
              Expanded(child: Text('${monthsLong[_month.month - 1]} ${_month.year}', textAlign: TextAlign.center, style: T.section)),
              RoundButton(
                icon: Icons.chevron_right,
                tooltip: 'Next month',
                size: 44,
                onTap: isCurrent ? null : () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
              ),
            ]),
          ),
          Expanded(
            child: Live<_FD>(
              load: _load,
              builder: (context, d) {
                final total = d.txns.fold<int>(0, (a, t) => a + t.amount);
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                  children: [
                    Panel(
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            const Text('Total', style: T.label),
                            Text(inr(total), style: T.display(40)),
                          ]),
                        ),
                        Text('${d.txns.length} payment${d.txns.length == 1 ? '' : 's'}', style: T.label),
                      ]),
                    ),
                    const SizedBox(height: 12),
                    if (d.txns.isEmpty)
                      const Panel(radius: R.card, child: EmptyNote('Nothing here this month.'))
                    else
                      RowsCard(children: [
                        for (final t in d.txns)
                          TxnRow(
                            t: t,
                            people: d.people,
                            cats: d.cats,
                            showDate: true,
                            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AddTxnScreen(existing: t))),
                          ),
                      ]),
                  ],
                );
              },
            ),
          ),
        ]),
      ),
    );
  }
}
