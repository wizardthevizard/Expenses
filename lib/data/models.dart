/// Plain data classes mapped to SQLite rows. Amounts are paise.
library;

class TxnKind {
  static const expense = 'expense';
  static const income = 'income';
  static const lend = 'lend'; // I gave money to someone -> they owe me
  static const borrow = 'borrow'; // someone gave me money -> I owe them
  static const repayIn = 'repay_in'; // someone paid me back
  static const repayOut = 'repay_out'; // I paid someone back
  static const emi = 'emi'; // loan instalment paid (or received for given loans)
  static const withdraw = 'withdraw'; // bank -> cash in hand (ATM); not spending

  static const all = [expense, income, lend, borrow, repayIn, repayOut, emi, withdraw];

  static String label(String k) => switch (k) {
        expense => 'Expense',
        income => 'Income',
        lend => 'Lent',
        borrow => 'Borrowed',
        repayIn => 'Got back',
        repayOut => 'Paid back',
        emi => 'Loan EMI',
        withdraw => 'Cash withdrawal',
        _ => k,
      };

  /// Money leaving my pocket.
  static bool isOut(String k) => k == expense || k == lend || k == repayOut || k == emi || k == withdraw;
  static bool needsPerson(String k) => k == lend || k == borrow || k == repayIn || k == repayOut;
}

class Person {
  final int? id;
  final String name;
  final String? photoPath;
  final String? relation;
  final String? phone; // comma-separated when several
  final List<String> upiIds;
  final List<String> aliases; // other names seen in bank SMS, lower-case
  final bool isMe;
  final bool isHousehold;

  /// When something is bought *for* this person, recover it from [recoverFromId].
  final int? recoverFromId;

  const Person({
    this.id,
    required this.name,
    this.photoPath,
    this.relation,
    this.phone,
    this.upiIds = const [],
    this.aliases = const [],
    this.isMe = false,
    this.isHousehold = false,
    this.recoverFromId,
  });

  /// All phone numbers, digits only.
  List<String> get phones => (phone ?? '')
      .split(',')
      .map((x) => x.replaceAll(RegExp(r'[^0-9+]'), ''))
      .where((x) => x.replaceAll('+', '').length >= 7)
      .toList();

  /// True if [counterparty] (a name or UPI ID from an SMS) belongs to this person.
  bool matches(String? counterparty, String? vpa) {
    final v = vpa?.toLowerCase();
    if (v != null && upiIds.contains(v)) return true;
    if (v != null) {
      final local = v.split('@').first.replaceAll(RegExp(r'[^0-9]'), '');
      if (local.length >= 10) {
        for (final ph in phones) {
          final d = ph.replaceAll(RegExp(r'[^0-9]'), '');
          if (d.length >= 10 && local.endsWith(d.substring(d.length - 10))) return true;
        }
      }
    }
    final c = counterparty?.toLowerCase().trim();
    if (c == null || c.isEmpty) return false;
    if (c == name.toLowerCase()) return true;
    for (final a in aliases) {
      if (a.isNotEmpty && (c == a || c.startsWith('$a ') || c.contains(a))) return true;
    }
    return false;
  }

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1)).toUpperCase();
  }

  factory Person.fromMap(Map<String, Object?> m) => Person(
        id: m['id'] as int?,
        name: m['name'] as String,
        photoPath: m['photo_path'] as String?,
        relation: m['relation'] as String?,
        phone: m['phone'] as String?,
        upiIds: ((m['upi_ids'] as String?) ?? '')
            .split(',')
            .map((s) => s.trim().toLowerCase())
            .where((s) => s.isNotEmpty)
            .toList(),
        aliases: ((m['aliases'] as String?) ?? '')
            .split(',')
            .map((s) => s.trim().toLowerCase())
            .where((s) => s.isNotEmpty)
            .toList(),
        isMe: (m['is_me'] as int? ?? 0) == 1,
        isHousehold: (m['is_household'] as int? ?? 0) == 1,
        recoverFromId: m['recover_from_id'] as int?,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'photo_path': photoPath,
        'relation': relation,
        'phone': phone,
        'upi_ids': upiIds.join(','),
        'aliases': aliases.join(','),
        'is_me': isMe ? 1 : 0,
        'is_household': isHousehold ? 1 : 0,
        'recover_from_id': recoverFromId,
      };

  Person copyWith({
    String? name,
    String? photoPath,
    String? relation,
    String? phone,
    List<String>? upiIds,
    List<String>? aliases,
    int? recoverFromId,
    bool clearRecoverFrom = false,
    bool clearPhoto = false,
  }) =>
      Person(
        id: id,
        name: name ?? this.name,
        photoPath: clearPhoto ? null : (photoPath ?? this.photoPath),
        relation: relation ?? this.relation,
        phone: phone ?? this.phone,
        upiIds: upiIds ?? this.upiIds,
        aliases: aliases ?? this.aliases,
        isMe: isMe,
        isHousehold: isHousehold,
        recoverFromId: clearRecoverFrom ? null : (recoverFromId ?? this.recoverFromId),
      );
}

class Account {
  final int? id;
  final String name;
  final String type; // bank, cash, card, wallet
  final String? last4;
  final int openingBalance;

  const Account({this.id, required this.name, this.type = 'bank', this.last4, this.openingBalance = 0});

  factory Account.fromMap(Map<String, Object?> m) => Account(
        id: m['id'] as int?,
        name: m['name'] as String,
        type: m['type'] as String? ?? 'bank',
        last4: m['last4'] as String?,
        openingBalance: m['opening_balance'] as int? ?? 0,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'type': type,
        'last4': last4,
        'opening_balance': openingBalance,
      };
}

class Category {
  final int? id;
  final String name;
  final String kind; // expense | income
  final String icon; // key into ui/icons.dart

  const Category({this.id, required this.name, this.kind = 'expense', this.icon = 'other'});

  factory Category.fromMap(Map<String, Object?> m) => Category(
        id: m['id'] as int?,
        name: m['name'] as String,
        kind: m['kind'] as String? ?? 'expense',
        icon: m['icon'] as String? ?? 'other',
      );

  Map<String, Object?> toMap() => {if (id != null) 'id': id, 'name': name, 'kind': kind, 'icon': icon};
}

class Txn {
  final int? id;
  final String kind;
  final int amount;
  final DateTime at;
  final int? accountId;
  final int? categoryId;
  final String? counterparty; // merchant / VPA / name as seen in SMS
  final int? personId; // who I paid / got money from (lend, borrow, repay)
  final int? forPersonId; // whom an expense was for (null = me)
  final int? recoverFromId; // who owes this back
  final String? note;
  final String status; // draft | confirmed
  final String source; // manual | sms
  final int? smsId;
  final int? loanId;
  final String? ref;
  final DateTime? dueDate; // for lend / borrow
  final String? receiptPath;
  final List<String> tags;
  final int? splitOf; // parent entry when this is one part of a split payment

  const Txn({
    this.id,
    required this.kind,
    required this.amount,
    required this.at,
    this.accountId,
    this.categoryId,
    this.counterparty,
    this.personId,
    this.forPersonId,
    this.recoverFromId,
    this.note,
    this.status = 'confirmed',
    this.source = 'manual',
    this.smsId,
    this.loanId,
    this.ref,
    this.dueDate,
    this.receiptPath,
    this.tags = const [],
    this.splitOf,
  });

  bool get isDraft => status == 'draft';

  static List<String> parseTags(String? raw) =>
      (raw ?? '').split(',').map((t) => t.trim().toLowerCase()).where((t) => t.isNotEmpty).toList();

  factory Txn.fromMap(Map<String, Object?> m) => Txn(
        id: m['id'] as int?,
        kind: m['kind'] as String,
        amount: m['amount'] as int,
        at: DateTime.fromMillisecondsSinceEpoch(m['at'] as int),
        accountId: m['account_id'] as int?,
        categoryId: m['category_id'] as int?,
        counterparty: m['counterparty'] as String?,
        personId: m['person_id'] as int?,
        forPersonId: m['for_person_id'] as int?,
        recoverFromId: m['recover_from_id'] as int?,
        note: m['note'] as String?,
        status: m['status'] as String? ?? 'confirmed',
        source: m['source'] as String? ?? 'manual',
        smsId: m['sms_id'] as int?,
        loanId: m['loan_id'] as int?,
        ref: m['ref'] as String?,
        dueDate: m['due_date'] == null ? null : DateTime.fromMillisecondsSinceEpoch(m['due_date'] as int),
        receiptPath: m['receipt_path'] as String?,
        tags: parseTags(m['tags'] as String?),
        splitOf: m['split_of'] as int?,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'kind': kind,
        'amount': amount,
        'at': at.millisecondsSinceEpoch,
        'account_id': accountId,
        'category_id': categoryId,
        'counterparty': counterparty,
        'person_id': personId,
        'for_person_id': forPersonId,
        'recover_from_id': recoverFromId,
        'note': note,
        'status': status,
        'source': source,
        'sms_id': smsId,
        'loan_id': loanId,
        'ref': ref,
        'due_date': dueDate?.millisecondsSinceEpoch,
        'receipt_path': receiptPath,
        // Stored as ",a,b," so LIKE '%,a,%' finds a tag exactly.
        'tags': tags.isEmpty ? null : ',${tags.join(',')},',
        'split_of': splitOf,
      };

  Txn copyWith({
    int? id,
    String? kind,
    int? amount,
    DateTime? at,
    int? accountId,
    int? categoryId,
    String? counterparty,
    int? personId,
    int? forPersonId,
    int? recoverFromId,
    String? note,
    String? status,
    int? loanId,
    DateTime? dueDate,
    bool clearPerson = false,
    bool clearFor = false,
    bool clearRecover = false,
    bool clearCategory = false,
    bool clearLoan = false,
    bool clearDue = false,
  }) =>
      Txn(
        id: id ?? this.id,
        kind: kind ?? this.kind,
        amount: amount ?? this.amount,
        at: at ?? this.at,
        accountId: accountId ?? this.accountId,
        categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
        counterparty: counterparty ?? this.counterparty,
        personId: clearPerson ? null : (personId ?? this.personId),
        forPersonId: clearFor ? null : (forPersonId ?? this.forPersonId),
        recoverFromId: clearRecover ? null : (recoverFromId ?? this.recoverFromId),
        note: note ?? this.note,
        status: status ?? this.status,
        source: source,
        smsId: smsId,
        loanId: clearLoan ? null : (loanId ?? this.loanId),
        ref: ref,
        dueDate: clearDue ? null : (dueDate ?? this.dueDate),
        receiptPath: receiptPath,
        tags: tags,
        splitOf: splitOf,
      );
}

/// One receivable / payable item.
class Due {
  final int id;
  final int personId;
  final String direction; // they_owe_me | i_owe_them
  final int amount;
  final int settled;
  final int txnId;
  final String reason; // lent | borrowed | on_behalf
  final DateTime createdAt;
  final DateTime? dueDate;
  // Joined from the source transaction for display:
  final String? title;
  final int? forPersonId;

  const Due({
    required this.id,
    required this.personId,
    required this.direction,
    required this.amount,
    required this.settled,
    required this.txnId,
    required this.reason,
    required this.createdAt,
    this.dueDate,
    this.title,
    this.forPersonId,
  });

  int get outstanding => amount - settled;
  bool get theyOweMe => direction == 'they_owe_me';

  factory Due.fromMap(Map<String, Object?> m) => Due(
        id: m['id'] as int,
        personId: m['person_id'] as int,
        direction: m['direction'] as String,
        amount: m['amount'] as int,
        settled: (m['settled'] as int?) ?? 0,
        txnId: m['txn_id'] as int,
        reason: m['reason'] as String,
        createdAt: DateTime.fromMillisecondsSinceEpoch(m['created_at'] as int),
        dueDate: m['due_date'] == null ? null : DateTime.fromMillisecondsSinceEpoch(m['due_date'] as int),
        title: m['title'] as String?,
        forPersonId: m['for_person_id'] as int?,
      );
}

class Loan {
  final int? id;
  final String direction; // taken | given
  final String name; // e.g. "Bike loan"
  final String? lender; // institution or person name
  final int? personId;
  final int principal;
  final int rateBp; // annual rate in basis points, 1050 = 10.5%
  final String interestType; // none | simple | reducing
  final DateTime start;
  final int tenureMonths;
  final int emi; // computed or entered
  final String? smsHint; // text that identifies its EMI SMS, e.g. loan a/c last 4
  final bool closed;

  const Loan({
    this.id,
    required this.direction,
    required this.name,
    this.lender,
    this.personId,
    required this.principal,
    this.rateBp = 0,
    this.interestType = 'reducing',
    required this.start,
    this.tenureMonths = 12,
    this.emi = 0,
    this.smsHint,
    this.closed = false,
  });

  factory Loan.fromMap(Map<String, Object?> m) => Loan(
        id: m['id'] as int?,
        direction: m['direction'] as String,
        name: m['name'] as String,
        lender: m['lender'] as String?,
        personId: m['person_id'] as int?,
        principal: m['principal'] as int,
        rateBp: m['rate_bp'] as int? ?? 0,
        interestType: m['interest_type'] as String? ?? 'reducing',
        start: DateTime.fromMillisecondsSinceEpoch(m['start'] as int),
        tenureMonths: m['tenure_months'] as int? ?? 12,
        emi: m['emi'] as int? ?? 0,
        smsHint: m['sms_hint'] as String?,
        closed: (m['closed'] as int? ?? 0) == 1,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'direction': direction,
        'name': name,
        'lender': lender,
        'person_id': personId,
        'principal': principal,
        'rate_bp': rateBp,
        'interest_type': interestType,
        'start': start.millisecondsSinceEpoch,
        'tenure_months': tenureMonths,
        'emi': emi,
        'sms_hint': smsHint,
        'closed': closed ? 1 : 0,
      };
}

class Rule {
  final int? id;
  final String matchField; // vpa | counterparty
  final String matchValue; // lower-case
  final int? categoryId;
  final int? personId;
  final int? forPersonId;
  final String? kind;
  final bool autoConfirm;
  final int hits;

  const Rule({
    this.id,
    required this.matchField,
    required this.matchValue,
    this.categoryId,
    this.personId,
    this.forPersonId,
    this.kind,
    this.autoConfirm = false,
    this.hits = 0,
  });

  factory Rule.fromMap(Map<String, Object?> m) => Rule(
        id: m['id'] as int?,
        matchField: m['match_field'] as String,
        matchValue: m['match_value'] as String,
        categoryId: m['category_id'] as int?,
        personId: m['person_id'] as int?,
        forPersonId: m['for_person_id'] as int?,
        kind: m['kind'] as String?,
        autoConfirm: (m['auto_confirm'] as int? ?? 0) == 1,
        hits: m['hits'] as int? ?? 0,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'match_field': matchField,
        'match_value': matchValue,
        'category_id': categoryId,
        'person_id': personId,
        'for_person_id': forPersonId,
        'kind': kind,
        'auto_confirm': autoConfirm ? 1 : 0,
        'hits': hits,
      };
}

class SmsRecord {
  final int? id;
  final int androidId;
  final String sender;
  final String body;
  final DateTime receivedAt;
  final String status; // parsed | ignored

  const SmsRecord({
    this.id,
    required this.androidId,
    required this.sender,
    required this.body,
    required this.receivedAt,
    this.status = 'parsed',
  });

  factory SmsRecord.fromMap(Map<String, Object?> m) => SmsRecord(
        id: m['id'] as int?,
        androidId: m['android_id'] as int,
        sender: m['sender'] as String,
        body: m['body'] as String,
        receivedAt: DateTime.fromMillisecondsSinceEpoch(m['received_at'] as int),
        status: m['status'] as String? ?? 'parsed',
      );
}

class Recurring {
  final int? id;
  final String name;
  final String kind; // expense | income
  final int amount;
  final int? categoryId;
  final int? accountId;
  final int? forPersonId;
  final int? recoverFromId;
  final String every; // weekly | monthly | yearly
  final DateTime nextAt;
  final bool autoAdd; // true: saved directly; false: lands in Review
  final bool active;
  final bool trackOnly; // AutoPay mandate seen in SMS: its debits arrive by SMS, never auto-create entries
  final String? statusNote;

  const Recurring({
    this.id,
    required this.name,
    this.kind = 'expense',
    required this.amount,
    this.categoryId,
    this.accountId,
    this.forPersonId,
    this.recoverFromId,
    this.every = 'monthly',
    required this.nextAt,
    this.autoAdd = false,
    this.active = true,
    this.trackOnly = false,
    this.statusNote,
  });

  factory Recurring.fromMap(Map<String, Object?> m) => Recurring(
        id: m['id'] as int?,
        name: m['name'] as String,
        kind: m['kind'] as String? ?? 'expense',
        amount: m['amount'] as int,
        categoryId: m['category_id'] as int?,
        accountId: m['account_id'] as int?,
        forPersonId: m['for_person_id'] as int?,
        recoverFromId: m['recover_from_id'] as int?,
        every: m['every'] as String? ?? 'monthly',
        nextAt: DateTime.fromMillisecondsSinceEpoch(m['next_at'] as int),
        autoAdd: (m['auto_add'] as int? ?? 0) == 1,
        active: (m['active'] as int? ?? 1) == 1,
        trackOnly: (m['track_only'] as int? ?? 0) == 1,
        statusNote: m['status_note'] as String?,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'kind': kind,
        'amount': amount,
        'category_id': categoryId,
        'account_id': accountId,
        'for_person_id': forPersonId,
        'recover_from_id': recoverFromId,
        'every': every,
        'next_at': nextAt.millisecondsSinceEpoch,
        'auto_add': autoAdd ? 1 : 0,
        'active': active ? 1 : 0,
        'track_only': trackOnly ? 1 : 0,
        'status_note': statusNote,
      };

  static String everyLabel(String e) => switch (e) { 'weekly' => 'Every week', 'yearly' => 'Every year', _ => 'Every month' };
}

/// A balance the bank reported in an SMS (or that the user typed in).
class BankReading {
  final int accountId;
  final int amount;
  final DateTime at;
  final String source; // sms | manual
  const BankReading(this.accountId, this.amount, this.at, this.source);
  factory BankReading.fromMap(Map<String, Object?> m) => BankReading(m['account_id'] as int, m['amount'] as int,
      DateTime.fromMillisecondsSinceEpoch(m['at'] as int), m['source'] as String? ?? 'sms');
}

/// One account's balance: the bank's last figure plus what moved since.
class AccountBalance {
  final Account account;
  final BankReading? reading;
  final int? estimate;
  const AccountBalance(this.account, this.reading, this.estimate);
}

/// A one-off correction so Tabs' balance matches the bank.
class Adjustment {
  final int? id;
  final int amount; // signed paise
  final DateTime at;
  final String? note;
  const Adjustment({this.id, required this.amount, required this.at, this.note});
  factory Adjustment.fromMap(Map<String, Object?> m) => Adjustment(
      id: m['id'] as int?,
      amount: m['amount'] as int,
      at: DateTime.fromMillisecondsSinceEpoch(m['at'] as int),
      note: m['note'] as String?);
}

/// Result of comparing Tabs' balance with what the bank last said.
class BalanceCheck {
  final int tabs;
  final int bank;
  final DateTime bankAt;
  final List<Account> missing; // accounts with entries but no bank figure yet
  final int draftCount;
  final int draftNetOut; // money out minus money in, still waiting in Review
  const BalanceCheck(this.tabs, this.bank, this.bankAt, this.missing, this.draftCount, this.draftNetOut);
  int get diff => tabs - bank;
  bool get matches => diff.abs() < 100;
  bool get reviewExplains => draftCount > 0 && (diff - draftNetOut).abs() < 100;
}

class Goal {
  final int? id;
  final String name;
  final int target;
  final DateTime? deadline;
  final DateTime createdAt;
  final bool done;
  final int saved;
  const Goal({this.id, required this.name, required this.target, this.deadline, required this.createdAt, this.done = false, this.saved = 0});

  factory Goal.fromMap(Map<String, Object?> m) => Goal(
        id: m['id'] as int?,
        name: m['name'] as String,
        target: m['target'] as int,
        deadline: m['deadline'] == null ? null : DateTime.fromMillisecondsSinceEpoch(m['deadline'] as int),
        createdAt: DateTime.fromMillisecondsSinceEpoch(m['created_at'] as int),
        done: (m['done'] as int? ?? 0) == 1,
        saved: (m['saved'] as int?) ?? 0,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'target': target,
        'deadline': deadline?.millisecondsSinceEpoch,
        'created_at': createdAt.millisecondsSinceEpoch,
        'done': done ? 1 : 0,
      };

  int get left => target - saved < 0 ? 0 : target - saved;
  double get progress => target <= 0 ? 0 : (saved / target).clamp(0, 1).toDouble();

  /// How much to put away each month to reach the target by the deadline.
  int? perMonth(DateTime now) {
    final d = deadline;
    if (d == null || left == 0) return null;
    final months = (d.year - now.year) * 12 + d.month - now.month + (d.day >= now.day ? 1 : 0);
    return months <= 0 ? left : (left / months).ceil();
  }
}

class GoalMove {
  final int? id;
  final int goalId;
  final int amount; // + added, - taken out
  final DateTime at;
  final String? note;
  const GoalMove({this.id, required this.goalId, required this.amount, required this.at, this.note});
  factory GoalMove.fromMap(Map<String, Object?> m) => GoalMove(
      id: m['id'] as int?,
      goalId: m['goal_id'] as int,
      amount: m['amount'] as int,
      at: DateTime.fromMillisecondsSinceEpoch(m['at'] as int),
      note: m['note'] as String?);
}
