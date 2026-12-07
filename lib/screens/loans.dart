import 'package:flutter/material.dart';

import '../core/dates.dart';
import '../core/money.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../domain/emi.dart';
import '../domain/loans.dart';
import '../ui/pickers.dart';
import '../ui/tokens.dart';
import '../ui/widgets.dart';
import 'add_txn.dart';

class LoansScreen extends StatelessWidget {
  const LoansScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.ground,
      body: SafeArea(
        child: Column(children: [
          ScreenHeader('Loans', actions: [
            RoundButton(
              icon: Icons.add,
              tooltip: 'Add loan',
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LoanEditScreen())),
            ),
          ]),
          Expanded(
            child: Live<List<LoanStatus>>(
              load: allLoanStatus,
              builder: (context, loans) => ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                children: [
                  if (loans.isEmpty)
                    Panel(
                      radius: R.card,
                      child: Column(children: [
                        const EmptyNote('No loans yet. Add one to see its EMI schedule and match EMI SMS automatically.',
                            icon: Icons.account_balance_outlined),
                        PillButton(
                          label: 'Add a loan',
                          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LoanEditScreen())),
                        ),
                      ]),
                    )
                  else
                    RowsCard(children: [for (final l in loans) LoanRow(status: l)]),
                ],
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class LoanRow extends StatelessWidget {
  final LoanStatus status;
  const LoanRow({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final l = status.loan;
    final next = status.next;
    return InkWell(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => LoanDetailScreen(loanId: l.id!))),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            CategoryBadge(l.direction == 'taken' ? Icons.account_balance_outlined : Icons.handshake_outlined, size: 38),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.name, style: T.body),
                Text(
                  l.closed
                      ? 'Closed'
                      : next == null
                          ? 'All instalments paid'
                          : 'Next ${inr(next.emi)} on ${dayMonth(next.due)}',
                  style: T.small,
                ),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(inr(status.remaining), style: T.amountStrong),
              const Text('left', style: T.small),
            ]),
          ]),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: status.progress,
              minHeight: 6,
              backgroundColor: const Color(0xFF1A1A1A),
              valueColor: const AlwaysStoppedAnimation(C.textSecondary),
            ),
          ),
          const SizedBox(height: 4),
          Text('${status.paidCount} of ${status.plan.length} paid', style: T.small),
        ]),
      ),
    );
  }
}

class LoanDetailScreen extends StatelessWidget {
  final int loanId;
  const LoanDetailScreen({super.key, required this.loanId});

  Future<LoanStatus?> _load() async {
    final l = await Repo.i.loan(loanId);
    return l == null ? null : loanStatus(l);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.ground,
      body: SafeArea(
        child: Live<LoanStatus?>(
          load: _load,
          builder: (context, s) {
            if (s == null) return const EmptyNote('Loan removed.');
            final l = s.loan;
            final interestTotal = s.plan.fold<int>(0, (a, x) => a + x.interest);
            return Column(children: [
              ScreenHeader(l.name, actions: [
                RoundButton(
                  icon: Icons.edit_outlined,
                  tooltip: 'Edit loan',
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => LoanEditScreen(loan: l))),
                ),
              ]),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  children: [
                    Panel(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('Outstanding principal', style: T.label),
                        const SizedBox(height: 4),
                        Text(inr(s.remaining), style: T.display(48)),
                        const SizedBox(height: 14),
                        Row(children: [
                          Expanded(child: _kv('EMI', inr(s.plan.isEmpty ? 0 : s.plan.first.emi))),
                          Expanded(child: _kv('Rate', '${(l.rateBp / 100).toStringAsFixed(2)}%')),
                          Expanded(child: _kv('Interest total', inr(interestTotal))),
                        ]),
                        const SizedBox(height: 14),
                        if (!l.closed && s.next != null)
                          SizedBox(
                            width: double.infinity,
                            child: PillButton(
                              label: 'Record EMI ${inr(s.next!.emi)}',
                              icon: Icons.check,
                              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                                builder: (_) => AddTxnScreen(
                                  initialKind: l.direction == 'taken' ? TxnKind.emi : TxnKind.income,
                                  initialAmount: s.next!.emi,
                                  initialLoanId: l.id,
                                ),
                              )),
                            ),
                          ),
                      ]),
                    ),
                    if (!l.closed && l.direction == 'taken' && s.next != null) ...[
                      const SizedBox(height: 8),
                      PillButton(
                        label: 'Prepay (pay extra principal)',
                        primary: false,
                        height: 46,
                        icon: Icons.fast_forward_outlined,
                        onTap: () => _prepay(context, l),
                      ),
                    ],
                    if (s.prepaid > 0)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
                        child: Text('Prepaid ${inr(s.prepaid)} so far. Same EMI, so the loan ends sooner.', style: T.small),
                      ),
                    if (l.smsHint != null && l.smsHint!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
                        child: Text('EMI SMS mentioning "${l.smsHint}" are matched to this loan.', style: T.small),
                      ),
                    const SectionHeader('Schedule'),
                    RowsCard(children: [
                      for (final x in s.plan)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(children: [
                            Icon(
                              x.seq <= s.paidCount ? Icons.check_circle : Icons.radio_button_unchecked,
                              size: 18,
                              color: x.seq <= s.paidCount ? C.text : C.muted,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('#${x.seq} · ${fullDate(x.due)}', style: T.body),
                                Text('Principal ${inr(x.principal)} · Interest ${inr(x.interest)}', style: T.small),
                              ]),
                            ),
                            Text(inr(x.emi), style: x.seq <= s.paidCount ? T.amount.copyWith(color: C.muted) : T.amount),
                          ]),
                        ),
                    ]),
                  ],
                ),
              ),
            ]);
          },
        ),
      ),
    );
  }

  Future<void> _prepay(BuildContext context, Loan l) async {
    final c = TextEditingController();
    final v = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: C.panel,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(R.card), side: const BorderSide(color: C.border)),
        title: const Text('Prepay', style: T.title),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: TextInputType.number,
          style: T.body,
          decoration: fieldDecoration('Extra amount paid', prefix: '₹ '),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel', style: TextStyle(color: C.textSecondary))),
          TextButton(
            onPressed: () => Navigator.pop(d, c.text),
            child: const Text('Save', style: TextStyle(color: C.text, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
    final amount = parsePaise(v ?? '');
    if (amount == null || amount <= 0) return;
    final accounts = await Repo.i.accounts();
    await Repo.i.addTxn(Txn(
      kind: TxnKind.emi,
      amount: amount,
      at: DateTime.now(),
      accountId: accounts.isEmpty ? null : accounts.first.id,
      loanId: l.id,
      note: 'Prepayment · ${l.name}',
      ref: 'prepay',
    ));
  }

  Widget _kv(String k, String v) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(k, style: T.small),
        const SizedBox(height: 2),
        Text(v, style: T.amountStrong),
      ]);
}

class LoanEditScreen extends StatefulWidget {
  final Loan? loan;
  const LoanEditScreen({super.key, this.loan});

  @override
  State<LoanEditScreen> createState() => _LoanEditScreenState();
}

class _LoanEditScreenState extends State<LoanEditScreen> {
  late String _direction;
  late String _type;
  late DateTime _start;
  late final TextEditingController _name;
  late final TextEditingController _lender;
  late final TextEditingController _principal;
  late final TextEditingController _rate;
  late final TextEditingController _tenure;
  late final TextEditingController _emi;
  late final TextEditingController _hint;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    final l = widget.loan;
    _direction = l?.direction ?? 'taken';
    _type = l?.interestType ?? 'reducing';
    _start = l?.start ?? DateTime.now();
    _closed = l?.closed ?? false;
    _name = TextEditingController(text: l?.name ?? '');
    _lender = TextEditingController(text: l?.lender ?? '');
    _principal = TextEditingController(text: l == null ? '' : (l.principal / 100).toStringAsFixed(0));
    _rate = TextEditingController(text: l == null ? '' : (l.rateBp / 100).toString());
    _tenure = TextEditingController(text: l == null ? '12' : '${l.tenureMonths}');
    _emi = TextEditingController(text: l == null || l.emi == 0 ? '' : (l.emi / 100).toStringAsFixed(0));
    _hint = TextEditingController(text: l?.smsHint ?? '');
  }

  @override
  void dispose() {
    for (final c in [_name, _lender, _principal, _rate, _tenure, _emi, _hint]) {
      c.dispose();
    }
    super.dispose();
  }

  int get _principalPaise => parsePaise(_principal.text) ?? 0;
  int get _rateBp => ((double.tryParse(_rate.text.trim()) ?? 0) * 100).round();
  int get _months => int.tryParse(_tenure.text.trim()) ?? 0;
  int get _computedEmi => _principalPaise > 0 && _months > 0 ? emiFor(_type, _principalPaise, _rateBp, _months) : 0;

  Future<void> _save() async {
    if (_name.text.trim().isEmpty || _principalPaise <= 0 || _months <= 0) {
      toast(context, 'Enter a name, amount and tenure');
      return;
    }
    final custom = parsePaise(_emi.text);
    await Repo.i.saveLoan(Loan(
      id: widget.loan?.id,
      direction: _direction,
      name: _name.text.trim(),
      lender: _lender.text.trim().isEmpty ? null : _lender.text.trim(),
      principal: _principalPaise,
      rateBp: _rateBp,
      interestType: _type,
      start: _start,
      tenureMonths: _months,
      emi: custom ?? _computedEmi,
      smsHint: _hint.text.trim().isEmpty ? null : _hint.text.trim(),
      closed: _closed,
    ));
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.loan != null;
    return Scaffold(
      backgroundColor: C.ground,
      body: SafeArea(
        child: Column(children: [
          ScreenHeader(editing ? 'Edit loan' : 'New loan', actions: [
            if (editing)
              RoundButton(
                icon: Icons.delete_outline,
                tooltip: 'Delete loan',
                onTap: () async {
                  final ok = await confirm(context, 'Delete this loan?', 'Recorded EMI payments stay as expenses.');
                  if (!ok) return;
                  await Repo.i.deleteLoan(widget.loan!.id!);
                  if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
                },
              ),
          ]),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                ChoiceChips<String>(
                  options: const ['taken', 'given'],
                  selected: _direction,
                  label: (v) => v == 'taken' ? 'I took a loan' : 'I gave a loan',
                  onSelected: (v) => setState(() => _direction = v),
                ),
                const SizedBox(height: 14),
                TextField(controller: _name, style: T.body, textCapitalization: TextCapitalization.sentences, decoration: fieldDecoration('Name', hint: 'Bike loan, Education loan')),
                const SizedBox(height: 10),
                TextField(controller: _lender, style: T.body, textCapitalization: TextCapitalization.words, decoration: fieldDecoration(_direction == 'taken' ? 'Lender' : 'Borrower', hint: 'HDFC Bank, Uncle…')),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _principal,
                      style: T.body,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setState(() {}),
                      decoration: fieldDecoration('Amount', prefix: '₹ '),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _rate,
                      style: T.body,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {}),
                      decoration: fieldDecoration('Interest % / year'),
                    ),
                  ),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _tenure,
                      style: T.body,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setState(() {}),
                      decoration: fieldDecoration('Months'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: PickerField(
                      label: 'Started on',
                      value: fullDate(_start),
                      onTap: () async {
                        final d = await pickDate(context, _start, last: DateTime.now().add(const Duration(days: 365)));
                        if (d != null) setState(() => _start = d);
                      },
                    ),
                  ),
                ]),
                const SizedBox(height: 14),
                const Padding(padding: EdgeInsets.fromLTRB(4, 0, 4, 8), child: Text('Interest type', style: T.label)),
                ChoiceChips<String>(
                  options: const ['reducing', 'simple', 'none'],
                  selected: _type,
                  label: (v) => switch (v) { 'reducing' => 'Reducing (bank EMI)', 'simple' => 'Flat / simple', _ => 'No interest' },
                  onSelected: (v) => setState(() => _type = v),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _emi,
                  style: T.body,
                  keyboardType: TextInputType.number,
                  decoration: fieldDecoration('EMI (optional)', hint: _computedEmi > 0 ? 'Calculated: ${inr(_computedEmi)}' : null, prefix: '₹ '),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _hint,
                  style: T.body,
                  decoration: fieldDecoration('EMI SMS contains (optional)', hint: 'Loan a/c last digits or lender name'),
                ),
                if (editing) ...[
                  const SizedBox(height: 14),
                  ToggleRow(
                    icon: Icons.task_alt,
                    label: 'Loan closed',
                    value: _closed,
                    onChanged: (v) => setState(() => _closed = v),
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: SizedBox(width: double.infinity, child: PillButton(label: 'Save loan', icon: Icons.check, onTap: _save)),
          ),
        ]),
      ),
    );
  }
}
