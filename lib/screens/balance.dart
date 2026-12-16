import 'package:flutter/material.dart';

import '../core/dates.dart';
import '../core/money.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../ui/pickers.dart';
import '../ui/tokens.dart';
import '../ui/widgets.dart';
import 'review.dart';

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

// ------------------------------------------------------------------ balance screen
class _BD {
  final int? balance;
  final ({int amount, DateTime from})? start;
  final BalanceCheck? check;
  final List<AccountBalance> accounts;
  final bool cashSeparate;
  final int? cash;
  final List<Adjustment> adjustments;
  final int goals;
  const _BD(this.balance, this.start, this.check, this.accounts, this.cashSeparate, this.cash, this.adjustments, this.goals);
}

Future<_BD> _loadBalance() async {
  final r = Repo.i;
  return _BD(await r.currentBalance(), await r.balanceStart(), await r.balanceCheck(), await r.accountBalances(),
      await r.cashSeparate(), await r.cashBalance(), await r.adjustments(), await r.savedForGoals());
}

String _when(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${relativeDay(d)}, $h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'am' : 'pm'}';
}

/// Balance, how it compares with the bank, each account, cash and adjustments.
class BalanceScreen extends StatelessWidget {
  const BalanceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.ground,
      body: SafeArea(
        child: Column(children: [
          const ScreenHeader('Balance'),
          Expanded(
            child: Live<_BD>(
              load: _loadBalance,
              builder: (context, d) => ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
                children: [
                  Panel(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(d.cashSeparate ? 'In the bank now' : 'Balance now', style: T.label),
                      const SizedBox(height: 4),
                      if (d.balance == null)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: PillButton(label: 'Set starting balance', onTap: () => editBalanceStart(context)),
                        )
                      else ...[
                        FittedBox(fit: BoxFit.scaleDown, child: Text(inr(d.balance!), style: T.display(52))),
                        const SizedBox(height: 6),
                        InkWell(
                          onTap: () => editBalanceStart(context),
                          child: Text('Counting from ${inr(d.start!.amount)} on ${fullDate(d.start!.from)} · Edit', style: T.label),
                        ),
                      ],
                      if (d.goals > 0 && d.balance != null) ...[
                        const SizedBox(height: 4),
                        Text('${inr(d.goals)} set aside for goals · ${inr(d.balance! - d.goals)} free to spend', style: T.label),
                      ],
                    ]),
                  ),
                  const SizedBox(height: 12),
                  BalanceCheckCard(check: d.check, hasReadings: d.accounts.any((a) => a.reading != null), full: true),
                  const SectionHeader('Accounts'),
                  RowsCard(children: [
                    for (final a in d.accounts)
                      ListItem(
                        icon: Icons.account_balance_outlined,
                        title: a.account.name,
                        value: a.reading == null
                            ? 'No balance from the bank yet · tap to enter it'
                            : 'Bank said ${inr(a.reading!.amount)} · ${_when(a.reading!.at)}',
                        trailing: Text(a.estimate == null ? '—' : inr(a.estimate!), style: T.amountStrong),
                        onTap: () => _setAccountBalance(context, a),
                      ),
                    if (d.accounts.isEmpty)
                      const ListItem(icon: Icons.info_outline, title: 'No bank accounts yet', value: 'They appear once Tabs reads a bank SMS.'),
                  ]),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(4, 8, 4, 0),
                    child: Text(
                      "Each account starts from the last 'Avl Bal' your bank sent by SMS, plus what moved since.",
                      style: T.small,
                    ),
                  ),
                  const SectionHeader('Cash'),
                  ToggleRow(
                    icon: Icons.payments_outlined,
                    label: 'Track cash separately',
                    sub: 'ATM withdrawals move money into cash. Spending marked Cash comes off cash, not the bank.',
                    value: d.cashSeparate,
                    onChanged: (v) async {
                      if (v && d.cash == null) {
                        final amt = await askAmount(context, 'Cash in hand now',
                            help: 'Count the notes in your wallet. Tabs keeps this up to date from here.', label: 'I have');
                        if (amt == null) return;
                        await Repo.i.setCashStart(amt, DateTime.now());
                        await Repo.i.cashAccountId();
                      }
                      await Repo.i.setBool(Repo.cashSeparateKey, v);
                    },
                  ),
                  if (d.cashSeparate) ...[
                    const SizedBox(height: 8),
                    RowsCard(children: [
                      ListItem(
                        icon: Icons.account_balance_wallet_outlined,
                        title: 'Cash in hand',
                        value: 'Tap to correct it after counting',
                        trailing: Text(d.cash == null ? '—' : inr(d.cash!), style: T.amountStrong),
                        onTap: () async {
                          final amt = await askAmount(context, 'Cash in hand now', initial: d.cash, label: 'I have');
                          if (amt != null) await Repo.i.setCashStart(amt, DateTime.now());
                        },
                      ),
                    ]),
                  ],
                  if (d.adjustments.isNotEmpty) ...[
                    const SectionHeader('Adjustments'),
                    RowsCard(children: [
                      for (final a in d.adjustments)
                        ListItem(
                          icon: a.amount >= 0 ? Icons.add : Icons.remove,
                          title: '${a.amount >= 0 ? '+' : '−'} ${inr(a.amount.abs())}',
                          value: '${a.note ?? 'Adjustment'} · ${relativeDay(a.at)}',
                          trailing: const Icon(Icons.close, size: 18, color: C.muted),
                          onTap: () async {
                            if (await confirm(context, 'Remove adjustment?', 'Your balance goes back to what it was before it.',
                                yes: 'Remove')) {
                              await Repo.i.deleteAdjustment(a.id!);
                            }
                          },
                        ),
                    ]),
                  ],
                ],
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Future<void> _setAccountBalance(BuildContext context, AccountBalance a) async {
    final amt = await askAmount(context, 'Balance in ${a.account.name}',
        help: 'What your bank app shows right now. Tabs counts from this figure until the next bank SMS.',
        initial: a.estimate,
        label: 'Bank shows');
    if (amt == null) return;
    await Repo.i.addReading(a.account.id!, amt, DateTime.now(), source: 'manual');
  }
}

/// Bank-vs-Tabs comparison, with ways to fix a difference.
class BalanceCheckCard extends StatelessWidget {
  final BalanceCheck? check;
  final bool hasReadings;
  final bool full;
  const BalanceCheckCard({super.key, required this.check, this.hasReadings = true, this.full = false});

  @override
  Widget build(BuildContext context) {
    final c = check;
    if (c == null) {
      if (!full) return const SizedBox.shrink();
      return Panel(
        radius: R.card,
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          const Icon(Icons.fact_check_outlined, color: C.muted, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              hasReadings
                  ? 'Set a starting balance to compare it with your bank.'
                  : "Tabs checks your balance against the 'Avl Bal' in bank SMS. None seen yet; you can also enter an account's balance below.",
              style: T.label.copyWith(height: 1.35),
            ),
          ),
        ]),
      );
    }
    if (c.matches) {
      if (!full) return const SizedBox.shrink();
      return Panel(
        radius: R.card,
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          const Icon(Icons.check_circle_outline, color: C.text, size: 20),
          const SizedBox(width: 12),
          Expanded(child: Text('Matches your bank (${_when(c.bankAt)})', style: T.body)),
        ]),
      );
    }
    final more = c.diff > 0;
    return Panel(
      radius: R.card,
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.error_outline, color: C.text, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text('Off by ${inr(c.diff.abs())}', style: T.bodyStrong)),
        ]),
        const SizedBox(height: 8),
        Text(
          'Bank says ${inr(c.bank)}, Tabs says ${inr(c.tabs)}. '
          '${more ? 'Tabs is missing money that went out' : 'Tabs is missing money that came in'}.',
          style: T.label.copyWith(height: 1.35),
        ),
        if (c.draftCount > 0) ...[
          const SizedBox(height: 6),
          Text(
            c.reviewExplains
                ? '${c.draftCount} payment${c.draftCount == 1 ? '' : 's'} waiting in Review explain${c.draftCount == 1 ? 's' : ''} this exactly. Confirm them to fix it.'
                : '${c.draftCount} payment${c.draftCount == 1 ? ' is' : 's are'} still waiting in Review; confirming them may close the gap.',
            style: T.label.copyWith(height: 1.35, color: C.textSecondary),
          ),
        ],
        if (c.missing.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text('No bank figure yet for ${c.missing.map((a) => a.name).join(', ')}, so it isn\'t counted on the bank side.',
              style: T.small),
        ],
        const SizedBox(height: 12),
        Row(children: [
          if (c.draftCount > 0) ...[
            Expanded(
              child: PillButton(
                label: 'Review',
                height: 44,
                primary: c.reviewExplains,
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ReviewScreen())),
              ),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: PillButton(
              label: full ? 'Match bank' : 'Fix',
              height: 44,
              primary: !c.reviewExplains,
              onTap: () async {
                if (!full) {
                  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BalanceScreen()));
                  return;
                }
                final ok = await confirm(
                  context,
                  'Match the bank?',
                  'Adds a ${more ? '−' : '+'}${inr(c.diff.abs())} adjustment so your balance reads ${inr(c.bank)}. '
                      "It doesn't count as spending or income. You can remove it later.",
                  yes: 'Match',
                );
                if (ok) await Repo.i.addAdjustment(-c.diff, note: 'Matched bank balance');
              },
            ),
          ),
        ]),
      ]),
    );
  }
}
