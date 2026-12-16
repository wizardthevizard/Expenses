import 'package:flutter_test/flutter_test.dart';
import 'package:tabs/sms/sms_parser.dart';

/// Synthetic samples modelled on common Indian bank formats. Replace / extend
/// with real (masked) SMS from your phone: every new format gets a case here.
class Case {
  final String sender;
  final String body;
  final int? amount;
  final bool? debit;
  final String? last4;
  final String? cp;
  final String? ref;
  final String? bank;
  const Case(this.sender, this.body, {this.amount, this.debit, this.last4, this.cp, this.ref, this.bank});
}

const cases = <Case>[
  // HDFC
  Case('VM-HDFCBK-S',
      'Sent Rs.250.00\nFrom HDFC Bank A/C *1234\nTo RAHUL K\nOn 05/12/26\nRef 412345678901\nNot You?\nCall 18002586161/SMS BLOCK UPI to 7308080808',
      amount: 25000, debit: true, last4: '1234', cp: 'RAHUL K', ref: '412345678901', bank: 'HDFC'),
  Case('AD-HDFCBK',
      'Received Rs.500.00 in your HDFC Bank A/c xx1234 from VPA rahul.k@okaxis on 05-12-26. UPI Ref No 412345678902.',
      amount: 50000, debit: false, last4: '1234', cp: 'rahul.k@okaxis', ref: '412345678902', bank: 'HDFC'),
  Case('JD-HDFCBK-T', 'Spent Rs.1,250 On HDFC Bank Card 5678 At AMAZON On 2026-12-05:14:22:10.Not You? To Block+Reissue Call 18002586161',
      amount: 125000, debit: true, last4: '5678', cp: 'AMAZON', bank: 'HDFC'),
  // SBI
  Case('VM-SBIUPI',
      'Dear UPI user A/C X1234 debited by 250.0 on date 05Dec26 trf to SWIGGY Refno 412345678903. If not u? call 1800111109. -SBI',
      amount: 25000, debit: true, last4: '1234', cp: 'SWIGGY', ref: '412345678903', bank: 'SBI'),
  Case('BZ-SBIINB',
      'Dear SBI UPI User, ur A/c X1234 credited by Rs500 on 05Dec26 by (Ref no 412345678904)',
      amount: 50000, debit: false, last4: '1234', ref: '412345678904', bank: 'SBI'),
  Case('AX-CBSSBI',
      'Your A/C XXXXX1234 Credited INR 2,000.00 on 05/12/26 -Deposit by transfer from RAMESH K. Avl Bal INR 12,345.67-SBI',
      amount: 200000, debit: false, last4: '1234', cp: 'RAMESH K', bank: 'SBI'),
  // ICICI
  Case('VK-ICICIB',
      'ICICI Bank Acct XX234 debited for Rs 180.00 on 05-Dec-26; ARJUN credited. UPI:412345678905. Call 18002662 for dispute. SMS BLOCK 234 to 9215676766.',
      amount: 18000, debit: true, last4: '234', cp: 'ARJUN', ref: '412345678905', bank: 'ICICI'),
  Case('VK-ICICIT',
      'INR 1,140.00 spent using ICICI Bank Card XX9012 on 05-Dec-26 on DMART. Avl Limit: INR 50,000.00. If not you, call 1800 2662/SMS BLOCK 9012 to 9215676766',
      amount: 114000, debit: true, last4: '9012', cp: 'DMART', bank: 'ICICI'),
  // Axis
  Case('AX-AXISBK',
      'Debit INR 300.00\nAxis Bank A/c XX1234\n05-12-26 14:22:10\nUPI/P2M/412345678906/HPCL PETROL PUMP\nNot you? SMS BLOCKUPI Cust ID to 919951860002\nAxis Bank',
      amount: 30000, debit: true, last4: '1234', cp: 'HPCL PETROL PUMP', ref: '412345678906', bank: 'Axis'),
  Case('AX-AXISBK',
      'INR 500.00 credited\nA/c no. XX1234\n05-12-26, 14:22:10 IST\nUPI/P2A/412345678907/RAHUL K\n- Axis Bank',
      amount: 50000, debit: false, last4: '1234', cp: 'RAHUL K', ref: '412345678907', bank: 'Axis'),
  // IDBI
  Case('VM-IDBIBK',
      'Your IDBI Bank A/C NN1234 is debited for INR 120.00 towards UPI/412345678908/chaiwala@ybl on 05-12-2026. Avl Bal INR 4,321.00',
      amount: 12000, debit: true, last4: '1234', ref: '412345678908', bank: 'IDBI'),
  Case('AD-IDBIBK',
      'Your IDBI Bank A/C NN1234 is credited for INR 500.00 by UPI/412345678913/rahul.k@okaxis on 05-12-2026. Avl Bal INR 1,234.00',
      amount: 50000, debit: false, last4: '1234', cp: 'rahul.k@okaxis', ref: '412345678913', bank: 'IDBI'),
  Case('VM-HDFCBK',
      'Rs.60.00 debited from a/c **1234 on 05-12-26 to VPA chaiwala@ybl(UPI Ref No 412345678912). Not you? Call on 18002586161 to report',
      amount: 6000, debit: true, last4: '1234', cp: 'chaiwala@ybl', ref: '412345678912', bank: 'HDFC'),
  // Union Bank
  Case('AD-UNIONB',
      'A/c *1234 Debited for Rs:250.00 on 05-12-2026 14:22:10 by Mob Bk ref no 412345678909 Avl Bal Rs:1234.00.If not you, Fwd this SMS to 9223008486 to block UPI.-Union Bank of India',
      amount: 25000, debit: true, last4: '1234', ref: '412345678909', bank: 'Union'),
  Case('AD-UNIONB',
      'A/c *1234 Credited for Rs:500.00 on 05-12-2026 14:22:10 by Mob Bk ref no 412345678910 Avl Bal Rs:1734.00.-Union Bank of India',
      amount: 50000, debit: false, last4: '1234', ref: '412345678910', bank: 'Union'),
];

const ignored = <List<String>>[
  ['VM-HDFCBK', '123456 is your OTP for txn of Rs.250 at AMAZON. Valid for 5 mins. Do not share.'],
  ['AD-ICICIB', 'Your loan EMI of Rs 2,500 is due on 10-Dec-26. Please maintain balance.'],
  ['VM-SBIUPI', 'RAHUL K has requested money from you on PhonePe. On approving, INR 500 will be debited.'],
  ['+919876543210', 'Sent Rs.250.00 to you, check'],
  ['AX-AXISBK', 'Get a pre-approved personal loan of Rs 5,00,000 at 10.5%. Apply now'],
];

String short(String s) => (s.length > 30 ? s.substring(0, 30) : s).replaceAll('\n', ' ');

void main() {
  group('parses bank SMS', () {
    for (final c in cases) {
      test('${c.sender}: ${short(c.body)}', () {
        final p = SmsParser.parse(c.sender, c.body);
        expect(p, isNotNull, reason: 'should parse');
        if (c.amount != null) expect(p!.amount, c.amount);
        if (c.debit != null) expect(p!.isDebit, c.debit);
        if (c.last4 != null) expect(p!.last4, c.last4);
        if (c.cp != null) expect(p!.counterparty, c.cp);
        if (c.ref != null) expect(p!.ref, c.ref);
        if (c.bank != null) expect(p!.bank, c.bank);
      });
    }
  });

  group('ignores non-transactions', () {
    for (final c in ignored) {
      test(short(c[1]), () => expect(SmsParser.parse(c[0], c[1]), isNull));
    }
  });

  test('first digits mask (some HDFC SMS)', () {
    final p = SmsParser.parse('VM-HDFCBK', 'Rs.120.00 debited from A/c 5010XXXXXXXX on 05-12-26 to VPA chaiwala@ybl. UPI Ref No 412345678920');
    expect(p, isNotNull);
    expect(p!.last4, '5010');
  });

  group('AutoPay mandates', () {
    final m = <List<String>>[
      ['VM-HDFCBK', 'Your UPI AutoPay mandate for NETFLIX of Rs.649.00 has been successfully created on HDFC Bank A/c XX1234.', 'NETFLIX', 'created', '64900'],
      ['AD-ICICIB', 'UPI-Mandate for Rs 199.00 is successfully created towards Spotify India from A/c XX1234 -ICICI', 'Spotify India', 'created', '19900'],
      ['VM-SBIUPI', 'Your UPI AutoPay for JioHotstar of Rs 149 has been revoked. -SBI', 'JioHotstar', 'cancelled', '14900'],
      ['VM-HDFCBK', 'Rs.649.00 will be debited from your A/c XX1234 on 10-12-26 towards NETFLIX for UPI AutoPay. -HDFC', 'NETFLIX', 'upcoming', '64900'],
    ];
    for (final c in m) {
      test(c[2] + ' ' + c[3], () {
        expect(SmsParser.parse(c[0], c[1]), isNull, reason: 'not a completed payment');
        final x = SmsParser.parseMandate(c[0], c[1]);
        expect(x, isNotNull);
        expect(x!.merchant, c[2]);
        expect(x.action, c[3]);
        expect(x.amount, int.parse(c[4]));
      });
    }
  });

  test('bank fees and fines', () {
    const mab = 'Rs.590.00 debited from A/c XX1234 on 05-12-26 towards Non Maintenance of Min Avg Bal charges. -HDFC Bank';
    final p = SmsParser.parse('VM-HDFCBK', mab);
    expect(p, isNotNull);
    expect(p!.amount, 59000);
    expect(SmsParser.isBankFee(mab), isTrue);
    expect(SmsParser.feeLabel(mab), 'Minimum balance fine');
    const sms = 'Your A/c XX1234 is debited with INR 17.70 on 05-12-26 towards SMS Alert charges. -SBI';
    expect(SmsParser.isBankFee(sms), isTrue);
    expect(SmsParser.feeLabel(sms), 'SMS alert charges');
    expect(SmsParser.isBankFee('Sent Rs.250.00 From HDFC Bank A/C *1234 To RAHUL K On 05/12/26 Ref 412345678901'), isFalse);
  });

  test('available balance in bank SMS', () {
    expect(SmsParser.balance('Rs.250.00 debited from A/c XX1234 to VPA a@okaxis. Avl Bal: INR 10,806.29 -HDFC Bank'), 1080629);
    expect(SmsParser.balance('INR 500 credited to A/c no. XX5678. Avl bal Rs.1234.5. -SBI'), 123450);
    expect(SmsParser.balance('Your a/c XX9999 debited Rs 100. Available Balance: Rs 2,000.00 Axis Bank'), 200000);
    expect(SmsParser.balance('Rs.590 debited towards Non Maintenance of Min Avg Bal charges'), isNull);
    expect(SmsParser.balance('Avl Bal: -INR 50.00'), -5000);
    expect(SmsParser.accountDigits('Avl Bal for A/c XX1234 is Rs 10'), '1234');
  });

  test('reversals and refunds', () {
    final r = SmsParser.parseReversal('VM-HDFCBK',
        'Rs.500.00 credited back to your A/c XX1234 for failed UPI txn Ref 412345678901. -HDFC Bank');
    expect(r, isNotNull);
    expect(r!.amount, 50000);
    expect(r.ref, '412345678901');
    expect(SmsParser.parseReversal('VM-SBIUPI', 'Your txn of Rs 200 was reversed to A/c X4321 on 05-12-26'), isNotNull);
    expect(SmsParser.parseReversal('VM-SBIUPI', 'Txn failed. Amount Rs 200 will be refunded within 5 working days'), isNull);
    expect(SmsParser.parseReversal('VM-HDFCBK', 'Rs.250.00 debited from A/c XX1234 to VPA a@okaxis'), isNull);
    expect(SmsParser.isRefund('Refund of Rs 299 from AMAZON credited to your A/c XX1234'), isTrue);
  });

  test('ATM withdrawals and medical payees', () {
    expect(SmsParser.isAtmWithdrawal('Rs.2000 withdrawn at HDFC ATM from A/c XX1234'), isTrue);
    expect(SmsParser.isAtmWithdrawal('Rs.250.00 debited from A/c XX1234 to VPA a@okaxis'), isFalse);
    expect(SmsParser.medicalHint('APOLLO PHARMACY'), 'medicine');
    expect(SmsParser.medicalHint('MedPlus Kacharam'), 'medicine');
    expect(SmsParser.medicalHint('Sri Sai Clinic'), 'doctor');
    expect(SmsParser.medicalHint('Swiggy'), isNull);
  });

  test('sender header normalisation', () {
    expect(SmsParser.header('VM-HDFCBK-S'), 'HDFCBK');
    expect(SmsParser.header('JD-SBIUPI'), 'SBIUPI');
    expect(SmsParser.isBusinessSender('+919876543210'), isFalse);
  });
}
