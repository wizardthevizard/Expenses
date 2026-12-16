import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:sqflite/sqflite.dart';

import '../core/dates.dart';
import '../sms/subscriptions.dart';
import 'db.dart';
import 'models.dart';

class PersonBalance {
  final int theyOweMe;
  final int iOweThem;
  const PersonBalance(this.theyOweMe, this.iOweThem);
  int get net => theyOweMe - iOweThem;
}

class CategoryTotal {
  final int? categoryId;
  final int total;
  const CategoryTotal(this.categoryId, this.total);
}

/// All reads and writes go through here. Writes bump [changes] so screens refresh.
class Repo {
  Repo._();
  static final Repo i = Repo._();

  final ValueNotifier<int> changes = ValueNotifier<int>(0);
  void _changed() => changes.value++;

  Database get _db => AppDb.instance.db;

  // ---------------------------------------------------------------- settings
  Future<String?> getSetting(String key) async {
    final r = await _db.query('settings', where: 'key = ?', whereArgs: [key]);
    return r.isEmpty ? null : r.first['value'] as String?;
  }

  Future<void> setSetting(String key, String? value) async {
    if (value == null) {
      await _db.delete('settings', where: 'key = ?', whereArgs: [key]);
    } else {
      await _db.insert('settings', {'key': key, 'value': value}, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    _changed();
  }

  Future<int?> getInt(String key) async => int.tryParse(await getSetting(key) ?? '');
  Future<bool> getBool(String key, {bool fallback = false}) async {
    final v = await getSetting(key);
    return v == null ? fallback : v == '1';
  }

  Future<void> setBool(String key, bool v) => setSetting(key, v ? '1' : '0');

  // ---------------------------------------------------------------- people
  Future<List<Person>> people({bool includeMe = false}) async {
    final rows = await _db.query('people',
        where: includeMe ? 'archived = 0' : 'archived = 0 AND is_me = 0', orderBy: 'is_household DESC, name COLLATE NOCASE');
    return rows.map(Person.fromMap).toList();
  }

  Future<Person?> person(int? id) async {
    if (id == null) return null;
    final r = await _db.query('people', where: 'id = ?', whereArgs: [id]);
    return r.isEmpty ? null : Person.fromMap(r.first);
  }

  Future<Map<int, Person>> peopleById() async {
    final rows = await _db.query('people');
    return {for (final r in rows) r['id'] as int: Person.fromMap(r)};
  }

  Future<int> savePerson(Person p) async {
    int id;
    if (p.id == null) {
      id = await _db.insert('people', p.toMap());
    } else {
      await _db.update('people', p.toMap(), where: 'id = ?', whereArgs: [p.id]);
      id = p.id!;
    }
    _changed();
    return id;
  }

  Future<void> archivePerson(int id) async {
    await _db.update('people', {'archived': 1}, where: 'id = ?', whereArgs: [id]);
    _changed();
  }

  /// Finds who a payment was with, from its UPI ID, phone-number UPI ID or name.
  Future<Person?> personMatching(String? counterparty, String? vpa) async {
    for (final p in await people()) {
      if (p.matches(counterparty, vpa)) return p;
    }
    return null;
  }

  // ---------------------------------------------------------------- accounts & categories
  Future<List<Account>> accounts() async =>
      (await _db.query('accounts', where: 'archived = 0', orderBy: 'id')).map(Account.fromMap).toList();

  Future<int> saveAccount(Account a) async {
    int id;
    if (a.id == null) {
      id = await _db.insert('accounts', a.toMap());
    } else {
      await _db.update('accounts', a.toMap(), where: 'id = ?', whereArgs: [a.id]);
      id = a.id!;
    }
    _changed();
    return id;
  }

  Future<void> archiveAccount(int id) async {
    await _db.update('accounts', {'archived': 1}, where: 'id = ?', whereArgs: [id]);
    _changed();
  }

  static List<String> _ids(Object? raw) =>
      ((raw as String?) ?? '').split(',').map((x) => x.trim()).where((x) => x.isNotEmpty).toList();

  /// Finds the account an SMS refers to by its digits. Banks show either the
  /// first or the last digits, so an account can hold several digit sets.
  /// When the bank has exactly one account, unknown digits are attached to it
  /// instead of creating a duplicate.
  Future<int?> accountForSms(String? bank, String? digits) async {
    if (digits == null || digits.isEmpty) return null;
    final rows = await _db.query('accounts', where: 'archived = 0');
    for (final r in rows) {
      for (final id in _ids(r['last4'])) {
        if (id.endsWith(digits) || digits.endsWith(id)) return r['id'] as int;
      }
    }
    if (bank != null) {
      final b = bank.toLowerCase();
      final same = rows.where((r) => r['type'] != 'cash' && (r['name'] as String).toLowerCase().startsWith(b)).toList();
      if (same.length == 1) {
        final r = same.first;
        await _db.update('accounts', {'last4': [..._ids(r['last4']), digits].join(',')},
            where: 'id = ?', whereArgs: [r['id']]);
        return r['id'] as int;
      }
    }
    return _db.insert('accounts', {'name': '${bank ?? 'Bank'} ··$digits', 'type': 'bank', 'last4': digits});
  }

  /// Moves everything from account [fromId] into [intoId] and removes [fromId].
  Future<void> mergeAccounts(int fromId, int intoId) async {
    await _db.transaction((tx) async {
      final a = await tx.query('accounts', where: 'id IN (?, ?)', whereArgs: [fromId, intoId]);
      final ids = <String>{};
      for (final r in a) {
        ids.addAll(_ids(r['last4']));
      }
      await tx.update('txns', {'account_id': intoId}, where: 'account_id = ?', whereArgs: [fromId]);
      await tx.update('recurring', {'account_id': intoId}, where: 'account_id = ?', whereArgs: [fromId]);
      await tx.update('bank_balances', {'account_id': intoId}, where: 'account_id = ?', whereArgs: [fromId]);
      await tx.update('adjustments', {'account_id': intoId}, where: 'account_id = ?', whereArgs: [fromId]);
      await tx.update('accounts', {'last4': ids.join(',')}, where: 'id = ?', whereArgs: [intoId]);
      await tx.update('accounts', {'archived': 1, 'last4': null}, where: 'id = ?', whereArgs: [fromId]);
    });
    _changed();
  }

  Future<int> accountTxnCount(int id) async =>
      Sqflite.firstIntValue(await _db.rawQuery('SELECT COUNT(*) FROM txns WHERE account_id = ?', [id])) ?? 0;

  Future<List<Category>> categories({String? kind}) async => (await _db.query('categories',
          where: kind == null ? null : 'kind = ?', whereArgs: kind == null ? null : [kind], orderBy: 'id'))
      .map(Category.fromMap)
      .toList();

  Future<Map<int, Category>> categoriesById() async =>
      {for (final c in await categories()) c.id!: c};

  Future<int> addCategory(Category c) async {
    final id = await _db.insert('categories', c.toMap());
    _changed();
    return id;
  }

  Future<void> updateCategory(Category c) async {
    await _db.update('categories', c.toMap(), where: 'id = ?', whereArgs: [c.id]);
    _changed();
  }

  /// Deletes a category; its entries become uncategorised.
  Future<void> deleteCategory(int id) async {
    await _db.delete('categories', where: 'id = ?', whereArgs: [id]);
    await _db.delete('settings', where: 'key = ?', whereArgs: ['budget_cat_$id']);
    _changed();
  }

  /// Monthly budget per category id, in paise.
  Future<Map<int, int>> categoryBudgets() async {
    final rows = await _db.query('settings', where: "key LIKE 'budget_cat_%'");
    final out = <int, int>{};
    for (final r in rows) {
      final id = int.tryParse((r['key'] as String).substring('budget_cat_'.length));
      final v = int.tryParse((r['value'] as String?) ?? '');
      if (id != null && v != null && v > 0) out[id] = v;
    }
    return out;
  }

  Future<void> setCategoryBudget(int categoryId, int? paise) =>
      setSetting('budget_cat_$categoryId', paise == null || paise <= 0 ? null : '$paise');

  // ---------------------------------------------------------------- transactions
  Future<int> addTxn(Txn t) async {
    final id = await _db.transaction((tx) async {
      final id = await tx.insert('txns', t.toMap()..remove('id'));
      if (t.status == 'confirmed') await _applyEffects(tx, t.copyWith(id: id));
      return id;
    });
    _changed();
    return id;
  }

  Future<void> updateTxn(Txn t) async {
    await _db.transaction((tx) async {
      await _removeEffects(tx, t.id!);
      await tx.update('txns', t.toMap(), where: 'id = ?', whereArgs: [t.id]);
      if (t.status == 'confirmed') await _applyEffects(tx, t);
    });
    _changed();
  }

  Future<void> deleteTxn(int id) async {
    await _db.transaction((tx) async {
      await _removeEffects(tx, id);
      await tx.delete('txns', where: 'id = ?', whereArgs: [id]);
    });
    _changed();
  }

  Future<void> _removeEffects(Transaction tx, int txnId) async {
    await tx.delete('settlements', where: 'txn_id = ?', whereArgs: [txnId]);
    await tx.delete('dues', where: 'txn_id = ?', whereArgs: [txnId]);
  }

  Future<void> _applyEffects(Transaction tx, Txn t) async {
    final now = t.at.millisecondsSinceEpoch;
    Future<void> due(int personId, String direction, String reason) => tx.insert('dues', {
          'person_id': personId,
          'direction': direction,
          'amount': t.amount,
          'txn_id': t.id,
          'reason': reason,
          'created_at': now,
          'due_date': t.dueDate?.millisecondsSinceEpoch,
        });

    switch (t.kind) {
      case TxnKind.expense:
      case TxnKind.emi:
        if (t.recoverFromId != null) await due(t.recoverFromId!, 'they_owe_me', 'on_behalf');
      case TxnKind.lend:
        if (t.personId != null) await due(t.personId!, 'they_owe_me', 'lent');
      case TxnKind.borrow:
        if (t.personId != null) await due(t.personId!, 'i_owe_them', 'borrowed');
      case TxnKind.repayIn:
        if (t.personId != null) await _settle(tx, t.personId!, 'they_owe_me', t.amount, t.id!, t.at);
      case TxnKind.repayOut:
        if (t.personId != null) await _settle(tx, t.personId!, 'i_owe_them', t.amount, t.id!, t.at);
      default:
        break;
    }
  }

  /// Allocates [amount] to the person's oldest open dues first.
  Future<void> _settle(Transaction tx, int personId, String direction, int amount, int txnId, DateTime at) async {
    final open = await tx.rawQuery('''
      SELECT d.id, d.amount - COALESCE((SELECT SUM(s.amount) FROM settlements s WHERE s.due_id = d.id), 0) AS open
      FROM dues d WHERE d.person_id = ? AND d.direction = ? ORDER BY d.created_at, d.id''', [personId, direction]);
    var left = amount;
    for (final r in open) {
      if (left <= 0) break;
      final o = (r['open'] as int?) ?? 0;
      if (o <= 0) continue;
      final take = o < left ? o : left;
      await tx.insert('settlements', {'due_id': r['id'], 'txn_id': txnId, 'amount': take, 'at': at.millisecondsSinceEpoch});
      left -= take;
    }
  }

  /// Parts of a split payment.
  Future<List<Txn>> splitParts(int parentId) async =>
      (await _db.query('txns', where: 'split_of = ?', whereArgs: [parentId], orderBy: 'id')).map(Txn.fromMap).toList();

  /// Replaces the parts of a split payment (old parts and their dues are removed).
  Future<void> replaceSplitParts(int parentId, List<Txn> parts) async {
    final old = await splitParts(parentId);
    await _db.transaction((tx) async {
      for (final o in old) {
        await _removeEffects(tx, o.id!);
        await tx.delete('txns', where: 'id = ?', whereArgs: [o.id]);
      }
      for (final p in parts) {
        final t = Txn(
          kind: p.kind, amount: p.amount, at: p.at, accountId: p.accountId, categoryId: p.categoryId,
          counterparty: p.counterparty, forPersonId: p.forPersonId, recoverFromId: p.recoverFromId,
          note: p.note, status: 'confirmed', source: p.source, splitOf: parentId,
        );
        final id = await tx.insert('txns', t.toMap()..remove('id'));
        await _applyEffects(tx, t.copyWith(id: id));
      }
    });
    _changed();
  }

  Future<Txn?> txn(int id) async {
    final r = await _db.query('txns', where: 'id = ?', whereArgs: [id]);
    return r.isEmpty ? null : Txn.fromMap(r.first);
  }

  Future<List<Txn>> recent({int limit = 8}) async => (await _db.query('txns',
          where: "status = 'confirmed'", orderBy: 'at DESC, id DESC', limit: limit))
      .map(Txn.fromMap)
      .toList();

  Future<List<Txn>> txnsBetween(DateTime start, DateTime end, {String? search, String? kind}) async {
    final where = StringBuffer("status = 'confirmed' AND at >= ? AND at < ?");
    final args = <Object?>[start.millisecondsSinceEpoch, end.millisecondsSinceEpoch];
    if (kind != null) {
      where.write(' AND kind = ?');
      args.add(kind);
    }
    if (search != null && search.trim().isNotEmpty) {
      final raw = search.trim();
      if (raw.startsWith('#') && raw.length > 1) {
        where.write(' AND tags LIKE ?');
        args.add('%,${raw.substring(1).toLowerCase()},%');
      } else {
        where.write(' AND (note LIKE ? OR counterparty LIKE ? OR tags LIKE ?)');
        final q = '%$raw%';
        args..add(q)..add(q)..add(q);
      }
    }
    return (await _db.query('txns', where: where.toString(), whereArgs: args, orderBy: 'at DESC, id DESC'))
        .map(Txn.fromMap)
        .toList();
  }

  /// Spending in a period for one category (or uncategorised), or done for one person.
  Future<List<Txn>> spendingFiltered(DateTime start, DateTime end,
      {int? categoryId, bool uncategorised = false, int? forPersonId}) async {
    final where = StringBuffer("status = 'confirmed' AND kind IN ('expense','emi') AND at >= ? AND at < ?");
    final args = <Object?>[start.millisecondsSinceEpoch, end.millisecondsSinceEpoch];
    if (uncategorised) {
      where.write(' AND category_id IS NULL');
    } else if (categoryId != null) {
      where.write(' AND category_id = ?');
      args.add(categoryId);
    }
    if (forPersonId != null) {
      where.write(' AND for_person_id = ?');
      args.add(forPersonId);
    }
    return (await _db.query('txns', where: where.toString(), whereArgs: args, orderBy: 'at DESC, id DESC'))
        .map(Txn.fromMap)
        .toList();
  }

  Future<int?> categoryIdByIcon(String icon) async {
    final r = await _db.query('categories', columns: ['id'], where: 'icon = ?', whereArgs: [icon], limit: 1);
    return r.isEmpty ? null : r.first['id'] as int;
  }

  Future<List<Txn>> drafts() async =>
      (await _db.query('txns', where: "status = 'draft'", orderBy: 'at DESC')).map(Txn.fromMap).toList();

  Future<int> draftCount() async =>
      Sqflite.firstIntValue(await _db.rawQuery("SELECT COUNT(*) FROM txns WHERE status = 'draft'")) ?? 0;

  Future<List<Txn>> personHistory(int personId) async => (await _db.query('txns',
          where: "status = 'confirmed' AND (person_id = ? OR for_person_id = ? OR recover_from_id = ?)",
          whereArgs: [personId, personId, personId],
          orderBy: 'at DESC',
          limit: 200))
      .map(Txn.fromMap)
      .toList();

  // ---------------------------------------------------------------- balance
  static const balanceStartKey = 'balance_start';
  static const balanceStartAtKey = 'balance_start_at';

  /// Starting balance (paise) and the day it applies from, if set.
  Future<({int amount, DateTime from})?> balanceStart() async {
    final a = await getInt(balanceStartKey);
    final t = await getInt(balanceStartAtKey);
    if (a == null || t == null) return null;
    return (amount: a, from: DateTime.fromMillisecondsSinceEpoch(t));
  }

  Future<void> setBalanceStart(int? amount, DateTime from) async {
    if (amount == null) {
      await setSetting(balanceStartKey, null);
      await setSetting(balanceStartAtKey, null);
      return;
    }
    await setSetting(balanceStartAtKey, '${DateTime(from.year, from.month, from.day).millisecondsSinceEpoch}');
    await setSetting(balanceStartKey, '$amount');
  }

  static const inKinds = "('income','borrow','repay_in')";
  static const outKinds = "('expense','lend','repay_out','emi','withdraw')";
  static const _net =
      "COALESCE(SUM(CASE WHEN kind IN $inKinds THEN amount WHEN kind IN $outKinds THEN -amount ELSE 0 END), 0)";
  static const _netOut =
      "COALESCE(SUM(CASE WHEN kind IN $outKinds THEN amount WHEN kind IN $inKinds THEN -amount ELSE 0 END), 0)";

  // Cash in hand -------------------------------------------------------------
  static const cashSeparateKey = 'cash_separate';
  Future<bool> cashSeparate() => getBool(cashSeparateKey);

  Future<List<int>> cashAccountIds() async =>
      (await _db.query('accounts', columns: ['id'], where: "type = 'cash'")).map((r) => r['id'] as int).toList();

  Future<int> cashAccountId() async {
    final ids = await cashAccountIds();
    if (ids.isNotEmpty) return ids.first;
    return _db.insert('accounts', {'name': 'Cash', 'type': 'cash'});
  }

  Future<({int amount, DateTime from})?> cashStart() async {
    final a = await getInt('cash_start');
    final t = await getInt('cash_start_at');
    if (a == null || t == null) return null;
    return (amount: a, from: DateTime.fromMillisecondsSinceEpoch(t));
  }

  Future<void> setCashStart(int amount, DateTime from) async {
    await setSetting('cash_start_at', '${from.millisecondsSinceEpoch}');
    await setSetting('cash_start', '$amount');
  }

  /// Cash in hand: what you had, plus ATM withdrawals, minus cash spending.
  Future<int?> cashBalance() async {
    final start = await cashStart();
    if (start == null) return null;
    final ids = (await cashAccountIds()).join(',');
    final from = start.from.millisecondsSinceEpoch;
    final onCash = ids.isEmpty
        ? 0
        : Sqflite.firstIntValue(await _db.rawQuery(
                "SELECT $_net FROM txns WHERE status='confirmed' AND kind != 'withdraw' AND account_id IN ($ids) AND at >= ?",
                [from])) ??
            0;
    final withdrawn = Sqflite.firstIntValue(await _db.rawQuery(
            "SELECT COALESCE(SUM(amount),0) FROM txns WHERE status='confirmed' AND kind = 'withdraw' AND at >= ?", [from])) ??
        0;
    return start.amount + onCash + withdrawn;
  }

  /// SQL condition that leaves out cash-account entries when cash is tracked separately.
  Future<String> _bankOnly() async {
    if (!await cashSeparate()) return '';
    final ids = (await cashAccountIds()).join(',');
    return ids.isEmpty ? '' : ' AND (account_id IS NULL OR account_id NOT IN ($ids))';
  }

  /// Money you have now (in the bank, or everywhere when cash isn't tracked
  /// separately): the starting balance plus everything that came in, minus
  /// everything that went out, plus any adjustments, from the start day on.
  Future<int?> currentBalance() async {
    final start = await balanceStart();
    if (start == null) return null;
    final from = start.from.millisecondsSinceEpoch;
    final bankOnly = await _bankOnly();
    final net = Sqflite.firstIntValue(
            await _db.rawQuery("SELECT $_net FROM txns WHERE status = 'confirmed' AND at >= ?$bankOnly", [from])) ??
        0;
    final adj = Sqflite.firstIntValue(
            await _db.rawQuery('SELECT COALESCE(SUM(amount),0) FROM adjustments WHERE at >= ?', [from])) ??
        0;
    return start.amount + net + adj;
  }

  // Bank balances & adjustments ---------------------------------------------
  Future<void> addReading(int accountId, int amount, DateTime at, {int? smsId, String source = 'sms'}) async {
    await _db.insert('bank_balances',
        {'account_id': accountId, 'amount': amount, 'at': at.millisecondsSinceEpoch, 'sms_id': smsId, 'source': source},
        conflictAlgorithm: ConflictAlgorithm.ignore);
    _changed();
  }

  /// Latest bank figure for each account.
  Future<Map<int, BankReading>> latestReadings() async {
    final rows = await _db.rawQuery('SELECT * FROM bank_balances ORDER BY at, id');
    final out = <int, BankReading>{};
    for (final r in rows) {
      final b = BankReading.fromMap(r);
      out[b.accountId] = b;
    }
    return out;
  }

  /// What moved in or out of an account after [after] (exclusive).
  Future<int> accountNetSince(int accountId, DateTime after) async =>
      Sqflite.firstIntValue(await _db.rawQuery(
          "SELECT $_net FROM txns WHERE status = 'confirmed' AND account_id = ? AND at > ?",
          [accountId, after.millisecondsSinceEpoch])) ??
      0;

  /// Bank accounts with their last bank figure and today's estimate.
  Future<List<AccountBalance>> accountBalances() async {
    final readings = await latestReadings();
    final out = <AccountBalance>[];
    for (final a in await accounts()) {
      if (a.type == 'cash') continue;
      final r = readings[a.id];
      out.add(AccountBalance(a, r, r == null ? null : r.amount + await accountNetSince(a.id!, r.at)));
    }
    return out;
  }

  Future<List<Adjustment>> adjustments() async =>
      (await _db.query('adjustments', orderBy: 'at DESC')).map(Adjustment.fromMap).toList();

  Future<void> addAdjustment(int amount, {String? note, int? accountId}) async {
    await _db.insert('adjustments',
        {'amount': amount, 'at': DateTime.now().millisecondsSinceEpoch, 'note': note, 'account_id': accountId});
    _changed();
  }

  Future<void> deleteAdjustment(int id) async {
    await _db.delete('adjustments', where: 'id = ?', whereArgs: [id]);
    _changed();
  }

  /// Compares Tabs' balance with the bank's latest figures. Null when there is
  /// nothing to compare yet.
  Future<BalanceCheck?> balanceCheck() async {
    final start = await balanceStart();
    final tabs = await currentBalance();
    if (start == null || tabs == null) return null;
    var bank = 0;
    DateTime? latest;
    final missing = <Account>[];
    for (final ab in await accountBalances()) {
      final r = ab.reading;
      if (r == null) {
        final used = Sqflite.firstIntValue(await _db.rawQuery(
                "SELECT COUNT(*) FROM txns WHERE status='confirmed' AND account_id = ? AND at >= ?",
                [ab.account.id, start.from.millisecondsSinceEpoch])) ??
            0;
        if (used > 0) missing.add(ab.account);
        continue;
      }
      bank += ab.estimate!;
      if (latest == null || r.at.isAfter(latest)) latest = r.at;
    }
    if (latest == null) return null;
    final d = await _db.rawQuery("SELECT COUNT(*) AS n, $_netOut AS net FROM txns WHERE status = 'draft' AND at >= ?",
        [start.from.millisecondsSinceEpoch]);
    return BalanceCheck(tabs, bank, latest, missing, (d.first['n'] as int?) ?? 0, (d.first['net'] as int?) ?? 0);
  }

  // Reversals -----------------------------------------------------------------
  /// The payment a reversal / failed-transaction credit refers to.
  Future<Txn?> findReversible({String? ref, required int amount, required DateTime before}) async {
    if (ref != null && ref.isNotEmpty) {
      final r = await _db.query('txns',
          where: "ref = ? AND kind IN $outKinds AND status IN ('confirmed','draft')", whereArgs: [ref], limit: 1);
      if (r.isNotEmpty) return Txn.fromMap(r.first);
    }
    final w = const Duration(days: 15).inMilliseconds;
    final r = await _db.query('txns',
        where: "amount = ? AND kind IN $outKinds AND status IN ('confirmed','draft') AND split_of IS NULL AND at BETWEEN ? AND ?",
        whereArgs: [amount, before.millisecondsSinceEpoch - w, before.millisecondsSinceEpoch],
        orderBy: 'at DESC',
        limit: 1);
    return r.isEmpty ? null : Txn.fromMap(r.first);
  }

  /// Takes a payment (and its split parts) out of the books because the bank reversed it.
  Future<void> markReversed(int id) async {
    await _db.transaction((tx) async {
      final parts = await tx.query('txns', columns: ['id'], where: 'split_of = ?', whereArgs: [id]);
      for (final x in [id, ...parts.map((r) => r['id'] as int)]) {
        await _removeEffects(tx, x);
        await tx.update('txns', {'status': 'reversed'}, where: 'id = ?', whereArgs: [x]);
      }
    });
    _changed();
  }

  // Goals ---------------------------------------------------------------------
  static const _goalSelect =
      'SELECT g.*, COALESCE((SELECT SUM(m.amount) FROM goal_moves m WHERE m.goal_id = g.id), 0) AS saved FROM goals g';

  Future<List<Goal>> goals() async =>
      (await _db.rawQuery('$_goalSelect ORDER BY g.done, g.created_at')).map(Goal.fromMap).toList();

  Future<Goal?> goal(int id) async {
    final r = await _db.rawQuery('$_goalSelect WHERE g.id = ?', [id]);
    return r.isEmpty ? null : Goal.fromMap(r.first);
  }

  Future<int> saveGoal(Goal g) async {
    int id;
    if (g.id == null) {
      id = await _db.insert('goals', g.toMap());
    } else {
      await _db.update('goals', g.toMap(), where: 'id = ?', whereArgs: [g.id]);
      id = g.id!;
    }
    _changed();
    return id;
  }

  Future<void> deleteGoal(int id) async {
    await _db.delete('goals', where: 'id = ?', whereArgs: [id]);
    _changed();
  }

  Future<List<GoalMove>> goalMoves(int goalId) async =>
      (await _db.query('goal_moves', where: 'goal_id = ?', whereArgs: [goalId], orderBy: 'at DESC, id DESC'))
          .map(GoalMove.fromMap)
          .toList();

  Future<void> addGoalMove(int goalId, int amount, {String? note}) async {
    await _db.insert('goal_moves',
        {'goal_id': goalId, 'amount': amount, 'at': DateTime.now().millisecondsSinceEpoch, 'note': note});
    _changed();
  }

  Future<void> deleteGoalMove(int id) async {
    await _db.delete('goal_moves', where: 'id = ?', whereArgs: [id]);
    _changed();
  }

  /// Money set aside across goals that aren't finished.
  Future<int> savedForGoals() async =>
      Sqflite.firstIntValue(await _db.rawQuery(
          'SELECT COALESCE(SUM(m.amount),0) FROM goal_moves m JOIN goals g ON g.id = m.goal_id WHERE g.done = 0')) ??
      0;

  // Today / recap helpers -----------------------------------------------------
  /// Spending today, counting payments still waiting in Review.
  Future<int> spentToday() async {
    final s = dayStart(DateTime.now());
    return Sqflite.firstIntValue(await _db.rawQuery(
            "SELECT COALESCE(SUM(amount),0) FROM txns WHERE status IN ('confirmed','draft') AND kind IN $_spendKinds AND at >= ?",
            [s.millisecondsSinceEpoch])) ??
        0;
  }

  /// Most-used categories of a kind over the last [days] days (for notification buttons).
  Future<List<Category>> topCategories(String kind, {int n = 2, int days = 60}) async {
    final since = DateTime.now().subtract(Duration(days: days)).millisecondsSinceEpoch;
    final rows = await _db.rawQuery('''
      SELECT c.*, COUNT(t.id) AS uses FROM categories c
      LEFT JOIN txns t ON t.category_id = c.id AND t.status = 'confirmed' AND t.at >= ?
      WHERE c.kind = ? GROUP BY c.id ORDER BY uses DESC, c.id LIMIT ?''', [since, kind, n]);
    return rows.map(Category.fromMap).toList();
  }

  /// The biggest single payment in a period.
  Future<Txn?> biggestSpend(DateTime start, DateTime end) async {
    final r = await _db.query('txns',
        where: "status='confirmed' AND kind IN $_spendKinds AND at >= ? AND at < ?",
        whereArgs: [start.millisecondsSinceEpoch, end.millisecondsSinceEpoch],
        orderBy: 'amount DESC',
        limit: 1);
    return r.isEmpty ? null : Txn.fromMap(r.first);
  }

  Future<int> spendCount(DateTime start, DateTime end) async =>
      Sqflite.firstIntValue(await _db.rawQuery(
          "SELECT COUNT(*) FROM txns WHERE status='confirmed' AND kind IN $_spendKinds AND at >= ? AND at < ?",
          [start.millisecondsSinceEpoch, end.millisecondsSinceEpoch])) ??
      0;

  Future<int?> smsRowId(int androidId) async {
    final r = await _db.query('sms', columns: ['id'], where: 'android_id = ?', whereArgs: [androidId]);
    return r.isEmpty ? null : r.first['id'] as int;
  }

  // ---------------------------------------------------------------- spending stats
  static const _spendKinds = "('expense','emi')";

  Future<int> spendBetween(DateTime start, DateTime end) async =>
      Sqflite.firstIntValue(await _db.rawQuery(
          "SELECT COALESCE(SUM(amount),0) FROM txns WHERE status='confirmed' AND kind IN $_spendKinds AND at >= ? AND at < ?",
          [start.millisecondsSinceEpoch, end.millisecondsSinceEpoch])) ??
      0;

  Future<int> incomeBetween(DateTime start, DateTime end) async =>
      Sqflite.firstIntValue(await _db.rawQuery(
          "SELECT COALESCE(SUM(amount),0) FROM txns WHERE status='confirmed' AND kind = 'income' AND at >= ? AND at < ?",
          [start.millisecondsSinceEpoch, end.millisecondsSinceEpoch])) ??
      0;

  /// Spend for each of the [days] days ending today (oldest first).
  Future<List<int>> dailySpend(int days) async {
    final today = dayStart(DateTime.now());
    final start = today.subtract(Duration(days: days - 1));
    final rows = await _db.rawQuery(
        "SELECT at, amount FROM txns WHERE status='confirmed' AND kind IN $_spendKinds AND at >= ?",
        [start.millisecondsSinceEpoch]);
    final out = List<int>.filled(days, 0);
    for (final r in rows) {
      final d = dayStart(DateTime.fromMillisecondsSinceEpoch(r['at'] as int));
      final idx = d.difference(start).inDays;
      if (idx >= 0 && idx < days) out[idx] += r['amount'] as int;
    }
    return out;
  }

  Future<List<CategoryTotal>> spendByCategory(DateTime start, DateTime end) async {
    final rows = await _db.rawQuery(
        "SELECT category_id, SUM(amount) AS total FROM txns WHERE status='confirmed' AND kind IN $_spendKinds AND at >= ? AND at < ? GROUP BY category_id ORDER BY total DESC",
        [start.millisecondsSinceEpoch, end.millisecondsSinceEpoch]);
    return rows.map((r) => CategoryTotal(r['category_id'] as int?, (r['total'] as int?) ?? 0)).toList();
  }

  /// Spend done *for* other people (forPersonId -> total).
  Future<Map<int, int>> spendByFor(DateTime start, DateTime end) async {
    final rows = await _db.rawQuery(
        "SELECT for_person_id, SUM(amount) AS total FROM txns WHERE status='confirmed' AND kind IN $_spendKinds AND for_person_id IS NOT NULL AND at >= ? AND at < ? GROUP BY for_person_id ORDER BY total DESC",
        [start.millisecondsSinceEpoch, end.millisecondsSinceEpoch]);
    return {for (final r in rows) r['for_person_id'] as int: (r['total'] as int?) ?? 0};
  }

  /// Total spend for each of the last [n] months, oldest first.
  Future<List<int>> monthlySpend(int n) async {
    final now = DateTime.now();
    final out = <int>[];
    for (var k = n - 1; k >= 0; k--) {
      final s = DateTime(now.year, now.month - k);
      out.add(await spendBetween(s, DateTime(s.year, s.month + 1)));
    }
    return out;
  }

  // ---------------------------------------------------------------- dues
  static const _dueSelect = '''
    SELECT d.*,
      COALESCE((SELECT SUM(s.amount) FROM settlements s WHERE s.due_id = d.id), 0) AS settled,
      COALESCE(NULLIF(t.note, ''), t.counterparty, c.name, '') AS title,
      t.for_person_id AS for_person_id
    FROM dues d JOIN txns t ON t.id = d.txn_id LEFT JOIN categories c ON c.id = t.category_id''';

  Future<List<Due>> dues({int? personId, bool openOnly = true}) async {
    final where = <String>[];
    final args = <Object?>[];
    if (personId != null) {
      where.add('d.person_id = ?');
      args.add(personId);
    }
    final sql = '$_dueSelect ${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}'} ORDER BY d.created_at DESC';
    final list = (await _db.rawQuery(sql, args)).map(Due.fromMap).toList();
    return openOnly ? list.where((d) => d.outstanding > 0).toList() : list;
  }

  Future<Map<int, PersonBalance>> balances() async {
    final rows = await _db.rawQuery('''
      SELECT d.person_id AS pid, d.direction AS dir,
        SUM(d.amount - COALESCE((SELECT SUM(s.amount) FROM settlements s WHERE s.due_id = d.id), 0)) AS open
      FROM dues d GROUP BY d.person_id, d.direction''');
    final map = <int, List<int>>{};
    for (final r in rows) {
      final e = map.putIfAbsent(r['pid'] as int, () => [0, 0]);
      final v = (r['open'] as int?) ?? 0;
      if (r['dir'] == 'they_owe_me') {
        e[0] += v;
      } else {
        e[1] += v;
      }
    }
    return map.map((k, v) => MapEntry(k, PersonBalance(v[0], v[1])));
  }

  Future<DateTime?> lastSettlementWith(int personId) async {
    final v = Sqflite.firstIntValue(await _db.rawQuery(
        'SELECT MAX(s.at) FROM settlements s JOIN dues d ON d.id = s.due_id WHERE d.person_id = ?', [personId]));
    return v == null ? null : DateTime.fromMillisecondsSinceEpoch(v);
  }

  // ---------------------------------------------------------------- loans
  Future<List<Loan>> loans() async =>
      (await _db.query('loans', orderBy: 'closed, start DESC')).map(Loan.fromMap).toList();

  Future<Loan?> loan(int id) async {
    final r = await _db.query('loans', where: 'id = ?', whereArgs: [id]);
    return r.isEmpty ? null : Loan.fromMap(r.first);
  }

  Future<int> saveLoan(Loan l) async {
    int id;
    if (l.id == null) {
      id = await _db.insert('loans', l.toMap());
    } else {
      await _db.update('loans', l.toMap(), where: 'id = ?', whereArgs: [l.id]);
      id = l.id!;
    }
    _changed();
    return id;
  }

  Future<void> deleteLoan(int id) async {
    await _db.delete('loans', where: 'id = ?', whereArgs: [id]);
    _changed();
  }

  /// Regular instalments (prepayments excluded).
  Future<List<Txn>> loanPayments(int loanId) async => (await _db.query('txns',
          where: "loan_id = ? AND status = 'confirmed' AND (ref IS NULL OR ref != 'prepay')",
          whereArgs: [loanId],
          orderBy: 'at'))
      .map(Txn.fromMap)
      .toList();

  Future<List<Txn>> loanPrepayments(int loanId) async => (await _db.query('txns',
          where: "loan_id = ? AND status = 'confirmed' AND ref = 'prepay'", whereArgs: [loanId], orderBy: 'at'))
      .map(Txn.fromMap)
      .toList();

  /// Every confirmed entry, oldest first (for CSV export).
  Future<List<Txn>> allTxns({DateTime? from, DateTime? to}) async {
    final where = StringBuffer("status = 'confirmed'");
    final args = <Object?>[];
    if (from != null) {
      where.write(' AND at >= ?');
      args.add(from.millisecondsSinceEpoch);
    }
    if (to != null) {
      where.write(' AND at < ?');
      args.add(to.millisecondsSinceEpoch);
    }
    return (await _db.query('txns', where: where.toString(), whereArgs: args, orderBy: 'at, id')).map(Txn.fromMap).toList();
  }

  // ---------------------------------------------------------------- recurring
  Future<List<Recurring>> recurring() async =>
      (await _db.query('recurring', orderBy: 'active DESC, next_at')).map(Recurring.fromMap).toList();

  Future<void> saveRecurring(Recurring r) async {
    if (r.id == null) {
      await _db.insert('recurring', r.toMap());
    } else {
      await _db.update('recurring', r.toMap(), where: 'id = ?', whereArgs: [r.id]);
    }
    _changed();
  }

  /// Creates or updates an AutoPay mandate seen in SMS (tracked only, never auto-logged).
  Future<void> upsertMandate({required String merchant, int? amount, required bool active, required String note, DateTime? next}) async {
    final k = Subs.key(merchant);
    final rows = (await _db.query('recurring', where: 'track_only = 1')).where((r) => Subs.key(r['name'] as String) == k).toList();
    if (rows.isEmpty) {
      await _db.insert('recurring', {
        'name': Subs.displayName(merchant),
        'kind': 'expense',
        'amount': amount ?? 0,
        'every': 'monthly',
        'next_at': (next ?? DateTime.now()).millisecondsSinceEpoch,
        'auto_add': 0,
        'active': active ? 1 : 0,
        'track_only': 1,
        'status_note': note,
      });
    } else {
      await _db.update(
          'recurring',
          {
            if (amount != null && amount > 0) 'amount': amount,
            if (next != null) 'next_at': next.millisecondsSinceEpoch,
            'active': active ? 1 : 0,
            'status_note': note,
          },
          where: 'id = ?',
          whereArgs: [rows.first['id']]);
    }
    _changed();
  }

  /// Merchant keys of AutoPay entries already known.
  Future<Set<String>> mandateKeys() async =>
      (await _db.query('recurring', columns: ['name'], where: 'track_only = 1')).map((r) => Subs.key(r['name'] as String)).toSet();

  Future<int?> subscriptionsCategoryId() async {
    final r = await _db.query('categories', columns: ['id'], where: "icon = 'subscriptions'", limit: 1);
    return r.isEmpty ? null : r.first['id'] as int;
  }

  Future<void> deleteRecurring(int id) async {
    await _db.delete('recurring', where: 'id = ?', whereArgs: [id]);
    _changed();
  }

  // ---------------------------------------------------------------- rules
  Future<List<Rule>> rules() async => (await _db.query('rules', orderBy: 'hits DESC')).map(Rule.fromMap).toList();

  Future<void> saveRule(Rule r) async {
    await _db.insert('rules', r.toMap()..remove('id'), conflictAlgorithm: ConflictAlgorithm.replace);
    _changed();
  }

  Future<void> deleteRule(int id) async {
    await _db.delete('rules', where: 'id = ?', whereArgs: [id]);
    _changed();
  }

  Future<Rule?> ruleFor({String? vpa, String? counterparty}) async {
    if (vpa != null && vpa.isNotEmpty) {
      final r = await _db.query('rules',
          where: "match_field = 'vpa' AND match_value = ?", whereArgs: [vpa.toLowerCase()]);
      if (r.isNotEmpty) return Rule.fromMap(r.first);
    }
    if (counterparty != null && counterparty.isNotEmpty) {
      final r = await _db.query('rules',
          where: "match_field = 'counterparty' AND match_value = ?", whereArgs: [counterparty.toLowerCase()]);
      if (r.isNotEmpty) return Rule.fromMap(r.first);
    }
    return null;
  }

  Future<void> bumpRule(int id) async =>
      _db.rawUpdate('UPDATE rules SET hits = hits + 1 WHERE id = ?', [id]);

  // ---------------------------------------------------------------- sms
  /// Stores an SMS once. Returns its row id, or null when already seen.
  Future<int?> insertSms(int androidId, String sender, String body, DateTime at, String status) async {
    final id = await _db.insert(
        'sms', {'android_id': androidId, 'sender': sender, 'body': body, 'received_at': at.millisecondsSinceEpoch, 'status': status},
        conflictAlgorithm: ConflictAlgorithm.ignore);
    return id <= 0 ? null : id;
  }

  Future<List<SmsRecord>> storedSms({String? status}) async => (await _db.query('sms',
          where: status == null ? null : 'status = ?', whereArgs: status == null ? null : [status], orderBy: 'received_at'))
      .map(SmsRecord.fromMap)
      .toList();

  /// Housekeeping: hides ignored SMS older than [days] from the Ignored list and
  /// drops their text. The row stays so the same SMS is never imported twice.
  Future<int> pruneIgnoredSms({int days = 30}) async {
    final cutoff = DateTime.now().subtract(Duration(days: days)).millisecondsSinceEpoch;
    return _db.update('sms', {'status': 'dismissed', 'body': ''},
        where: "status IN ('ignored', 'mandate') AND received_at < ?", whereArgs: [cutoff]);
  }

  /// "Clear list" on the Ignored SMS screen.
  Future<void> dismissIgnoredSms() async {
    await _db.update('sms', {'status': 'dismissed', 'body': ''}, where: "status = 'ignored'");
    _changed();
  }

  Future<void> setSmsStatus(int id, String status) async =>
      _db.update('sms', {'status': status}, where: 'id = ?', whereArgs: [id]);

  Future<bool> smsSeen(int androidId) async =>
      (await _db.query('sms', columns: ['id'], where: 'android_id = ?', whereArgs: [androidId])).isNotEmpty;

  Future<SmsRecord?> sms(int? id) async {
    if (id == null) return null;
    final r = await _db.query('sms', where: 'id = ?', whereArgs: [id]);
    return r.isEmpty ? null : SmsRecord.fromMap(r.first);
  }

  /// True if a transaction with the same reference, or the same amount and
  /// direction within 3 minutes, already exists.
  Future<bool> isDuplicate({String? ref, required int amount, required bool out, required DateTime at}) async {
    if (ref != null && ref.isNotEmpty) {
      final r = await _db.query('txns', columns: ['id'], where: 'ref = ?', whereArgs: [ref]);
      if (r.isNotEmpty) return true;
    }
    final kinds = out ? outKinds : inKinds;
    final w = const Duration(minutes: 3).inMilliseconds;
    final r = await _db.rawQuery(
        "SELECT id FROM txns WHERE source = 'sms' AND amount = ? AND kind IN $kinds AND at BETWEEN ? AND ?",
        [amount, at.millisecondsSinceEpoch - w, at.millisecondsSinceEpoch + w]);
    return r.isNotEmpty;
  }

  /// Marks the source SMS of a dismissed draft as ignored and deletes the draft.
  Future<void> ignoreDraft(Txn t) async {
    await _db.transaction((tx) async {
      await tx.delete('txns', where: 'id = ?', whereArgs: [t.id]);
      if (t.smsId != null) {
        await tx.update('sms', {'status': 'ignored'}, where: 'id = ?', whereArgs: [t.smsId]);
      }
    });
    _changed();
  }

  void notifyChanged() => _changed();
}
