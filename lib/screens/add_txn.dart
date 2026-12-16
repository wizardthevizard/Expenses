import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/dates.dart';
import '../core/money.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../sms/sms_ingest.dart';
import '../sms/subscriptions.dart';
import '../ui/pickers.dart';
import '../ui/tokens.dart';
import '../ui/widgets.dart';
import 'categories.dart';

/// Add, edit, or review (SMS draft) a transaction.
class AddTxnScreen extends StatefulWidget {
  final Txn? existing;
  final String? initialKind;
  final int? initialPersonId;
  final int? initialAmount;
  final int? initialLoanId;
  const AddTxnScreen({super.key, this.existing, this.initialKind, this.initialPersonId, this.initialAmount, this.initialLoanId});

  @override
  State<AddTxnScreen> createState() => _AddTxnScreenState();
}

class _AddTxnScreenState extends State<AddTxnScreen> {
  late String _kind;
  final _amount = TextEditingController();
  final _note = TextEditingController();
  final _tags = TextEditingController();
  String? _receipt;
  DateTime _at = DateTime.now();
  DateTime? _due;
  int? _categoryId;
  int? _accountId;
  int? _personId;
  int? _forId;
  int? _recoverId;
  int? _loanId;
  bool _remember = true;
  bool _autoConfirm = false;
  bool _saving = false;
  final List<_Part> _parts = [];
  Txn? _parent; // set when this entry is one part of a split payment

  List<Category> _cats = [];
  Map<int, Person> _people = {};
  List<Account> _accounts = [];
  List<Loan> _loans = [];
  Map<int, PersonBalance> _balances = {};
  SmsRecord? _sms;
  bool _ready = false;

  bool get _isEdit => widget.existing != null && !widget.existing!.isDraft;
  bool get _isDraft => widget.existing?.isDraft ?? false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _kind = e?.kind ?? widget.initialKind ?? TxnKind.expense;
    if (e != null) {
      _amount.text = (e.amount / 100).toStringAsFixed(e.amount % 100 == 0 ? 0 : 2);
      _note.text = e.note ?? '';
      _tags.text = e.tags.join(', ');
      _receipt = e.receiptPath;
      _at = e.at;
      _due = e.dueDate;
      _categoryId = e.categoryId;
      _accountId = e.accountId;
      _personId = e.personId;
      _forId = e.forPersonId;
      _recoverId = e.recoverFromId;
      _loanId = e.loanId;
    } else {
      _personId = widget.initialPersonId;
      _loanId = widget.initialLoanId;
      if (widget.initialAmount != null) {
        final a = widget.initialAmount!;
        _amount.text = (a / 100).toStringAsFixed(a % 100 == 0 ? 0 : 2);
      }
    }
    _load();
  }

  Future<void> _load() async {
    final r = Repo.i;
    final cats = await r.categories();
    final people = await r.peopleById();
    final accounts = await r.accounts();
    final loans = await r.loans();
    final bal = await r.balances();
    final sms = await r.sms(widget.existing?.smsId);
    final cashSeparate = await r.cashSeparate();
    final lastAccount = await r.getInt('last_account');
    final existingParts = widget.existing?.id == null ? <Txn>[] : await r.splitParts(widget.existing!.id!);
    final parent = widget.existing?.splitOf == null ? null : await r.txn(widget.existing!.splitOf!);
    if (!mounted) return;
    setState(() {
      _cats = cats;
      _people = people;
      _accounts = accounts;
      _loans = loans.where((l) => !l.closed || l.id == _loanId).toList();
      _balances = bal;
      _sms = sms;
      for (final x in existingParts) {
        final part = _Part()
          ..forId = x.forPersonId
          ..recoverId = x.recoverFromId
          ..categoryId = x.categoryId;
        part.amount.text = (x.amount / 100).toStringAsFixed(x.amount % 100 == 0 ? 0 : 2);
        _parts.add(part);
      }
      if (existingParts.isNotEmpty) {
        final total = (widget.existing?.amount ?? 0) + existingParts.fold<int>(0, (a, x) => a + x.amount);
        _amount.text = (total / 100).toStringAsFixed(total % 100 == 0 ? 0 : 2);
      }
      _cashSeparate = cashSeparate;
      if (_accountId == null && lastAccount != null && accounts.any((a) => a.id == lastAccount)) _accountId = lastAccount;
      _accountId ??= accounts.isNotEmpty ? accounts.first.id : null;
      _ready = true;
      _parent = parent;
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    _tags.dispose();
    for (final x in _parts) {
      x.amount.dispose();
    }
    super.dispose();
  }

  List<String> get _kinds => [
        TxnKind.expense,
        TxnKind.income,
        TxnKind.lend,
        TxnKind.borrow,
        TxnKind.repayIn,
        TxnKind.repayOut,
        TxnKind.emi,
        if (_cashSeparate || _kind == TxnKind.withdraw) TxnKind.withdraw,
      ];
  bool _cashSeparate = false;

  String _personLabel() => switch (_kind) {
        TxnKind.lend => 'Lent to',
        TxnKind.borrow => 'Borrowed from',
        TxnKind.repayIn => 'Paid back by',
        TxnKind.repayOut => 'Paid back to',
        _ => 'Person',
      };

  Future<void> _pickFor() async {
    final id = await pickPerson(context, title: 'Bought for');
    if (id == null) return;
    final p = await Repo.i.person(id);
    setState(() {
      if (p?.isMe == true) {
        _forId = null;
        _recoverId = null;
      } else {
        _forId = id;
        _recoverId = p?.recoverFromId ?? _recoverId;
      }
    });
    _people = await Repo.i.peopleById();
    if (mounted) setState(() {});
  }

  Future<void> _save() async {
    final amount = evalExpression(_amount.text) ?? parsePaise(_amount.text);
    if (amount == null || amount <= 0) {
      toast(context, 'Enter an amount');
      return;
    }
    if (TxnKind.needsPerson(_kind) && _personId == null) {
      toast(context, 'Choose who this was with');
      return;
    }
    if (_kind == TxnKind.emi && _loanId == null && _loans.isNotEmpty) {
      toast(context, 'Choose the loan this EMI belongs to');
      return;
    }
    // Split parts (expenses only): each becomes its own entry.
    final split = _kind == TxnKind.expense ? _parts.where((x) => (parsePaise(x.amount.text) ?? 0) > 0).toList() : <_Part>[];
    final partsTotal = split.fold<int>(0, (a, x) => a + parsePaise(x.amount.text)!);
    if (partsTotal > amount) {
      toast(context, 'The parts add up to more than ${inr(amount)}');
      return;
    }
    setState(() => _saving = true);
    final usesCategory = _kind == TxnKind.expense || _kind == TxnKind.income;
    final base = widget.existing;
    final note = _note.text.trim().isEmpty ? null : _note.text.trim();
    final t = Txn(
      id: base?.id,
      kind: _kind,
      amount: amount - partsTotal,
      at: _at,
      accountId: _accountId,
      categoryId: usesCategory ? _categoryId : null,
      counterparty: base?.counterparty,
      personId: TxnKind.needsPerson(_kind) || usesCategory ? _personId : null,
      forPersonId: _kind == TxnKind.expense ? _forId : null,
      recoverFromId: _kind == TxnKind.expense || _kind == TxnKind.emi ? _recoverId : null,
      note: note,
      status: 'confirmed',
      source: base?.source ?? 'manual',
      smsId: base?.smsId,
      loanId: _kind == TxnKind.emi || _kind == TxnKind.income ? _loanId : null,
      ref: base?.ref,
      dueDate: _kind == TxnKind.lend || _kind == TxnKind.borrow ? _due : null,
      receiptPath: _receipt,
      tags: Txn.parseTags(_tags.text.replaceAll('#', '')),
    );
    final partTxns = [
      for (final x in split)
        Txn(
          kind: TxnKind.expense,
          amount: parsePaise(x.amount.text)!,
          at: _at,
          accountId: _accountId,
          categoryId: x.categoryId ?? _categoryId,
          counterparty: base?.counterparty,
          forPersonId: x.forId,
          recoverFromId: x.recoverId,
          note: note == null ? 'Split' : '$note (split)',
          source: base?.source ?? 'manual',
        ),
    ];
    // The entry itself keeps whatever isn't in a part. If everything went into
    // parts, the first part becomes the entry itself and the rest hang off it.
    var main = t;
    var children = partTxns;
    if (t.amount <= 0 && partTxns.isNotEmpty) {
      final f = partTxns.first;
      main = Txn(
        id: base?.id, kind: f.kind, amount: f.amount, at: f.at, accountId: f.accountId, categoryId: f.categoryId,
        counterparty: f.counterparty, forPersonId: f.forPersonId, recoverFromId: f.recoverFromId, note: note,
        source: base?.source ?? 'manual', smsId: base?.smsId, ref: base?.ref, receiptPath: _receipt, tags: t.tags,
      );
      children = partTxns.skip(1).toList();
    }
    int parentId;
    if (base?.id == null) {
      parentId = await Repo.i.addTxn(main);
    } else {
      await Repo.i.updateTxn(main);
      parentId = base!.id!;
    }
    if (_kind == TxnKind.expense) await Repo.i.replaceSplitParts(parentId, children);
    if (_accountId != null && base?.id == null) await Repo.i.setSetting('last_account', '$_accountId');
    if (_isDraft && _remember) await SmsIngest.remember(t, autoConfirm: _autoConfirm);
    if (!mounted) return;
    HapticFeedback.lightImpact();
    Navigator.of(context).pop(true);
  }

  Future<void> _delete() async {
    final e = widget.existing;
    if (e?.id == null) return;
    if (_isDraft) {
      await Repo.i.ignoreDraft(e!);
      if (mounted) Navigator.of(context).pop(true);
      return;
    }
    final ok = await confirm(context, 'Delete this entry?', 'Any dues it created or settled will be undone.');
    if (!ok) return;
    await Repo.i.deleteTxn(e!.id!);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final title = _isDraft ? 'Review payment' : (_isEdit ? 'Edit entry' : 'New entry');
    return Scaffold(
      backgroundColor: C.ground,
      body: SafeArea(
        child: !_ready
            ? const SizedBox()
            : Column(children: [
                ScreenHeader(title, actions: [
                  if (widget.existing != null)
                    RoundButton(
                      icon: _isDraft ? Icons.block : Icons.delete_outline,
                      tooltip: _isDraft ? 'Ignore this SMS' : 'Delete',
                      onTap: _delete,
                    ),
                ]),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    children: [
                      if (_parent != null) ...[
                        Panel(
                          radius: R.tile,
                          color: C.tile,
                          padding: const EdgeInsets.all(14),
                          child: Row(children: [
                            const Icon(Icons.call_split, color: C.textSecondary, size: 20),
                            const SizedBox(width: 10),
                            const Expanded(child: Text('This is one part of a split payment.', style: T.label)),
                            TextButton(
                              onPressed: () => Navigator.of(context).pushReplacement(
                                  MaterialPageRoute(builder: (_) => AddTxnScreen(existing: _parent))),
                              child: const Text('Open full payment', style: TextStyle(color: C.text, fontWeight: FontWeight.w600)),
                            ),
                          ]),
                        ),
                        const SizedBox(height: 14),
                      ],
                      if (_sms != null) ...[
                        Panel(
                          radius: R.tile,
                          color: C.tile,
                          padding: const EdgeInsets.all(14),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('From ${_sms!.sender} · ${relativeDay(_sms!.receivedAt)}, ${timeOfDay(_sms!.receivedAt)}',
                                style: T.small),
                            const SizedBox(height: 6),
                            Text(_sms!.body, style: T.label.copyWith(color: C.textSecondary, height: 1.35)),
                          ]),
                        ),
                        const SizedBox(height: 14),
                      ],
                      SizedBox(
                        height: 44,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _kinds.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 8),
                          itemBuilder: (_, i) => ChoiceChips<String>(
                            options: [_kinds[i]],
                            selected: _kind,
                            label: TxnKind.label,
                            onSelected: (k) => setState(() {
                              _kind = k;
                              if (k == TxnKind.emi && _loanId == null && _loans.length == 1) _loanId = _loans.first.id;
                            }),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Panel(
                        padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                          Text('₹', style: T.display(30, c: C.muted)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: TextField(
                              controller: _amount,
                              autofocus: widget.existing == null && widget.initialAmount == null,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,+\-]'))],
                              style: T.display(52),
                              cursorColor: C.white,
                              onChanged: (_) {
                                if (_parts.isNotEmpty) setState(() {});
                              },
                              decoration: const InputDecoration(
                                border: InputBorder.none,
                                hintText: '0',
                                hintStyle: TextStyle(fontFamily: T.family, fontSize: 52, color: Color(0xFF3A3A3A)),
                              ),
                            ),
                          ),
                        ]),
                      ),
                      ..._repayHint(),
                      const SizedBox(height: 14),
                      ..._fields(),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _note,
                        style: T.body,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: fieldDecoration(_isOtherCategory ? 'What was it?' : 'Note',
                            hint: _isOtherCategory ? 'Photo prints, xerox, repair…' : 'e.g. Snacks, DMart groceries'),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _tags,
                        style: T.body,
                        decoration: fieldDecoration('Tags (optional)', hint: 'trip-goa, college'),
                      ),
                      const SizedBox(height: 10),
                      _receiptRow(),
                      if (_isDraft) ...[
                        const SizedBox(height: 14),
                        ToggleRow(
                          icon: Icons.auto_fix_high_outlined,
                          label: 'Remember for next time',
                          sub: 'Fill this in the same way for similar SMS',
                          value: _remember,
                          onChanged: (v) => setState(() => _remember = v),
                        ),
                        if (_remember) ...[
                          const SizedBox(height: 8),
                          ToggleRow(
                            icon: Icons.bolt_outlined,
                            label: 'Save automatically',
                            sub: 'Skip review for these in future',
                            value: _autoConfirm,
                            onChanged: (v) => setState(() => _autoConfirm = v),
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: SizedBox(
                    width: double.infinity,
                    child: PillButton(
                      label: _isDraft ? 'Confirm' : 'Save',
                      icon: Icons.check,
                      onTap: _saving ? null : _save,
                    ),
                  ),
                ),
              ]),
      ),
    );
  }

  List<Widget> _repayHint() {
    if (_personId == null) return const [];
    final b = _balances[_personId!];
    if (b == null) return const [];
    int? open;
    String? text;
    if (_kind == TxnKind.repayIn && b.theyOweMe > 0) {
      open = b.theyOweMe;
      text = '${_people[_personId!]?.name ?? 'They'} owes you ${inr(open)}';
    } else if (_kind == TxnKind.repayOut && b.iOweThem > 0) {
      open = b.iOweThem;
      text = 'You owe ${_people[_personId!]?.name ?? 'them'} ${inr(open)}';
    }
    if (open == null) return const [];
    final full = open;
    return [
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: Text(text!, style: T.label)),
        TextButton(
          onPressed: () => setState(() => _amount.text = (full / 100).toStringAsFixed(full % 100 == 0 ? 0 : 2)),
          child: const Text('Full amount', style: TextStyle(color: C.text, fontWeight: FontWeight.w600)),
        ),
      ]),
    ];
  }

  List<Widget> _fields() {
    final out = <Widget>[];
    void gap() => out.add(const SizedBox(height: 10));

    if (_kind == TxnKind.expense || _kind == TxnKind.income) {
      final list = _cats.where((c) => c.kind == (_kind == TxnKind.income ? 'income' : 'expense')).toList();
      out.add(const Padding(padding: EdgeInsets.fromLTRB(4, 4, 4, 10), child: Text('Category', style: T.label)));
      out.add(ChoiceChips<int>(
        options: list.map((c) => c.id!).toList(),
        selected: _categoryId,
        label: (id) => list.firstWhere((c) => c.id == id).name,
        icon: (id) => iconFor(list.firstWhere((c) => c.id == id).icon),
        onSelected: (id) => setState(() => _categoryId = _categoryId == id ? null : id),
      ));
      out.add(Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () async {
            final before = _cats.map((c) => c.id).toSet();
            await editCategory(context, null, null, kind: _kind == TxnKind.income ? 'income' : 'expense');
            final cats = await Repo.i.categories();
            final added = cats.where((c) => !before.contains(c.id)).toList();
            if (!mounted) return;
            setState(() {
              _cats = cats;
              if (added.isNotEmpty) _categoryId = added.last.id;
            });
          },
          icon: const Icon(Icons.add, size: 18, color: C.text),
          label: const Text('New category', style: TextStyle(color: C.text, fontFamily: T.family)),
        ),
      ));
      if (_isOtherCategory) {
        out.add(const Padding(
          padding: EdgeInsets.fromLTRB(4, 0, 4, 6),
          child: Text('Say what it was in the note below (e.g. photo prints, xerox).', style: T.small),
        ));
      }
      out.add(const SizedBox(height: 8));
    }

    if (TxnKind.needsPerson(_kind)) {
      final p = _people[_personId];
      out.add(PickerField(
        label: _personLabel(),
        value: p?.name ?? 'Choose person',
        leading: Avatar(person: p, size: 32, fallback: '?'),
        onTap: () async {
          final id = await pickPerson(context, title: _personLabel(), includeHousehold: false);
          if (id != null) {
            final people = await Repo.i.peopleById();
            setState(() {
              _people = people;
              _personId = id;
            });
          }
        },
      ));
      gap();
    }

    if (_kind == TxnKind.expense) {
      final f = _people[_forId];
      out.add(PickerField(
        label: 'Bought for',
        value: f?.name ?? 'Me',
        leading: Avatar(person: f ?? _me(), size: 32),
        onTap: _pickFor,
        onClear: _forId == null ? null : () => setState(() => _forId = null),
      ));
      gap();
    }

    if (_kind == TxnKind.expense || _kind == TxnKind.emi) {
      final r = _people[_recoverId];
      out.add(PickerField(
        label: 'Recover from',
        value: r?.name ?? 'Nobody',
        leading: r == null ? const CategoryBadge(Icons.undo, size: 32) : Avatar(person: r, size: 32),
        onTap: () async {
          final id = await pickPerson(context, title: 'Who pays this back?', includeHousehold: false);
          if (id != null) {
            final people = await Repo.i.peopleById();
            setState(() {
              _people = people;
              _recoverId = id;
            });
          }
        },
        onClear: _recoverId == null ? null : () => setState(() => _recoverId = null),
      ));
      gap();
    }

    if (_kind == TxnKind.expense && widget.existing != null) {
      out.add(PillButton(
        label: 'Add to AutoPay (repeats monthly)',
        primary: false,
        icon: Icons.event_repeat,
        height: 44,
        onTap: () async {
          final e = widget.existing!;
          final name = (e.counterparty ?? _note.text).trim();
          if (name.isEmpty) {
            toast(context, 'Add a note with the service name first');
            return;
          }
          final amount = evalExpression(_amount.text) ?? parsePaise(_amount.text) ?? e.amount;
          await SmsIngest.trackAutoPay(name, amount, _at, how: 'paid');
          final cat = await Repo.i.subscriptionsCategoryId();
          if (!mounted) return;
          setState(() => _categoryId = _categoryId ?? cat);
          toast(context, '${Subs.displayName(name)} added to AutoPay. Save to keep the category.');
        },
      ));
      gap();
    }

    if (_kind == TxnKind.expense) {
      for (var i = 0; i < _parts.length; i++) {
        out.add(_partCard(i));
        gap();
      }
      out.add(PillButton(
        label: _parts.isEmpty ? 'Split this payment' : 'Add another part',
        primary: false,
        icon: Icons.call_split,
        height: 44,
        onTap: () => setState(() => _parts.add(_Part())),
      ));
      if (_parts.isNotEmpty) {
        final total = evalExpression(_amount.text) ?? parsePaise(_amount.text) ?? 0;
        final used = _parts.fold<int>(0, (a, x) => a + (parsePaise(x.amount.text) ?? 0));
        out.add(Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
          child: Text(
            used > total ? 'Parts are ${inr(used - total)} more than the total' : '${inr(total - used)} stays on this entry',
            style: T.small.copyWith(color: used > total ? C.text : C.muted),
          ),
        ));
      }
      gap();
    }

    if (_kind == TxnKind.emi) {
      if (_loans.isEmpty) {
        out.add(const Padding(
          padding: EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Text('Add a loan under Home → Next EMI to track instalments.', style: T.label),
        ));
      } else {
        out.add(const Padding(padding: EdgeInsets.fromLTRB(4, 4, 4, 10), child: Text('Loan', style: T.label)));
        out.add(ChoiceChips<int>(
          options: _loans.map((l) => l.id!).toList(),
          selected: _loanId,
          label: (id) => _loans.firstWhere((l) => l.id == id).name,
          onSelected: (id) => setState(() => _loanId = id),
        ));
        out.add(const SizedBox(height: 16));
      }
    }

    Account? acc;
    for (final a in _accounts) {
      if (a.id == _accountId) acc = a;
    }
    out.add(Row(children: [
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
      const SizedBox(width: 10),
      Expanded(
        child: PickerField(
          label: 'Date',
          value: relativeDay(_at),
          onTap: () async {
            final d = await pickDate(context, _at, last: DateTime.now().add(const Duration(days: 1)));
            if (d != null) setState(() => _at = DateTime(d.year, d.month, d.day, _at.hour, _at.minute));
          },
        ),
      ),
    ]));

    if (_kind == TxnKind.lend || _kind == TxnKind.borrow) {
      gap();
      out.add(PickerField(
        label: 'Due date (optional)',
        value: _due == null ? 'No due date' : fullDate(_due!),
        onTap: () async {
          final d = await pickDate(context, _due ?? DateTime.now().add(const Duration(days: 14)), first: DateTime.now().subtract(const Duration(days: 365)));
          if (d != null) setState(() => _due = d);
        },
        onClear: _due == null ? null : () => setState(() => _due = null),
      ));
    }
    return out;
  }

  Future<void> _pickReceipt(ImageSource src) async {
    final f = await ImagePicker().pickImage(source: src, maxWidth: 1600, imageQuality: 80);
    if (f == null) return;
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory(p.join(dir.path, 'receipts'));
    if (!folder.existsSync()) folder.createSync(recursive: true);
    final dest = p.join(folder.path, 'r_${DateTime.now().millisecondsSinceEpoch}.jpg');
    await File(f.path).copy(dest);
    setState(() => _receipt = dest);
  }

  Widget _receiptRow() {
    final path = _receipt;
    if (path != null && File(path).existsSync()) {
      return Row(children: [
        GestureDetector(
          onTap: () => showDialog<void>(
            context: context,
            builder: (d) => Dialog(
              backgroundColor: Colors.black,
              insetPadding: const EdgeInsets.all(12),
              child: InteractiveViewer(child: Image.file(File(path))),
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.file(File(path), width: 64, height: 64, fit: BoxFit.cover),
          ),
        ),
        const SizedBox(width: 12),
        const Expanded(child: Text('Receipt attached · tap to view', style: T.label)),
        IconButton(
          tooltip: 'Remove receipt',
          icon: const Icon(Icons.close, color: C.muted, size: 18),
          onPressed: () => setState(() => _receipt = null),
        ),
      ]);
    }
    return Row(children: [
      Expanded(
        child: PillButton(
          label: 'Receipt photo',
          primary: false,
          height: 44,
          icon: Icons.photo_camera_outlined,
          onTap: () => _pickReceipt(ImageSource.camera),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: PillButton(
          label: 'From gallery',
          primary: false,
          height: 44,
          icon: Icons.photo_library_outlined,
          onTap: () => _pickReceipt(ImageSource.gallery),
        ),
      ),
    ]);
  }

  Widget _partCard(int i) {
    final x = _parts[i];
    final f = _people[x.forId];
    final cats = _cats.where((c) => c.kind == 'expense').toList();
    return Panel(
      radius: R.tile,
      color: C.tile,
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      child: Column(children: [
        Row(children: [
          Text('Part ${i + 1}', style: T.label),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: x.amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: T.amountStrong.copyWith(fontSize: 18),
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(prefixText: '₹ ', hintText: '0', border: InputBorder.none, isDense: true),
            ),
          ),
          IconButton(
            tooltip: 'Remove part',
            icon: const Icon(Icons.close, size: 18, color: C.muted),
            onPressed: () => setState(() {
              _parts.removeAt(i).amount.dispose();
            }),
          ),
        ]),
        Row(children: [
          Expanded(
            child: PickerField(
              label: 'For',
              value: f?.name ?? 'Me',
              onTap: () async {
                final id = await pickPerson(context, title: 'This part was for');
                if (id == null) return;
                final p = await Repo.i.person(id);
                final people = await Repo.i.peopleById();
                setState(() {
                  _people = people;
                  if (p?.isMe == true) {
                    x.forId = null;
                    x.recoverId = null;
                  } else {
                    x.forId = id;
                    // Splitting with someone usually means they owe you their part
                    // (or whoever their recover rule points to, e.g. Dad).
                    x.recoverId = p?.recoverFromId ?? (p?.isHousehold == true ? null : id);
                  }
                });
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int?>(
                value: x.categoryId,
                isExpanded: true,
                dropdownColor: C.panel,
                hint: const Text('Category', style: T.label),
                style: T.body,
                items: [
                  const DropdownMenuItem<int?>(value: null, child: Text('Same category', style: T.body)),
                  for (final c in cats) DropdownMenuItem<int?>(value: c.id, child: Text(c.name, style: T.body)),
                ],
                onChanged: (v) => setState(() => x.categoryId = v),
              ),
            ),
          ),
        ]),
        PickerField(
          label: 'Owed back by',
          value: _people[x.recoverId]?.name ?? 'Nobody',
          onTap: () async {
            final id = await pickPerson(context, title: 'Who pays this part back?', includeHousehold: false);
            if (id == null) return;
            final people = await Repo.i.peopleById();
            setState(() {
              _people = people;
              x.recoverId = id;
            });
          },
          onClear: x.recoverId == null ? null : () => setState(() => x.recoverId = null),
        ),
      ]),
    );
  }

  bool get _isOtherCategory {
    for (final c in _cats) {
      if (c.id == _categoryId) return c.icon == 'other';
    }
    return false;
  }

  Person? _me() {
    for (final p in _people.values) {
      if (p.isMe) return p;
    }
    return null;
  }
}

class _Part {
  final TextEditingController amount = TextEditingController();
  int? forId;
  int? recoverId;
  int? categoryId;
}
