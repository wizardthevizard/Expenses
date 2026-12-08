import 'package:flutter/material.dart';

import '../core/dates.dart';
import '../core/money.dart';
import '../data/repo.dart';
import '../ui/pickers.dart';
import '../ui/tokens.dart';
import '../ui/widgets.dart';

/// Sheet to set "I had ₹X on <date>". From then on the balance is that amount
/// plus money in (income, borrowed, paid back to you) minus money out
/// (expenses, EMIs, lent, paid back by you).
Future<void> editBalanceStart(BuildContext context) async {
  final current = await Repo.i.balanceStart();
  if (!context.mounted) return;
  final amount = TextEditingController(
      text: current == null ? '' : (current.amount / 100).toStringAsFixed(current.amount % 100 == 0 ? 0 : 2));
  var from = current?.from ?? dayStart(DateTime.now());
  final action = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, setSt) => Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(sheet).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Starting balance', style: T.title),
          const SizedBox(height: 6),
          Text(
            'How much money you had at the start of a day. Tabs adds everything that came in and takes off '
            'everything that went out from that day on.',
            style: T.label.copyWith(height: 1.4),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: amount,
            autofocus: current == null,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: T.body,
            decoration: fieldDecoration('I had', prefix: '₹ ', hint: '10096.75'),
          ),
          const SizedBox(height: 10),
          PickerField(
            label: 'At the start of',
            value: fullDate(from),
            onTap: () async {
              final d = await pickDate(sheet, from, last: DateTime.now());
              if (d != null) setSt(() => from = d);
            },
          ),
          const SizedBox(height: 6),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Text('Entries from this day onwards are counted, including ones on the day itself.', style: T.small),
          ),
          const SizedBox(height: 14),
          Row(children: [
            if (current != null) ...[
              Expanded(child: PillButton(label: 'Remove', primary: false, onTap: () => Navigator.pop(sheet, 'remove'))),
              const SizedBox(width: 8),
            ],
            Expanded(child: PillButton(label: 'Save', onTap: () => Navigator.pop(sheet, 'save'))),
          ]),
        ]),
      ),
    ),
  );
  if (action == 'remove') {
    await Repo.i.setBalanceStart(null, from);
    return;
  }
  if (action != 'save') return;
  final v = parsePaise(amount.text);
  if (v == null) {
    if (context.mounted) toast(context, 'Enter an amount');
    return;
  }
  await Repo.i.setBalanceStart(v, from);
  final now = await Repo.i.currentBalance();
  if (context.mounted && now != null) toast(context, 'Balance now ${inr(now)}');
}
