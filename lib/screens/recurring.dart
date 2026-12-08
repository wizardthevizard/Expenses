import 'package:flutter/material.dart';

import '../core/dates.dart';
import '../core/money.dart';
import '../data/models.dart';
import '../data/recurring_runner.dart';
import '../data/repo.dart';
import '../ui/pickers.dart';
import '../ui/tokens.dart';
import '../ui/widgets.dart';

class _RD {
  final List<Recurring> items;
  final Map<int, Category> cats;
  final Map<int, Person> people;
  const _RD(this.items, this.cats, this.people);
}

/// Repeating payments: rent, phone recharge, subscriptions, pocket money.
class RecurringScreen extends StatelessWidget {
  const RecurringScreen({super.key});

  @override
  Widget build(BuildContext context) {
    void open(Recurring? r) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => RecurringEditScreen(item: r)));
    return Scaffold(
      backgroundColor: C.ground,
      body: SafeArea(
        child: Column(children: [
          ScreenHeader('Repeating payments', actions: [RoundButton(icon: Icons.add, tooltip: 'Add', onTap: () => open(null))]),
          Expanded(
            child: Live<_RD>(
              load: () async => _RD(await Repo.i.recurring(), await Repo.i.categoriesById(), await Repo.i.peopleById()),
              builder: (context, d) {
                final monthly = d.items
                    .where((r) => r.active && r.kind == 'expense')
                    .fold<int>(0, (a, r) => a + (r.every == 'weekly' ? r.amount * 52 ~/ 12 : r.every == 'yearly' ? r.amount ~/ 12 : r.amount));
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                  children: [
                    if (d.items.isEmpty)
                      Panel(
                        radius: R.card,
                        child: Column(children: [
                          const EmptyNote(
                              'Rent, phone recharge, Netflix, gym fees… Add them once and Tabs logs them for you. AutoPay mandates from your bank SMS also show up here.',
                              icon: Icons.event_repeat),
                          PillButton(label: 'Add a repeating payment', onTap: () => open(null)),
                        ]),
                      )
                    else ...[
                      Panel(
                        child: Row(children: [
                          const Expanded(child: Text('About this much a month', style: T.label)),
                          Text(inr(monthly), style: T.display(28)),
                        ]),
                      ),
                      const SizedBox(height: 12),
                      RowsCard(children: [
                        for (final r in d.items)
                          InkWell(
                            onTap: () => open(r),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 11),
                              child: Row(children: [
                                CategoryBadge(iconFor(d.cats[r.categoryId]?.icon ?? 'other'), size: 38),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Row(children: [
                                      Flexible(
                                        child: Text(r.name,
                                            style: r.active ? T.body : T.body.copyWith(color: C.muted),
                                            overflow: TextOverflow.ellipsis),
                                      ),
                                      if (r.trackOnly) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                          decoration: BoxDecoration(
                                              borderRadius: BorderRadius.circular(6), border: Border.all(color: C.borderStrong)),
                                          child: const Text('AutoPay', style: T.small),
                                        ),
                                      ],
                                    ]),
                                    Text(
                                      r.trackOnly
                                          ? (r.statusNote ?? 'AutoPay (from SMS)')
                                          : [
                                        Recurring.everyLabel(r.every),
                                        r.active ? 'next ${dayMonth(r.nextAt)}' : 'paused',
                                        if (r.autoAdd) 'auto',
                                        if (d.people[r.forPersonId] != null) 'for ${d.people[r.forPersonId]!.name}',
                                      ].join(' · '),
                                      style: T.small,
                                    ),
                                  ]),
                                ),
                                Text(inr(r.amount), style: T.amount),
                              ]),
                            ),
                          ),
                      ]),
                    ],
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

class RecurringEditScreen extends StatefulWidget {
  final Recurring? item;
  const RecurringEditScreen({super.key, this.item});

  @override
  State<RecurringEditScreen> createState() => _RecurringEditScreenState();
}

class _RecurringEditScreenState extends State<RecurringEditScreen> {
  late final TextEditingController _name;
  late final TextEditingController _amount;
  late String _kind;
  late String _every;
  late DateTime _next;
  int? _categoryId;
  int? _accountId;
  int? _forId;
  int? _recoverId;
  bool _auto = false;
  bool _active = true;
  List<Category> _cats = [];
  List<Account> _accounts = [];
  Map<int, Person> _people = {};

  @override
  void initState() {
    super.initState();
    final r = widget.item;
    _name = TextEditingController(text: r?.name ?? '');
    _amount = TextEditingController(text: r == null ? '' : (r.amount / 100).toStringAsFixed(r.amount % 100 == 0 ? 0 : 2));
    _kind = r?.kind ?? 'expense';
    _every = r?.every ?? 'monthly';
    _next = r?.nextAt ?? DateTime.now().add(const Duration(days: 1));
    _categoryId = r?.categoryId;
    _accountId = r?.accountId;
    _forId = r?.forPersonId;
    _recoverId = r?.recoverFromId;
    _auto = r?.autoAdd ?? false;
    _active = r?.active ?? true;
    _load();
  }

  Future<void> _load() async {
    final cats = await Repo.i.categories();
    final accounts = await Repo.i.accounts();
    final people = await Repo.i.peopleById();
    if (!mounted) return;
    setState(() {
      _cats = cats;
      _accounts = accounts;
      _people = people;
      _accountId ??= accounts.isNotEmpty ? accounts.first.id : null;
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = parsePaise(_amount.text);
    if (_name.text.trim().isEmpty || amount == null || amount <= 0) {
      toast(context, 'Enter a name and an amount');
      return;
    }
    await Repo.i.saveRecurring(Recurring(
      id: widget.item?.id,
      name: _name.text.trim(),
      kind: _kind,
      amount: amount,
      categoryId: _categoryId,
      accountId: _accountId,
      forPersonId: _kind == 'expense' ? _forId : null,
      recoverFromId: _kind == 'expense' ? _recoverId : null,
      every: _every,
      nextAt: DateTime(_next.year, _next.month, _next.day, 9),
      autoAdd: _auto,
      active: _active,
      trackOnly: widget.item?.trackOnly ?? false,
      statusNote: widget.item?.statusNote,
    ));
    await RecurringRunner.run();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final list = _cats.where((c) => c.kind == _kind).toList();
    Account? acc;
    for (final a in _accounts) {
      if (a.id == _accountId) acc = a;
    }
    return Scaffold(
      backgroundColor: C.ground,
      body: SafeArea(
        child: Column(children: [
          ScreenHeader(widget.item == null ? 'New repeating payment' : 'Edit repeating payment', actions: [
            if (widget.item != null)
              RoundButton(
                icon: Icons.delete_outline,
                tooltip: 'Delete',
                onTap: () async {
                  final ok = await confirm(context, 'Delete "${widget.item!.name}"?', 'Entries already logged stay.');
                  if (!ok) return;
                  await Repo.i.deleteRecurring(widget.item!.id!);
                  if (context.mounted) Navigator.of(context).pop();
                },
              ),
          ]),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                ChoiceChips<String>(
                  options: const ['expense', 'income'],
                  selected: _kind,
                  label: (v) => v == 'expense' ? 'I pay' : 'I receive',
                  onSelected: (v) => setState(() {
                    _kind = v;
                    _categoryId = null;
                  }),
                ),
                const SizedBox(height: 12),
                TextField(controller: _name, style: T.body, textCapitalization: TextCapitalization.sentences, decoration: fieldDecoration('Name', hint: 'Rent, Jio recharge, Netflix')),
                const SizedBox(height: 10),
                TextField(
                  controller: _amount,
                  style: T.body,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: fieldDecoration('Amount', prefix: '₹ '),
                ),
                const SizedBox(height: 14),
                ChoiceChips<String>(
                  options: const ['weekly', 'monthly', 'yearly'],
                  selected: _every,
                  label: Recurring.everyLabel,
                  onSelected: (v) => setState(() => _every = v),
                ),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                    child: PickerField(
                      label: 'Next on',
                      value: fullDate(_next),
                      onTap: () async {
                        final d = await pickDate(context, _next, first: DateTime.now().subtract(const Duration(days: 365)));
                        if (d != null) setState(() => _next = d);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: PickerField(
                      label: 'Account',
                      value: acc?.name ?? 'Choose',
                      onTap: () async {
                        final id = await pickAccount(context);
                        if (id != null) setState(() => _accountId = id);
                      },
                    ),
                  ),
                ]),
                const Padding(padding: EdgeInsets.fromLTRB(4, 16, 4, 10), child: Text('Category', style: T.label)),
                ChoiceChips<int>(
                  options: list.map((c) => c.id!).toList(),
                  selected: _categoryId,
                  label: (id) => list.firstWhere((c) => c.id == id).name,
                  icon: (id) => iconFor(list.firstWhere((c) => c.id == id).icon),
                  onSelected: (id) => setState(() => _categoryId = id),
                ),
                if (_kind == 'expense') ...[
                  const SizedBox(height: 14),
                  PickerField(
                    label: 'For',
                    value: _people[_forId]?.name ?? 'Me',
                    onTap: () async {
                      final id = await pickPerson(context, title: 'This is for');
                      if (id == null) return;
                      final p = await Repo.i.person(id);
                      final people = await Repo.i.peopleById();
                      setState(() {
                        _people = people;
                        if (p?.isMe == true) {
                          _forId = null;
                          _recoverId = null;
                        } else {
                          _forId = id;
                          _recoverId = p?.recoverFromId;
                        }
                      });
                    },
                    onClear: _forId == null
                        ? null
                        : () => setState(() {
                              _forId = null;
                              _recoverId = null;
                            }),
                  ),
                  if (_recoverId != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
                      child: Text('Recovered from ${_people[_recoverId]?.name ?? '?'}', style: T.small),
                    ),
                ],
                const SizedBox(height: 14),
                ToggleRow(
                  icon: Icons.bolt_outlined,
                  label: 'Add automatically',
                  sub: _auto ? 'Saved on the day without asking' : 'Shows up in Review for a quick check',
                  value: _auto,
                  onChanged: (v) => setState(() => _auto = v),
                ),
                if (widget.item != null) ...[
                  const SizedBox(height: 8),
                  ToggleRow(icon: Icons.pause_circle_outline, label: 'Active', value: _active, onChanged: (v) => setState(() => _active = v)),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: SizedBox(width: double.infinity, child: PillButton(label: 'Save', icon: Icons.check, onTap: _save)),
          ),
        ]),
      ),
    );
  }
}
