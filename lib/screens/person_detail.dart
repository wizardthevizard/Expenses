import 'package:flutter/material.dart';

import '../core/dates.dart';
import '../core/money.dart';
import '../data/models.dart';
import '../data/native.dart';
import '../data/repo.dart';
import '../ui/tokens.dart';
import '../ui/widgets.dart';
import 'add_txn.dart';
import 'person_edit.dart';
import 'statement.dart';

class _PD {
  final Person person;
  final PersonBalance bal;
  final List<Due> dues;
  final List<Txn> history;
  final Map<int, Person> people;
  final Map<int, Category> cats;
  final DateTime? lastSettled;
  final List<Person> recoversFor;
  const _PD(this.person, this.bal, this.dues, this.history, this.people, this.cats, this.lastSettled, this.recoversFor);
}

class PersonDetailScreen extends StatelessWidget {
  final int personId;
  const PersonDetailScreen({super.key, required this.personId});

  Future<_PD?> _load() async {
    final r = Repo.i;
    final p = await r.person(personId);
    if (p == null) return null;
    final bal = (await r.balances())[personId] ?? const PersonBalance(0, 0);
    final all = await r.people();
    return _PD(
      p,
      bal,
      await r.dues(personId: personId),
      await r.personHistory(personId),
      await r.peopleById(),
      await r.categoriesById(),
      await r.lastSettlementWith(personId),
      all.where((x) => x.recoverFromId == personId).toList(),
    );
  }

  static String statement(_PD d, {String? myUpi, String? myName}) {
    final theyOwe = d.dues.where((x) => x.theyOweMe).toList()..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final b = StringBuffer('Hi ${d.person.name}, here is the tab');
    if (theyOwe.isNotEmpty) b.write(' since ${dayMonth(theyOwe.first.createdAt)}');
    b.writeln(':');
    for (final x in theyOwe) {
      final forP = d.people[x.forPersonId];
      final what = (x.title == null || x.title!.isEmpty) ? (x.reason == 'lent' ? 'Lent' : 'Paid') : x.title!;
      b.writeln('• ${dayMonth(x.createdAt)} — $what${forP != null ? ' (for ${forP.name})' : ''}: ${inr(x.outstanding)}');
    }
    final total = theyOwe.fold<int>(0, (a, x) => a + x.outstanding);
    b.writeln('Total: ${inr(total)}');
    if (myUpi != null && myUpi.isNotEmpty && total > 0) {
      final amt = (total / 100).toStringAsFixed(2);
      final pn = Uri.encodeComponent(myName ?? 'Me');
      b.writeln('Pay by UPI: upi://pay?pa=$myUpi&pn=$pn&am=$amt&cu=INR');
    }
    b.write('— sent from Tabs');
    return b.toString();
  }

  Future<void> _share(BuildContext context, _PD d, {bool whatsapp = false}) async {
    final text = statement(d, myUpi: await Repo.i.getSetting('my_upi'), myName: await Repo.i.getSetting('my_name'));
    final phone = (d.person.phones.isEmpty ? '' : d.person.phones.first).replaceAll(RegExp(r'[^0-9]'), '');
    if (whatsapp && phone.length >= 10) {
      final full = phone.length == 10 ? '91$phone' : phone;
      final ok = await Native.openUrl('https://wa.me/$full?text=${Uri.encodeComponent(text)}');
      if (ok) return;
    }
    await Native.shareText(text);
  }

  void _open(BuildContext context, Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.ground,
      body: SafeArea(
        child: Live<_PD?>(
          load: _load,
          builder: (context, d) {
            if (d == null) return const EmptyNote('This person was removed.');
            final net = d.bal.net;
            final owesMe = net > 0;
            final caption = net == 0
                ? 'All settled'
                : owesMe
                    ? 'owes you'
                    : 'you owe';
            final theyOweDues = d.dues.where((x) => x.theyOweMe).toList();
            final iOweDues = d.dues.where((x) => !x.theyOweMe).toList();
            // Split of what they owe by whom it was for.
            final split = <int?, int>{};
            for (final x in theyOweDues) {
              split[x.forPersonId] = (split[x.forPersonId] ?? 0) + x.outstanding;
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                Row(children: [
                  RoundButton(icon: Icons.arrow_back, tooltip: 'Back', onTap: () => Navigator.of(context).maybePop()),
                  const Spacer(),
                  const Text('PERSON', style: T.overline),
                  const Spacer(),
                  RoundButton(
                    icon: Icons.edit_outlined,
                    tooltip: 'Edit person',
                    onTap: () => _open(context, PersonEditScreen(person: d.person)),
                  ),
                ]),
                const SizedBox(height: 12),
                Panel(
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
                  child: Column(children: [
                    Avatar(person: d.person, size: 80),
                    const SizedBox(height: 12),
                    Text(d.person.name, style: T.title.copyWith(fontSize: 26)),
                    if (d.recoversFor.isNotEmpty)
                      Text('Recovers for ${d.recoversFor.map((x) => x.name).join(' & ')}', style: T.label)
                    else if (d.person.relation != null)
                      Text(d.person.relation!, style: T.label),
                    const SizedBox(height: 12),
                    Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Padding(padding: const EdgeInsets.only(top: 8), child: Text('₹', style: T.display(26, c: C.muted))),
                      Text(inr(net.abs(), symbol: false), style: T.display(64)),
                    ]),
                    const SizedBox(height: 4),
                    Text(
                      [
                        caption,
                        if (theyOweDues.isNotEmpty) '${theyOweDues.length} item${theyOweDues.length == 1 ? '' : 's'}',
                        if (d.lastSettled != null) 'last settled ${dayMonth(d.lastSettled!)}',
                      ].join(' · '),
                      style: T.label,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 14),
                    Row(children: [
                      Expanded(
                        child: PillButton(
                          label: owesMe ? 'Share statement' : 'Lend money',
                          icon: owesMe ? Icons.ios_share : Icons.north_east,
                          onTap: owesMe
                              ? () => _open(context, StatementScreen(personId: personId))
                              : () => _open(context, AddTxnScreen(initialKind: TxnKind.lend, initialPersonId: personId)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: PillButton(
                          label: 'Settle up',
                          primary: false,
                          onTap: net == 0
                              ? null
                              : () => _open(
                                  context,
                                  AddTxnScreen(
                                    initialKind: owesMe ? TxnKind.repayIn : TxnKind.repayOut,
                                    initialPersonId: personId,
                                    initialAmount: net.abs(),
                                  )),
                        ),
                      ),
                    ]),
                    if (owesMe) ...[
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: PillButton(
                          label: 'Remind on WhatsApp',
                          primary: false,
                          icon: Icons.chat_bubble_outline,
                          height: 46,
                          onTap: () => _share(context, d, whatsapp: true),
                        ),
                      ),
                    ],
                  ]),
                ),
                if (split.length > 1 || (split.length == 1 && split.keys.first != null)) ...[
                  const SizedBox(height: 10),
                  Row(children: [
                    for (final e in split.entries.take(3)) ...[
                      if (e.key != split.keys.first) const SizedBox(width: 8),
                      Expanded(
                        child: Panel(
                          radius: R.tile,
                          color: C.tile,
                          padding: const EdgeInsets.all(12),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(d.people[e.key]?.name ?? 'Direct', style: T.small, maxLines: 1, overflow: TextOverflow.ellipsis),
                            Text(inr(e.value), style: T.amountStrong.copyWith(fontSize: 18)),
                          ]),
                        ),
                      ),
                    ],
                  ]),
                ],
                if (theyOweDues.isNotEmpty) ...[
                  SectionHeader('${d.person.name} owes you'),
                  RowsCard(children: [for (final x in theyOweDues) _DueRow(due: x, people: d.people)]),
                ],
                if (iOweDues.isNotEmpty) ...[
                  const SectionHeader('You owe'),
                  RowsCard(children: [for (final x in iOweDues) _DueRow(due: x, people: d.people)]),
                ],
                if (d.person.recoverFromId != null) ...[
                  const SizedBox(height: 12),
                  Row(children: [
                    const Icon(Icons.verified_user_outlined, size: 16, color: C.muted),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('Rule on: anything for ${d.person.name} → ${d.people[d.person.recoverFromId]?.name ?? '?'}',
                          style: T.label),
                    ),
                  ]),
                ],
                const SectionHeader('History'),
                if (d.history.isEmpty)
                  const Panel(radius: R.card, child: EmptyNote('No entries with this person yet.'))
                else
                  RowsCard(children: [
                    for (final t in d.history.take(40))
                      TxnRow(
                        t: t,
                        people: d.people,
                        cats: d.cats,
                        showDate: true,
                        onTap: () => _open(context, AddTxnScreen(existing: t)),
                      ),
                  ]),
                const SizedBox(height: 16),
                Row(children: [
                  Expanded(
                    child: PillButton(
                      label: 'Lent',
                      primary: false,
                      icon: Icons.north_east,
                      height: 46,
                      onTap: () => _open(context, AddTxnScreen(initialKind: TxnKind.lend, initialPersonId: personId)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: PillButton(
                      label: 'Borrowed',
                      primary: false,
                      icon: Icons.south_west,
                      height: 46,
                      onTap: () => _open(context, AddTxnScreen(initialKind: TxnKind.borrow, initialPersonId: personId)),
                    ),
                  ),
                ]),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DueRow extends StatelessWidget {
  final Due due;
  final Map<int, Person> people;
  const _DueRow({required this.due, required this.people});

  @override
  Widget build(BuildContext context) {
    final forP = people[due.forPersonId];
    final title = (due.title == null || due.title!.isEmpty)
        ? (due.reason == 'lent'
            ? 'Lent'
            : due.reason == 'borrowed'
                ? 'Borrowed'
                : 'Paid')
        : due.title!;
    final sub = <String>[
      if (forP != null) 'for ${forP.name}',
      if (due.settled > 0) '${inr(due.settled)} of ${inr(due.amount)} paid',
      if (due.dueDate != null) 'due ${dayMonth(due.dueDate!)}',
    ].join(' · ');
    final overdue = due.dueDate != null && due.dueDate!.isBefore(DateTime.now());
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(children: [
        SizedBox(
          width: 34,
          child: Text(two(due.createdAt.day), style: T.label.copyWith(fontFeatures: T.amount.fontFeatures)),
        ),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: T.body, maxLines: 1, overflow: TextOverflow.ellipsis),
            if (sub.isNotEmpty)
              Text(sub, style: T.small.copyWith(color: overdue ? C.text : C.muted, fontWeight: overdue ? FontWeight.w600 : FontWeight.w400)),
          ]),
        ),
        Text(inr(due.outstanding), style: T.amount),
      ]),
    );
  }
}
