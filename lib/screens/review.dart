import 'package:flutter/material.dart';

import '../core/dates.dart';
import '../core/money.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../sms/sms_ingest.dart';
import '../ui/tokens.dart';
import '../ui/widgets.dart';
import 'add_txn.dart';

class _RD {
  final List<Txn> drafts;
  final Map<int, Person> people;
  final Map<int, Category> cats;
  final List<Category> quick;
  final Map<int, Account> accounts;
  const _RD(this.drafts, this.people, this.cats, this.quick, this.accounts);
}

/// Inbox of transactions found in SMS, waiting for a quick confirm.
class ReviewScreen extends StatelessWidget {
  const ReviewScreen({super.key});

  Future<_RD> _load() async {
    final r = Repo.i;
    final cats = await r.categories();
    return _RD(
      await r.drafts(),
      await r.peopleById(),
      {for (final c in cats) c.id!: c},
      cats,
      {for (final a in await r.accounts()) a.id!: a},
    );
  }

  Future<void> _confirm(Txn t, {int? categoryId}) async {
    final c = t.copyWith(status: 'confirmed', categoryId: categoryId);
    await Repo.i.updateTxn(c);
    if (categoryId != null) await SmsIngest.remember(c);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.ground,
      body: SafeArea(
        child: Live<_RD>(
          load: _load,
          builder: (context, d) => Column(children: [
            ScreenHeader('Review', actions: [
              if (d.drafts.length > 1)
                TextButton(
                  onPressed: () async {
                    final ok = await confirm(context, 'Confirm all ${d.drafts.length}?',
                        'They will be saved as they are. You can edit any of them later.',
                        yes: 'Confirm all');
                    if (!ok) return;
                    for (final t in d.drafts) {
                      await Repo.i.updateTxn(t.copyWith(status: 'confirmed'));
                    }
                  },
                  child: const Text('Confirm all', style: TextStyle(color: C.text, fontWeight: FontWeight.w600)),
                ),
            ]),
            Expanded(
              child: d.drafts.isEmpty
                  ? ListView(padding: const EdgeInsets.all(16), children: const [
                      Panel(
                        radius: R.card,
                        child: EmptyNote('All caught up. New bank SMS will show up here for a quick check.',
                            icon: Icons.mark_email_read_outlined),
                      ),
                    ])
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                      itemCount: d.drafts.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, i) => _DraftCard(
                        t: d.drafts[i],
                        data: d,
                        onConfirm: (cat) => _confirm(d.drafts[i], categoryId: cat),
                        onIgnore: () async {
                          final t = d.drafts[i];
                          await Repo.i.ignoreDraft(t);
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(SnackBar(
                              content: Text('Ignored ${inr(t.amount)}'),
                              duration: const Duration(seconds: 6),
                              action: SnackBarAction(
                                label: 'Undo',
                                textColor: C.white,
                                onPressed: () => SmsIngest.undoIgnore(t),
                              ),
                            ));
                        },
                        onEdit: () => Navigator.of(context)
                            .push(MaterialPageRoute(builder: (_) => AddTxnScreen(existing: d.drafts[i]))),
                      ),
                    ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _DraftCard extends StatelessWidget {
  final Txn t;
  final _RD data;
  final void Function(int? categoryId) onConfirm;
  final VoidCallback onIgnore;
  final VoidCallback onEdit;
  const _DraftCard({required this.t, required this.data, required this.onConfirm, required this.onIgnore, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    final out = TxnKind.isOut(t.kind);
    final person = data.people[t.personId];
    final cat = data.cats[t.categoryId];
    final acc = data.accounts[t.accountId];
    final kindName = TxnKind.label(t.kind);
    final quick = data.quick.where((c) => c.kind == (out ? 'expense' : 'income')).take(out ? 6 : 4).toList();
    return Material(
      color: C.panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(R.card), side: const BorderSide(color: C.border)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onEdit,
        child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          person != null ? Avatar(person: person, size: 40) : CategoryBadge(out ? Icons.north : Icons.south, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(person?.name ?? t.counterparty ?? (out ? 'Payment' : 'Money received'),
                  style: T.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(
                [kindName, if (cat != null) cat.name, if (acc != null) acc.name, '${relativeDay(t.at)} ${timeOfDay(t.at)}']
                    .join(' · '),
                style: T.small,
                maxLines: 2,
              ),
            ]),
          ),
          Text(inr(out ? -t.amount : t.amount, sign: !out), style: T.display(22, w: FontWeight.w600)),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final c in quick)
            ActionChip(
              avatar: Icon(iconFor(c.icon), size: 16, color: C.textSecondary),
              label: Text(c.name, style: const TextStyle(fontFamily: T.family, color: C.text, fontSize: 13)),
              backgroundColor: C.tile,
              side: const BorderSide(color: C.borderStrong),
              shape: const StadiumBorder(),
              onPressed: () => onConfirm(c.id),
            ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: PillButton(label: 'Ignore', primary: false, height: 44, onTap: onIgnore)),
          const SizedBox(width: 8),
          Expanded(child: PillButton(label: 'Confirm', height: 44, onTap: () => onConfirm(null))),
        ]),
        const SizedBox(height: 6),
        const Center(child: Text('Tap the payment to change details', style: T.small)),
      ]),
        ),
      ),
    );
  }
}
