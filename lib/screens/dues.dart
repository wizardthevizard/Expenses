import 'package:flutter/material.dart';

import '../core/money.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../domain/loans.dart';
import '../ui/tokens.dart';
import '../ui/widgets.dart';
import 'loans.dart';
import 'person_detail.dart';

class _DuesData {
  final List<Person> people;
  final Map<int, PersonBalance> bal;
  final List<LoanStatus> loans;
  const _DuesData(this.people, this.bal, this.loans);
}

class DuesScreen extends StatelessWidget {
  const DuesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Live<_DuesData>(
      load: () async => _DuesData(await Repo.i.people(), await Repo.i.balances(), await allLoanStatus()),
      builder: (context, d) {
        final owe = d.people.where((p) => (d.bal[p.id]?.net ?? 0) > 0).toList()
          ..sort((a, b) => d.bal[b.id]!.net.compareTo(d.bal[a.id]!.net));
        final iOwe = d.people.where((p) => (d.bal[p.id]?.net ?? 0) < 0).toList()
          ..sort((a, b) => d.bal[a.id]!.net.compareTo(d.bal[b.id]!.net));
        final totalIn = owe.fold<int>(0, (a, p) => a + d.bal[p.id]!.net);
        final totalOut = iOwe.fold<int>(0, (a, p) => a - d.bal[p.id]!.net);
        final activeLoans = d.loans.where((l) => !l.loan.closed).toList();
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
          children: [
            const Text('Dues', style: T.title),
            const SizedBox(height: 14),
            Panel(
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text("You'll get", style: T.label),
                    const SizedBox(height: 4),
                    FittedBox(fit: BoxFit.scaleDown, child: Text(inr(totalIn), style: T.display(34))),
                  ]),
                ),
                Container(width: 1, height: 48, color: C.border),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('You owe', style: T.label),
                    const SizedBox(height: 4),
                    FittedBox(fit: BoxFit.scaleDown, child: Text(inr(totalOut), style: T.display(34, c: C.textSecondary))),
                  ]),
                ),
              ]),
            ),
            SectionHeader('Owe you', action: owe.isEmpty ? null : '${owe.length}'),
            if (owe.isEmpty)
              const Panel(radius: R.card, child: EmptyNote('Nobody owes you right now.', icon: Icons.check_circle_outline))
            else
              RowsCard(children: [for (final p in owe) _PersonDue(person: p, amount: d.bal[p.id]!.net)]),
            SectionHeader('You owe', action: iOwe.isEmpty ? null : '${iOwe.length}'),
            if (iOwe.isEmpty)
              const Panel(radius: R.card, child: EmptyNote("You don't owe anyone.", icon: Icons.check_circle_outline))
            else
              RowsCard(children: [for (final p in iOwe) _PersonDue(person: p, amount: -d.bal[p.id]!.net)]),
            SectionHeader('Loans',
                action: 'Manage',
                onAction: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LoansScreen()))),
            if (activeLoans.isEmpty)
              Panel(
                radius: R.card,
                child: Column(children: [
                  const EmptyNote('Track a bike, education or personal loan and its EMIs.', icon: Icons.account_balance_outlined),
                  PillButton(
                    label: 'Add a loan',
                    primary: false,
                    height: 46,
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LoanEditScreen())),
                  ),
                ]),
              )
            else
              RowsCard(children: [for (final l in activeLoans) LoanRow(status: l)]),
          ],
        );
      },
    );
  }
}

class _PersonDue extends StatelessWidget {
  final Person person;
  final int amount;
  const _PersonDue({required this.person, required this.amount});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PersonDetailScreen(personId: person.id!))),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(children: [
            Avatar(person: person, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(person.name, style: T.body),
                if (person.relation != null) Text(person.relation!, style: T.small),
              ]),
            ),
            Text(inr(amount), style: T.amountStrong),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right, color: C.muted, size: 20),
          ]),
        ),
      );
}
