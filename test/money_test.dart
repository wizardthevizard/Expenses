import 'package:flutter_test/flutter_test.dart';
import 'package:tabs/core/money.dart';
import 'package:tabs/domain/emi.dart';
import 'package:tabs/sms/subscriptions.dart';

void main() {
  test('Indian grouping', () {
    expect(inr(0), '₹0');
    expect(inr(99900), '₹999');
    expect(inr(1846050), '₹18,460.50');
    expect(inr(12500000), '₹1,25,000');
    expect(inr(1234567800), '₹1,23,45,678');
    expect(inr(-25000, sign: true), '−₹250');
    expect(inr(50000, sign: true), '+₹500');
  });

  test('keypad expressions', () {
    expect(evalExpression('120+45'), 16500);
    expect(evalExpression('100-25.5'), 7450);
    expect(evalExpression('12.5'), 1250);
    expect(evalExpression('120+'), isNull);
    expect(evalExpression(''), isNull);
  });

  test('EMI', () {
    // ₹1,00,000 at 12% for 12 months ≈ ₹8,885
    expect((reducingEmi(10000000, 1200, 12) / 100).round(), 8885);
    expect(reducingEmi(1200000, 0, 12), 100000);
    final s = schedule(type: 'reducing', principal: 10000000, rateBp: 1200, months: 12, start: DateTime(2026, 1, 1));
    expect(s.length, 12);
    expect(s.last.balanceAfter, 0);
    expect(s.first.due, DateTime(2026, 2, 1));
  });

  test('subscription names', () {
    expect(Subs.displayName('SPOTIFY INDIA PVT LTD'), 'Spotify');
    expect(Subs.key('Spotify India'), 'spotify');
    expect(Subs.isSubscription('SPOTIFY INDIA PVT LTD', 'Rs.299 debited from HDFC A/c XX5137'), isTrue);
    expect(Subs.isSubscription('RAHUL K', 'Sent Rs.250 to RAHUL K'), isFalse);
    expect(Subs.isSubscription('NETFLIX', 'Rs.649 debited for UPI AutoPay'), isTrue);
  });

  test('javaHash matches Java String.hashCode', () {
    expect(javaHash(''), '0');
    expect(javaHash('a'), '97');
    expect(javaHash('hello'), '99162322');
    expect(javaHash('Rs.250 debited ₹'), isNotEmpty);
    // Overflows wrap to negative like Java.
    expect(javaHash('polygenelubricants'), '-2147483648');
  });
}
