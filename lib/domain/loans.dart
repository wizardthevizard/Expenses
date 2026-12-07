import '../data/models.dart';
import '../data/repo.dart';
import 'emi.dart';

class LoanStatus {
  final Loan loan;
  final List<Instalment> plan;
  final List<Txn> payments;
  final int prepaid;
  const LoanStatus(this.loan, this.plan, this.payments, [this.prepaid = 0]);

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
  final base = schedule(
    type: l.interestType,
    principal: l.principal,
    rateBp: l.rateBp,
    months: l.tenureMonths,
    start: l.start,
    emi: l.emi > 0 ? l.emi : null,
  );
  if (l.id == null) return LoanStatus(l, base, const []);
  final pays = await Repo.i.loanPayments(l.id!);
  final pre = await Repo.i.loanPrepayments(l.id!);
  final preTotal = pre.fold<int>(0, (a, t) => a + t.amount);
  var plan = base;
  if (preTotal > 0 && base.isNotEmpty) {
    // Same EMI, shorter tenure: re-plan the rest from what is still owed.
    final k = pays.length > base.length ? base.length : pays.length;
    final owedBefore = k == 0 ? l.principal : base[k - 1].balanceAfter;
    final owed = owedBefore - preTotal;
    final from = k == 0 ? l.start : base[k - 1].due;
    final rest = owed <= 0
        ? <Instalment>[]
        : schedule(
            type: l.interestType,
            principal: owed,
            rateBp: l.rateBp,
            months: base.length - k,
            start: from,
            emi: base.first.emi,
          );
    plan = [
      ...base.take(k),
      for (final x in rest) Instalment(k + x.seq, x.due, x.emi, x.principal, x.interest, x.balanceAfter),
    ];
  }
  return LoanStatus(l, plan, pays, preTotal);
}

Future<List<LoanStatus>> allLoanStatus() async {
  final out = <LoanStatus>[];
  for (final l in await Repo.i.loans()) {
    out.add(await loanStatus(l));
  }
  return out;
}
