/// Turns Indian bank / UPI SMS into structured transactions. Pure Dart so it
/// can be unit tested. See docs/SMS_PARSING.md.
library;

class ParsedSms {
  final int amount; // paise
  final bool isDebit;
  final String? bank;
  final String? last4;
  final String? counterparty;
  final String? vpa;
  final String? ref;
  final bool isCard;
  final bool confident;

  const ParsedSms({
    required this.amount,
    required this.isDebit,
    this.bank,
    this.last4,
    this.counterparty,
    this.vpa,
    this.ref,
    this.isCard = false,
    this.confident = true,
  });

  @override
  String toString() =>
      'ParsedSms(${isDebit ? 'DEBIT' : 'CREDIT'} $amount, bank=$bank, last4=$last4, cp=$counterparty, vpa=$vpa, ref=$ref)';
}

/// An AutoPay / UPI mandate / standing-instruction message.
class ParsedMandate {
  final String merchant;
  final int? amount;
  final String action; // created | cancelled | paused | resumed | upcoming
  const ParsedMandate(this.merchant, this.amount, this.action);
  @override
  String toString() => 'ParsedMandate($action $merchant $amount)';
}

class SmsParser {
  /// Sender header codes (after stripping the "XY-" prefix) -> bank name.
  static const bankSenders = <String, String>{
    'HDFCBK': 'HDFC', 'HDFCBN': 'HDFC', 'HDFCCC': 'HDFC',
    'SBIUPI': 'SBI', 'SBIINB': 'SBI', 'SBMSMS': 'SBI', 'CBSSBI': 'SBI', 'ATMSBI': 'SBI', 'SBICRD': 'SBI', 'SBIPSG': 'SBI', 'SBYONO': 'SBI',
    'ICICIB': 'ICICI', 'ICICIT': 'ICICI', 'ICICIO': 'ICICI',
    'AXISBK': 'Axis', 'AXISBN': 'Axis', 'AXISCC': 'Axis',
    'IDBIBK': 'IDBI', 'IDBIBA': 'IDBI',
    'UNIONB': 'Union', 'UBOIBK': 'Union', 'UBOI': 'Union', 'UNIONK': 'Union',
    'KOTAKB': 'Kotak', 'PNBSMS': 'PNB', 'BOIIND': 'BOI', 'CANBNK': 'Canara', 'YESBNK': 'Yes', 'INDUSB': 'IndusInd',
    'PAYTMB': 'Paytm', 'AIRBNK': 'Airtel',
  };

  static const _bodyBanks = <String, String>{
    'hdfc': 'HDFC',
    'sbi': 'SBI',
    'state bank': 'SBI',
    'icici': 'ICICI',
    'axis': 'Axis',
    'idbi': 'IDBI',
    'union bank': 'Union',
    'kotak': 'Kotak',
  };

  static final _ignore = RegExp(
      r'\b(otp|one[\s-]?time password|verification code|is your code|cvv)\b|'
      r'pre-?approved|loan offer|\boffer\b|cashback upto|kyc|'
      r'will be (debited|deducted|charged)|is due|due on|due date|minimum (amount )?due|'
      r'has requested|requested money|collect request|request(ed)? (rs|inr)|'
      r'failed|declined|unsuccessful|reversed? (will|shall)',
      caseSensitive: false);

  static final _debitWords = RegExp(
      r'\b(debited|debit|sent|paid|spent|withdrawn|withdrawal|purchase|purchased|transferred to|trf to|dr\b|txn of|used at|deducted)',
      caseSensitive: false);
  static final _creditWords =
      RegExp(r'\b(credited|credit alert|received|deposited|refund(ed)?|cr\b|added to)', caseSensitive: false);

  static final _amountAnchored = RegExp(
      r'(?:debited|credited|debit|credit)\s*(?:by|with|for|of)?\s*(?:rs\.?|inr|₹)?\s*[:.]?\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)',
      caseSensitive: false);
  static final _amountCurrency =
      RegExp(r'(?:rs\.?|inr|₹)\s*[:.]?\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)', caseSensitive: false);
  static final _balanceBefore = RegExp(r'(bal(ance)?|limit|avl|available|outstanding)[^0-9]{0,14}$', caseSensitive: false);

  static final _last4Masked = RegExp(r'(?:[xX*]+|\bNN)\s?([0-9]{3,4})\b');
  // Some apps' SMS show the first digits instead: "A/c 5010XXXXXX".
  static final _first4Masked = RegExp(r'\b([0-9]{4})[xX*]{3,}');
  static final _last4Plain = RegExp(r'(?:card|a/c|acct|account|ac)\s*(?:no\.?|number)?\s*(?:ending\s*(?:with)?\s*)?([0-9]{4})\b',
      caseSensitive: false);

  static final _vpa = RegExp(r'([a-zA-Z0-9][a-zA-Z0-9.\-_]{1,})@([a-zA-Z][a-zA-Z0-9]{1,})(?![a-zA-Z0-9.]*\.[a-z]{2,})');
  static final _upiPath = RegExp(r'UPI/(?:[A-Z0-9]+/)?(\d{6,})/([^\n/]+?)(?=\s+(?:on|ref|avl)\b|[,;\n]|\.\s|\.$|$)', caseSensitive: false);
  static final _ref = RegExp(
      r'(?:ref(?:erence)?\.?\s*(?:no\.?|number|id)?|upi\s*(?:ref\.?)?\s*(?:no\.?)?|rrn|utr|txn\s*(?:id|no\.?))\s*[:.\-]?\s*(\d{6,})',
      caseSensitive: false);

  static final _cpPatterns = <RegExp>[
    RegExp(r';\s*([A-Za-z0-9 .&@_\-]{2,40}?)\s+credited', caseSensitive: false),
    RegExp(r'\b(?:trf to|transfer(?:red)? to|paid to|sent to|to vpa|to)\s+([A-Za-z0-9@._\-& ]{2,40}?)(?=\s+(?:on|ref|refno|upi|avl|via|using|from)\b|[.,;\n(]|$)',
        caseSensitive: false),
    RegExp(r'\b[Aa]t\s+([A-Z][A-Za-z0-9&._\-* ]{2,30}?)(?=\s+(?:on|On|by|via|avl|Avl|ref|txn)\b|[.,;\n]|$)'),
    RegExp(r'\b[Oo]n\s+([A-Z][A-Za-z0-9&._\-* ]{2,30}?)(?=\s+(?:on|On|by|via|avl|Avl|ref|txn)\b|[.,;\n]|$)'),
    RegExp(r'\b(?:from|by)\s+(?:vpa\s+)?([A-Za-z0-9@._\-& ]{2,40}?)(?=\s+(?:on|ref|upi|avl|via|\(upi)\b|[.,;\n(]|$)',
        caseSensitive: false),
  ];

  static final _mandateWord =
      RegExp(r'auto\s?-?pay|mandate|standing instruction|\bsi\b|e-?nach|recurring payment|subscription', caseSensitive: false);
  static final _mandateMerchant = <RegExp>[
    RegExp(r'\btowards\s+([A-Za-z][A-Za-z0-9 .&*_\-]{1,30}?)(?=\s+(?:of|for|on|with|has|is|was|from|via|using|rs\.?|inr|towards|mandate|autopay|upi)\b|[.,;:\n(]|$)',
        caseSensitive: false),
    RegExp(r'\b(?:for|to|with)\s+([A-Z][A-Za-z0-9 .&*_\-]{1,30}?)(?=\s+(?:of|for|on|with|has|is|was|from|via|using|rs\.?|inr|towards|mandate|autopay|upi)\b|[.,;:\n(]|$)'),
  ];
  static final _merchantJunk = RegExp(r'^(your|you|a/c|account|upi|autopay|auto pay|mandate|the|amount|rs|inr|bank|card)$', caseSensitive: false);

  /// Parses AutoPay mandate SMS: set up, cancelled, paused, resumed, or an
  /// upcoming debit notice. Returns null for anything else.
  static ParsedMandate? parseMandate(String sender, String body) {
    if (!isBusinessSender(sender)) return null;
    final text = body.replaceAll('\r', '');
    if (!_mandateWord.hasMatch(text)) return null;
    if (RegExp(r'\b(otp|one[\s-]?time password)\b', caseSensitive: false).hasMatch(text)) return null;
    final l = text.toLowerCase();
    String? action;
    if (RegExp(r'revok|cancel|deactivat|terminat|deleted|removed').hasMatch(l)) {
      action = 'cancelled';
    } else if (RegExp(r'\bpaus').hasMatch(l)) {
      action = 'paused';
    } else if (RegExp(r'resum|unpaus').hasMatch(l)) {
      action = 'resumed';
    } else if (RegExp(r'will be (debited|deducted|charged)|is due|scheduled|upcoming').hasMatch(l)) {
      action = 'upcoming';
    } else if (RegExp(r'creat|set ?up|register|activat|approved|successful').hasMatch(l)) {
      action = 'created';
    }
    if (action == null) return null;
    String? merchant;
    for (final re in _mandateMerchant) {
      for (final m in re.allMatches(text)) {
        final c = _clean(m.group(1));
        if (c != null && !_merchantJunk.hasMatch(c) && !RegExp(r'^\d').hasMatch(c)) {
          merchant = c;
          break;
        }
      }
      if (merchant != null) break;
    }
    if (merchant == null) return null;
    return ParsedMandate(merchant, _amount(text), action);
  }

  static final _minBalFee = RegExp(
      r'non[\s-]*maint|min(imum)?\.?\s*(avg\.?|average|monthly|quarterly)?\s*bal|\bm\.?a\.?b\b|\ba\.?m\.?b\b|\baqb\b|average (monthly|quarterly) balance|insufficient (balance|bal) charge',
      caseSensitive: false);
  static final _otherFee = RegExp(
      r'penal(ty)?|service charge|sms (alert )?charge|annual (maintenance )?fee|\bamc\b|card (annual|issuance|replacement) fee|'
      r'(cheque|chq|ecs|ach|nach|emi|mandate) (return|bounce|dishonou?r)|bounce charge|return charge|gst on|\bchgs?\b|'
      r'charges? (debited|levied|deducted|recovered|applied)|levied|\bfine\b',
      caseSensitive: false);

  /// True for a bank fee or fine (low minimum balance, SMS charges, bounce charges…).
  static bool isBankFee(String body) => _minBalFee.hasMatch(body) || _otherFee.hasMatch(body);

  static String feeLabel(String body) {
    if (_minBalFee.hasMatch(body)) return 'Minimum balance fine';
    final l = body.toLowerCase();
    if (l.contains('sms')) return 'SMS alert charges';
    if (RegExp(r'return|bounce|dishono').hasMatch(l)) return 'Bounce charges';
    if (l.contains('annual') || l.contains('amc')) return 'Annual fee';
    if (l.contains('gst')) return 'GST on bank charges';
    return 'Bank charges';
  }

  // ---------------------------------------------------------------- balances
  static final _availBal = RegExp(
      r'(?:avl\.?|avbl\.?|avail(?:able)?|clr\.?|clear|ledger|a/c|acct)\s*\.?\s*bal(?:ance)?\.?\s*(?:is|:|-|of|as on [0-9a-z/\-: ]{2,20}?)?\s*:?\s*(-)?\s*(?:inr|rs\.?|₹)\s*[:.]?\s*(-)?\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)',
      caseSensitive: false);

  /// The account balance a bank SMS reports ("Avl Bal: INR 10,806.29"), in paise.
  static int? balance(String body) {
    final m = _availBal.firstMatch(body);
    if (m == null) return null;
    final v = _toPaise(m.group(3)!);
    if (v == null) return null;
    return (m.group(1) != null || m.group(2) != null) ? -v : v;
  }

  /// Account digits mentioned in an SMS (last or first four).
  static String? accountDigits(String body) =>
      _last4Masked.firstMatch(body)?.group(1) ?? _first4Masked.firstMatch(body)?.group(1) ?? _last4Plain.firstMatch(body)?.group(1);

  // ---------------------------------------------------------------- reversals, refunds, ATM
  static final _reversal = RegExp(
      r'revers(ed|al)|credited back|refunded back|amount (has been )?refunded|money (has been )?returned|'
      r'(failed|unsuccessful|declined)[^.]{0,80}(credited|refunded|returned)|(credited|refunded|returned)[^.]{0,80}(failed|unsuccessful|declined)',
      caseSensitive: false);
  static final _future = RegExp(r'will be|shall be|within \d+|in \d+ (working )?days|may take', caseSensitive: false);

  /// A credit that undoes an earlier payment (failed UPI, reversed card swipe…).
  /// Returns the credit, or null if the SMS isn't a completed reversal.
  static ParsedSms? parseReversal(String sender, String body) {
    if (!isBusinessSender(sender)) return null;
    final text = body.replaceAll('\r', '');
    if (!_reversal.hasMatch(text) || _future.hasMatch(text)) return null;
    if (RegExp(r'\b(otp|one[\s-]?time password)\b', caseSensitive: false).hasMatch(text)) return null;
    final amount = _amount(text);
    if (amount == null || amount <= 0) return null;
    String? ref = _upiPath.firstMatch(text)?.group(1) ?? _ref.firstMatch(text)?.group(1);
    return ParsedSms(
      amount: amount,
      isDebit: false,
      bank: bankFor(sender, text),
      last4: accountDigits(text),
      ref: ref,
      counterparty: null,
    );
  }

  /// A merchant refund ("Refund of Rs 299 from Amazon credited").
  static bool isRefund(String body) => RegExp(r'\brefund', caseSensitive: false).hasMatch(body);

  /// Cash taken out at an ATM.
  static bool isAtmWithdrawal(String body) => RegExp(
          r'\batm\b|cash withdrawal|cash wdl|\bnwd\b|withdrawn at|atm wdl|cash at',
          caseSensitive: false)
      .hasMatch(body);

  /// Category hint for doctors and pharmacies, from who was paid.
  static String? medicalHint(String? counterparty) {
    final c = (counterparty ?? '').toLowerCase();
    if (c.isEmpty) return null;
    if (RegExp(r'pharm|medplus|netmeds|1mg|chemist|drug|medicos|medicals?\b|apollo ?pharmacy|wellness forever').hasMatch(c)) {
      return 'medicine';
    }
    if (RegExp(r'hospital|clinic|practo|diagnostic|labs?\b|\bdr\.? |doctor|dental|nursing home|healthcare').hasMatch(c)) {
      return 'doctor';
    }
    return null;
  }

  /// Normalised sender header: "VM-HDFCBK-S" -> "HDFCBK".
  static String header(String sender) {
    var s = sender.toUpperCase().trim();
    final parts = s.split('-').where((p) => p.isNotEmpty).toList();
    if (parts.length >= 2 && parts.first.length == 2) parts.removeAt(0);
    if (parts.length >= 2 && parts.last.length == 1) parts.removeLast();
    s = parts.join('-');
    return s;
  }

  /// True when the sender looks like a business header rather than a phone number.
  static bool isBusinessSender(String sender) {
    final h = header(sender);
    if (RegExp(r'^\+?[0-9 ]{7,}$').hasMatch(sender.trim())) return false;
    return RegExp(r'^[A-Z0-9]{4,9}$').hasMatch(h);
  }

  static String? bankFor(String sender, String body) {
    final h = header(sender);
    for (final e in bankSenders.entries) {
      if (h == e.key || h.startsWith(e.key)) return e.value;
    }
    final lb = body.toLowerCase();
    for (final e in _bodyBanks.entries) {
      if (lb.contains(e.key)) return e.value;
    }
    return null;
  }

  /// Parses one SMS. Returns null if it is not a completed money movement.
  static ParsedSms? parse(String sender, String body) {
    if (!isBusinessSender(sender)) return null;
    final text = body.replaceAll('\r', '');
    if (_ignore.hasMatch(text)) return null;

    final debitAt = _debitWords.firstMatch(text)?.start;
    final creditAt = _creditWords.firstMatch(text)?.start;
    if (debitAt == null && creditAt == null) return null;
    final isDebit = creditAt == null || (debitAt != null && debitAt < creditAt);

    final amount = _amount(text);
    if (amount == null || amount <= 0) return null;

    final bank = bankFor(sender, text);
    final isCard = RegExp(r'\bcard\b', caseSensitive: false).hasMatch(text);
    final last4 = _last4Masked.firstMatch(text)?.group(1) ??
        _first4Masked.firstMatch(text)?.group(1) ??
        _last4Plain.firstMatch(text)?.group(1);

    String? ref;
    String? cp;
    final upi = _upiPath.firstMatch(text);
    if (upi != null) {
      ref = upi.group(1);
      cp = upi.group(2);
    }
    ref ??= _ref.firstMatch(text)?.group(1);

    String? vpa;
    for (final m in _vpa.allMatches(text)) {
      final full = m.group(0)!;
      if (full.contains('.') && full.split('@').last.contains('.')) continue; // email
      vpa = full.toLowerCase();
      break;
    }

    cp ??= _counterparty(text, isDebit);
    cp = _clean(cp);
    if (cp != null && vpa == null && cp.contains('@')) vpa = cp.toLowerCase();
    if (vpa != null && (cp == null || vpa.startsWith(cp.toLowerCase()))) cp = vpa;

    final confident = bank != null && (last4 != null || ref != null);
    return ParsedSms(
      amount: amount,
      isDebit: isDebit,
      bank: bank,
      last4: last4,
      counterparty: cp ?? vpa,
      vpa: vpa,
      ref: ref,
      isCard: isCard,
      confident: confident,
    );
  }

  static int? _amount(String text) {
    final a = _amountAnchored.firstMatch(text);
    if (a != null) {
      final v = _toPaise(a.group(1)!);
      if (v != null && v > 0) return v;
    }
    for (final m in _amountCurrency.allMatches(text)) {
      final before = text.substring(m.start < 30 ? 0 : m.start - 30, m.start);
      if (_balanceBefore.hasMatch(before)) continue;
      final v = _toPaise(m.group(1)!);
      if (v != null && v > 0) return v;
    }
    return null;
  }

  static int? _toPaise(String s) {
    final cleaned = s.replaceAll(',', '');
    final trimmed = cleaned.endsWith('.') ? cleaned.substring(0, cleaned.length - 1) : cleaned;
    final v = double.tryParse(trimmed);
    return v == null ? null : (v * 100).round();
  }

  static String? _counterparty(String text, bool isDebit) {
    // Prefer "to …" for debits and "from …" for credits.
    final order = isDebit ? [0, 1, 2, 3, 4] : [4, 0, 1, 2, 3];
    for (final i in order) {
      for (final m in _cpPatterns[i].allMatches(text)) {
        final c = _clean(m.group(1));
        if (c != null) return c;
      }
    }
    return null;
  }

  static final _junk = RegExp(
      r'^(your|you|a/c|ac|acct|account|the|bank|upi|imps|neft|rtgs|mobile|mob bk|date|card|ur|u|xx+\d*|\d+|dear.*|on|by|via)$',
      caseSensitive: false);

  static String? _clean(String? raw) {
    if (raw == null) return null;
    var s = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    s = s.replaceAll(RegExp(r'^(vpa|upi)\s+', caseSensitive: false), '');
    s = s.replaceAll(RegExp(r'^(?:deposit\s+)?(?:by\s+)?(?:transfer|trf)\s+(?:from|to)\s+', caseSensitive: false), '');
    s = s.replaceAll(RegExp(r'[\s.\-:]+$'), '');
    if (s.length < 2 || _junk.hasMatch(s)) return null;
    if (RegExp(r'^[0-9/\-:. ]+$').hasMatch(s)) return null; // a date or number
    if (RegExp(r'(a/c|\bacct\b|\baccount\b|\bbank\b|\bcard\b)', caseSensitive: false).hasMatch(s)) return null;
    return s.length > 40 ? s.substring(0, 40) : s;
  }
}
