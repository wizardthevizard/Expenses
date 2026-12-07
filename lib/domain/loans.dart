import '../data/models.dart';
import '../data/repo.dart';
import 'emi.dart';

class LoanStatus {
  final Loan loan;
  final List<Instalment> plan;
  final List<Txn> payments;
  const LoanStatus(this.loan, this.plan, this.payments);

  int get paidCount => payments.length;
  int get paidTotal => payments.fold(0, (a, t) => a + t.amount);
  Instalment? get next => paidCount < plan.length ? plan[paidCount] : null;
  int get remaining {
    final n = next;
    if (n == null) return 0;
    return n.balanceAfter + n.principal;
  }

  double get progress => plan.isEmpty ? 1 : (paidCount / plan.length).clamp(0, 1).toDouble();
}

Future<LoanStatus> loanStatus(Loan l) async {
  final plan = schedule(
    type: l.interestType,
    principal: l.principal,
    rateBp: l.rateBp,
    months: l.tenureMonths,
    start: l.start,
    emi: l.emi > 0 ? l.emi : null,
  );
  final pays = l.id == null ? <Txn>[] : await Repo.i.loanPayments(l.id!);
  return LoanStatus(l, plan, pays);
}

Future<List<LoanStatus>> allLoanStatus() async {
  final out = <LoanStatus>[];
  for (final l in await Repo.i.loans()) {
    out.add(await loanStatus(l));
  }
  return out;
}
