import 'dart:math' as math;

import '../core/dates.dart';

class Instalment {
  final int seq;
  final DateTime due;
  final int emi;
  final int principal;
  final int interest;
  final int balanceAfter;
  const Instalment(this.seq, this.due, this.emi, this.principal, this.interest, this.balanceAfter);
}

/// Monthly EMI in paise for a reducing-balance loan.
int reducingEmi(int principal, int rateBp, int months) {
  if (months <= 0) return principal;
  final r = rateBp / 10000 / 12;
  if (r == 0) return (principal / months).ceil();
  final f = math.pow(1 + r, months);
  return (principal * r * f / (f - 1)).round();
}

/// Monthly payment for simple (flat) interest: total interest spread evenly.
int simpleEmi(int principal, int rateBp, int months) {
  if (months <= 0) return principal;
  final interest = principal * rateBp / 10000 * months / 12;
  return ((principal + interest) / months).round();
}

int emiFor(String type, int principal, int rateBp, int months) => switch (type) {
      'reducing' => reducingEmi(principal, rateBp, months),
      'simple' => simpleEmi(principal, rateBp, months),
      _ => months <= 0 ? principal : (principal / months).ceil(),
    };

/// Full repayment schedule. First instalment is one month after [start].
List<Instalment> schedule({
  required String type,
  required int principal,
  required int rateBp,
  required int months,
  required DateTime start,
  int? emi,
}) {
  final pay = emi ?? emiFor(type, principal, rateBp, months);
  final out = <Instalment>[];
  var bal = principal;
  final flatInterest = type == 'simple' ? (principal * rateBp / 10000 / 12).round() : 0;
  for (var k = 1; k <= months && bal > 0; k++) {
    int interest;
    if (type == 'reducing') {
      interest = (bal * rateBp / 10000 / 12).round();
    } else if (type == 'simple') {
      interest = flatInterest;
    } else {
      interest = 0;
    }
    var principalPart = pay - interest;
    if (principalPart > bal || k == months) principalPart = bal;
    if (principalPart < 0) principalPart = 0;
    bal -= principalPart;
    out.add(Instalment(k, addMonths(start, k), principalPart + interest, principalPart, interest, bal));
  }
  return out;
}
