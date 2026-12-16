import '../core/dates.dart';
import '../core/money.dart';
import '../data/models.dart';
import '../data/native.dart';
import '../data/repo.dart';
import 'sms_parser.dart';
import 'subscriptions.dart';

/// Reads new SMS from the inbox and turns money SMS into draft transactions.
class SmsIngest {
  SmsIngest._();
  static bool _running = false;

  static const lastScanKey = 'sms_last_scan';
  static const enabledKey = 'sms_enabled';

  /// Scans SMS received since the last scan (or [since]). Returns the number of
  /// new drafts/entries created.
  static Future<int> scan({DateTime? since}) async {
    if (_running) return 0;
    _running = true;
    try {
      final repo = Repo.i;
      if (!await repo.getBool(enabledKey)) return 0;
      if (!await Native.hasSmsPermission()) return 0;
      final last = await repo.getInt(lastScanKey);
      final from = since ??
          (last != null
              ? DateTime.fromMillisecondsSinceEpoch(last).subtract(const Duration(hours: 2))
              : DateTime.now().subtract(const Duration(days: 30)));
      final started = DateTime.now();
      final inbox = await Native.readInbox(from);
      var created = 0;
      for (final m in inbox) {
        if (await repo.smsSeen(m.id)) continue;
        if (await ingestOne(m)) created++;
      }
      await repo.setSetting(lastScanKey, started.millisecondsSinceEpoch.toString());
      if (created > 0) repo.notifyChanged();
      return created;
    } finally {
      _running = false;
    }
  }

  /// Parses and stores one SMS. Returns true if a transaction was created.
  static Future<bool> ingestOne(RawSms m) async {
    final created = await _ingest(m);
    await _recordReading(m.sender, m.body, m.at, await Repo.i.smsRowId(m.id));
    return created;
  }

  /// Saves the "Avl Bal" figure a bank SMS carries, for the balance check.
  static Future<void> _recordReading(String sender, String body, DateTime at, int? smsId) async {
    if (smsId == null || !SmsParser.isBusinessSender(sender)) return;
    final bank = SmsParser.bankFor(sender, body);
    if (bank == null) return;
    final bal = SmsParser.balance(body);
    final digits = SmsParser.accountDigits(body);
    if (bal == null || digits == null) return;
    if (RegExp(r'credit card|\bcard\b.*\blimit\b', caseSensitive: false).hasMatch(body)) return;
    final account = await Repo.i.accountForSms(bank, digits);
    if (account == null) return;
    await Repo.i.addReading(account, bal, at, smsId: smsId);
  }

  /// One-time pass that pulls bank balances out of SMS already stored.
  static Future<void> backfillReadings() async {
    const key = 'readings_v6_done';
    if (await Repo.i.getBool(key)) return;
    for (final sms in await Repo.i.storedSms()) {
      if (sms.body.isEmpty) continue;
      await _recordReading(sms.sender, sms.body, sms.receivedAt, sms.id);
    }
    await Repo.i.setBool(key, true);
  }

  static Future<bool> _ingest(RawSms m) async {
    final repo = Repo.i;

    // A failed or reversed payment coming back: undo the original instead of
    // counting the money as income.
    final rev = SmsParser.parseReversal(m.sender, m.body);
    if (rev != null) {
      final orig = await repo.findReversible(ref: rev.ref, amount: rev.amount, before: m.at);
      if (orig != null) {
        await repo.insertSms(m.id, m.sender, m.body, m.at, 'reversal');
        if (orig.status == 'draft') {
          await repo.deleteTxn(orig.id!);
        } else {
          await repo.markReversed(orig.id!);
        }
        await Native.notify(
          8000 + (orig.id! % 1000),
          '${inr(orig.amount)} came back',
          'The bank reversed your payment${orig.counterparty == null ? '' : ' to ${orig.counterparty}'}. '
              "Tabs took it out of your spending, so your balance stays right.",
        );
        repo.notifyChanged();
        return false;
      }
      // No matching payment: keep it as a refund.
      final smsId = await repo.insertSms(m.id, m.sender, m.body, m.at, 'parsed');
      if (smsId == null) return false;
      final draft = await suggest(rev, m.at, smsId);
      await repo.addTxn(draft.txn.copyWith(
          kind: TxnKind.income, status: 'confirmed', categoryId: await repo.categoryIdByIcon('refund'), note: 'Reversed / refunded'));
      return true;
    }

    final parsed = SmsParser.parse(m.sender, m.body);
    if (parsed == null) {
      final mandate = SmsParser.parseMandate(m.sender, m.body);
      if (mandate != null) {
        await repo.insertSms(m.id, m.sender, m.body, m.at, 'mandate');
        await _applyMandate(mandate, m.at);
        return false;
      }
      // Remember only bank-looking messages so we don't keep re-parsing them.
      if (SmsParser.isBusinessSender(m.sender) && SmsParser.bankFor(m.sender, m.body) != null) {
        await repo.insertSms(m.id, m.sender, m.body, m.at, 'ignored');
      }
      return false;
    }
    if (await repo.isDuplicate(ref: parsed.ref, amount: parsed.amount, out: parsed.isDebit, at: m.at)) {
      await repo.insertSms(m.id, m.sender, m.body, m.at, 'ignored');
      return false;
    }
    final smsId = await repo.insertSms(m.id, m.sender, m.body, m.at, 'parsed');
    if (smsId == null) return false;

    var draft = await suggest(parsed, m.at, smsId);
    final cashSeparate = await repo.cashSeparate();
    // Bank fees and fines (e.g. low minimum balance): logged straight away, no review.
    if (parsed.isDebit && SmsParser.isBankFee(m.body)) {
      draft = (
        txn: draft.txn.copyWith(
          kind: TxnKind.expense,
          status: 'confirmed',
          categoryId: await repo.categoryIdByIcon('fees'),
          note: SmsParser.feeLabel(m.body),
        ),
        ruleId: null,
      );
    } else if (parsed.isDebit && cashSeparate && SmsParser.isAtmWithdrawal(m.body)) {
      // ATM: money moves from the bank to cash in hand; it isn't spending.
      draft = (
        txn: draft.txn.copyWith(
            kind: TxnKind.withdraw, status: 'confirmed', note: 'ATM withdrawal',
            clearCategory: true, clearPerson: true, clearFor: true, clearRecover: true, clearLoan: true),
        ruleId: null,
      );
    } else if (!parsed.isDebit && SmsParser.isRefund(m.body) && draft.ruleId == null) {
      draft = (
        txn: draft.txn.copyWith(kind: TxnKind.income, status: 'confirmed', categoryId: await repo.categoryIdByIcon('refund'), note: 'Refund'),
        ruleId: null,
      );
    } else
    // Subscription / AutoPay charges: logged straight away and listed under AutoPay.
    if (draft.ruleId == null && parsed.isDebit && draft.txn.kind == TxnKind.expense &&
        Subs.isSubscription(parsed.counterparty, m.body, knownKeys: await repo.mandateKeys())) {
      draft = (txn: draft.txn.copyWith(status: 'confirmed', categoryId: await repo.subscriptionsCategoryId()), ruleId: null);
      await trackAutoPay(parsed.counterparty ?? 'Subscription', parsed.amount, m.at);
    }
    // A category picked from the notification's buttons while the app was closed.
    if (draft.txn.status == 'draft' && (draft.txn.kind == TxnKind.expense || draft.txn.kind == TxnKind.income)) {
      final pick = await Native.takePick(javaHash(m.body));
      if (pick != null && (await repo.categoriesById()).containsKey(pick)) {
        draft = (txn: draft.txn.copyWith(categoryId: pick, status: 'confirmed'), ruleId: draft.ruleId);
      }
    }
    await repo.addTxn(draft.txn);
    if (draft.ruleId != null) await repo.bumpRule(draft.ruleId!);
    return true;
  }

  static Future<void> _applyMandate(ParsedMandate mandate, DateTime at) async {
    final when = '${at.day}/${at.month}/${at.year % 100}';
    await Repo.i.upsertMandate(
      merchant: mandate.merchant,
      amount: mandate.amount,
      active: mandate.action != 'cancelled' && mandate.action != 'paused',
      note: switch (mandate.action) {
        'cancelled' => 'AutoPay cancelled on $when',
        'paused' => 'AutoPay paused on $when',
        'upcoming' => 'AutoPay · debit notice on $when',
        'resumed' => 'AutoPay resumed on $when',
        _ => 'AutoPay set up on $when',
      },
      next: mandate.action == 'upcoming' ? at.add(const Duration(days: 1)) : null,
    );
  }

  /// Adds or refreshes the AutoPay entry for a subscription charge.
  static Future<void> trackAutoPay(String merchant, int amount, DateTime paidAt, {String how = 'paid'}) async {
    await Repo.i.upsertMandate(
      merchant: merchant,
      amount: amount,
      active: true,
      note: 'AutoPay · $how ${inr(amount)} on ${paidAt.day}/${paidAt.month}/${paidAt.year % 100}',
      next: addMonths(paidAt, 1),
    );
  }

  /// Moves subscription charges still waiting in Review into AutoPay.
  static Future<int> linkPendingSubscriptions() async {
    final repo = Repo.i;
    var n = 0;
    final keys = await repo.mandateKeys();
    final cat = await repo.subscriptionsCategoryId();
    final fees = await repo.categoryIdByIcon('fees');
    for (final t in await repo.drafts()) {
      if (t.kind != TxnKind.expense || t.smsId == null) continue;
      final sms = await repo.sms(t.smsId);
      if (sms != null && SmsParser.isBankFee(sms.body)) {
        await repo.updateTxn(t.copyWith(status: 'confirmed', categoryId: fees, note: SmsParser.feeLabel(sms.body)));
        n++;
        continue;
      }
      if (sms == null || !Subs.isSubscription(t.counterparty, sms.body, knownKeys: keys)) continue;
      await repo.updateTxn(t.copyWith(status: 'confirmed', categoryId: t.categoryId ?? cat));
      await trackAutoPay(t.counterparty ?? 'Subscription', t.amount, t.at);
      n++;
    }
    return n;
  }

  /// One-time pass over SMS stored before AutoPay support existed.
  static Future<void> reparseStoredMandates() async {
    const key = 'mandates_v3_done';
    if (await Repo.i.getBool(key)) return;
    for (final sms in await Repo.i.storedSms(status: 'ignored')) {
      final m = SmsParser.parseMandate(sms.sender, sms.body);
      if (m == null) continue;
      await Repo.i.setSmsStatus(sms.id!, 'mandate');
      await _applyMandate(m, sms.receivedAt);
    }
    await Repo.i.setBool(key, true);
  }

  /// Builds a draft transaction, filling in what rules, loans and saved UPI
  /// IDs tell us.
  static Future<({Txn txn, int? ruleId})> suggest(ParsedSms p, DateTime at, int smsId) async {
    final repo = Repo.i;
    final accountId = await repo.accountForSms(p.bank, p.last4);
    var kind = p.isDebit ? TxnKind.expense : TxnKind.income;
    int? personId;
    int? categoryId;
    int? forPersonId;
    int? recoverFromId;
    int? loanId;
    var status = 'draft';
    int? ruleId;

    final rule = await repo.ruleFor(vpa: p.vpa, counterparty: p.counterparty);
    if (rule != null) {
      ruleId = rule.id;
      categoryId = rule.categoryId;
      personId = rule.personId;
      forPersonId = rule.forPersonId;
      if (rule.kind != null && TxnKind.isOut(rule.kind!) == p.isDebit) kind = rule.kind!;
      if (rule.autoConfirm) status = 'confirmed';
    }

    // A known person (UPI ID, phone-number UPI ID or a name they go by):
    // money in from them is probably a repayment.
    if (personId == null) {
      final person = await repo.personMatching(p.counterparty, p.vpa);
      if (person != null) {
        personId = person.id;
        final bal = (await repo.balances())[person.id];
        if (!p.isDebit && bal != null && bal.theyOweMe > 0) kind = TxnKind.repayIn;
        if (p.isDebit && bal != null && bal.iOweThem > 0) kind = TxnKind.repayOut;
      }
    }

    // Loan EMI hint.
    if (p.isDebit) {
      for (final l in await repo.loans()) {
        final hint = l.smsHint?.trim();
        if (l.closed || hint == null || hint.isEmpty) continue;
        final cp = (p.counterparty ?? '').toLowerCase();
        if (cp.contains(hint.toLowerCase()) || (p.ref ?? '').contains(hint)) {
          loanId = l.id;
          kind = TxnKind.emi;
          break;
        }
      }
    }

    // Doctors and pharmacies.
    if (categoryId == null && kind == TxnKind.expense) {
      final hint = SmsParser.medicalHint('${p.counterparty ?? ''} ${p.vpa ?? ''}'.trim());
      if (hint != null) categoryId = await repo.categoryIdByIcon(hint);
    }

    // "Bought for X -> recover from Y" rule lives on the person.
    if (forPersonId != null) {
      final fp = await repo.person(forPersonId);
      recoverFromId = fp?.recoverFromId;
    }
    if (!TxnKind.needsPerson(kind)) {
      // Keep personId only for kinds that use it.
      if (kind != TxnKind.expense && kind != TxnKind.income) personId = null;
    }

    final txn = Txn(
      kind: kind,
      amount: p.amount,
      at: at,
      accountId: accountId,
      categoryId: categoryId,
      counterparty: p.counterparty,
      personId: personId,
      forPersonId: forPersonId,
      recoverFromId: recoverFromId,
      status: status,
      source: 'sms',
      smsId: smsId,
      loanId: loanId,
      ref: p.ref,
    );
    return (txn: txn, ruleId: ruleId);
  }

  /// Brings back an SMS that was ignored in Review as a fresh draft.
  static Future<bool> restoreIgnored(SmsRecord sms) async {
    final p = SmsParser.parse(sms.sender, sms.body);
    if (p == null || sms.id == null) return false;
    await Repo.i.setSmsStatus(sms.id!, 'parsed');
    final draft = await suggest(p, sms.receivedAt, sms.id!);
    await Repo.i.addTxn(draft.txn.copyWith(status: 'draft'));
    return true;
  }

  /// Undo for "Ignore" in Review: puts the same draft back.
  static Future<void> undoIgnore(Txn t) async {
    await Repo.i.addTxn(Txn.fromMap(t.toMap()..remove('id')));
    if (t.smsId != null) await Repo.i.setSmsStatus(t.smsId!, 'parsed');
  }

  /// Ignored SMS that look like real payments (newest first), for restoring.
  static Future<List<({SmsRecord sms, ParsedSms parsed})>> ignoredPayments() async {
    final out = <({SmsRecord sms, ParsedSms parsed})>[];
    for (final s in (await Repo.i.storedSms(status: 'ignored')).reversed) {
      final p = SmsParser.parse(s.sender, s.body);
      if (p != null) out.add((sms: s, parsed: p));
      if (out.length >= 200) break;
    }
    return out;
  }

  /// Saves what the user chose for a draft as a rule for next time.
  static Future<void> remember(Txn t, {bool autoConfirm = false}) async {
    final sms = await Repo.i.sms(t.smsId);
    String? vpa;
    if (sms != null) vpa = SmsParser.parse(sms.sender, sms.body)?.vpa;
    final field = vpa != null ? 'vpa' : 'counterparty';
    final value = (vpa ?? t.counterparty ?? '').toLowerCase();
    if (value.isEmpty) return;
    await Repo.i.saveRule(Rule(
      matchField: field,
      matchValue: value,
      categoryId: t.categoryId,
      personId: TxnKind.needsPerson(t.kind) ? t.personId : null,
      forPersonId: t.forPersonId,
      kind: t.kind,
      autoConfirm: autoConfirm,
    ));
  }
}
