import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Opens the SQLite database and owns the schema.
class AppDb {
  AppDb._();
  static final AppDb instance = AppDb._();

  static const version = 2;
  Database? _db;

  Database get db {
    final d = _db;
    if (d == null) throw StateError('Database not opened');
    return d;
  }

  Future<void> open() async {
    if (_db != null) return;
    final dir = await getDatabasesPath();
    _db = await openDatabase(
      p.join(dir, 'tabs.db'),
      version: version,
      onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, v) async {
        final batch = db.batch();
        for (final s in schema) {
          batch.execute(s);
        }
        for (final st in v2) {
          batch.execute(st);
        }
        _seed(batch);
        await batch.commit(noResult: true);
      },
      onUpgrade: (db, oldV, newV) async {
        if (oldV < 2) {
          for (final st in v2) {
            await db.execute(st);
          }
        }
      },
    );
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  /// Path of the database file (used by backup).
  Future<String> path() async => p.join(await getDatabasesPath(), 'tabs.db');

  static const schema = <String>[
    '''CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT)''',
    '''CREATE TABLE people(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      photo_path TEXT,
      relation TEXT,
      phone TEXT,
      upi_ids TEXT,
      is_me INTEGER NOT NULL DEFAULT 0,
      is_household INTEGER NOT NULL DEFAULT 0,
      recover_from_id INTEGER REFERENCES people(id) ON DELETE SET NULL,
      archived INTEGER NOT NULL DEFAULT 0)''',
    '''CREATE TABLE accounts(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      type TEXT NOT NULL DEFAULT 'bank',
      last4 TEXT,
      opening_balance INTEGER NOT NULL DEFAULT 0,
      archived INTEGER NOT NULL DEFAULT 0)''',
    '''CREATE TABLE categories(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      kind TEXT NOT NULL DEFAULT 'expense',
      icon TEXT NOT NULL DEFAULT 'other')''',
    '''CREATE TABLE sms(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      android_id INTEGER NOT NULL UNIQUE,
      sender TEXT NOT NULL,
      body TEXT NOT NULL,
      received_at INTEGER NOT NULL,
      status TEXT NOT NULL DEFAULT 'parsed')''',
    '''CREATE TABLE loans(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      direction TEXT NOT NULL,
      name TEXT NOT NULL,
      lender TEXT,
      person_id INTEGER REFERENCES people(id) ON DELETE SET NULL,
      principal INTEGER NOT NULL,
      rate_bp INTEGER NOT NULL DEFAULT 0,
      interest_type TEXT NOT NULL DEFAULT 'reducing',
      start INTEGER NOT NULL,
      tenure_months INTEGER NOT NULL DEFAULT 12,
      emi INTEGER NOT NULL DEFAULT 0,
      sms_hint TEXT,
      closed INTEGER NOT NULL DEFAULT 0)''',
    '''CREATE TABLE txns(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      kind TEXT NOT NULL,
      amount INTEGER NOT NULL,
      at INTEGER NOT NULL,
      account_id INTEGER REFERENCES accounts(id) ON DELETE SET NULL,
      category_id INTEGER REFERENCES categories(id) ON DELETE SET NULL,
      counterparty TEXT,
      person_id INTEGER REFERENCES people(id) ON DELETE SET NULL,
      for_person_id INTEGER REFERENCES people(id) ON DELETE SET NULL,
      recover_from_id INTEGER REFERENCES people(id) ON DELETE SET NULL,
      note TEXT,
      status TEXT NOT NULL DEFAULT 'confirmed',
      source TEXT NOT NULL DEFAULT 'manual',
      sms_id INTEGER REFERENCES sms(id) ON DELETE SET NULL,
      loan_id INTEGER REFERENCES loans(id) ON DELETE SET NULL,
      ref TEXT,
      due_date INTEGER)''',
    'CREATE INDEX idx_txns_at ON txns(at)',
    'CREATE INDEX idx_txns_ref ON txns(ref)',
    '''CREATE TABLE dues(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      person_id INTEGER NOT NULL REFERENCES people(id) ON DELETE CASCADE,
      direction TEXT NOT NULL,
      amount INTEGER NOT NULL,
      txn_id INTEGER NOT NULL REFERENCES txns(id) ON DELETE CASCADE,
      reason TEXT NOT NULL,
      created_at INTEGER NOT NULL,
      due_date INTEGER)''',
    '''CREATE TABLE settlements(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      due_id INTEGER NOT NULL REFERENCES dues(id) ON DELETE CASCADE,
      txn_id INTEGER NOT NULL REFERENCES txns(id) ON DELETE CASCADE,
      amount INTEGER NOT NULL,
      at INTEGER NOT NULL)''',
    '''CREATE TABLE rules(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      match_field TEXT NOT NULL,
      match_value TEXT NOT NULL,
      category_id INTEGER REFERENCES categories(id) ON DELETE SET NULL,
      person_id INTEGER REFERENCES people(id) ON DELETE CASCADE,
      for_person_id INTEGER REFERENCES people(id) ON DELETE CASCADE,
      kind TEXT,
      auto_confirm INTEGER NOT NULL DEFAULT 0,
      hits INTEGER NOT NULL DEFAULT 0,
      UNIQUE(match_field, match_value))''',
  ];

  /// Version 2: receipts, tags, repeating payments.
  static const v2 = <String>[
    'ALTER TABLE txns ADD COLUMN receipt_path TEXT',
    'ALTER TABLE txns ADD COLUMN tags TEXT',
    '''CREATE TABLE recurring(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      kind TEXT NOT NULL DEFAULT 'expense',
      amount INTEGER NOT NULL,
      category_id INTEGER REFERENCES categories(id) ON DELETE SET NULL,
      account_id INTEGER REFERENCES accounts(id) ON DELETE SET NULL,
      for_person_id INTEGER REFERENCES people(id) ON DELETE SET NULL,
      recover_from_id INTEGER REFERENCES people(id) ON DELETE SET NULL,
      every TEXT NOT NULL DEFAULT 'monthly',
      next_at INTEGER NOT NULL,
      auto_add INTEGER NOT NULL DEFAULT 0,
      active INTEGER NOT NULL DEFAULT 1)''',
  ];

  static const expenseCategories = [
    ['Food', 'food'],
    ['Groceries', 'groceries'],
    ['Transport', 'transport'],
    ['Fuel', 'fuel'],
    ['Shopping', 'shopping'],
    ['Bills & recharge', 'bills'],
    ['Rent', 'rent'],
    ['Education', 'education'],
    ['Health', 'health'],
    ['Entertainment', 'fun'],
    ['Travel', 'travel'],
    ['Gifts', 'gift'],
    ['Bike', 'bike'],
    ['Other', 'other'],
  ];
  static const incomeCategories = [
    ['Pocket money', 'wallet'],
    ['Salary', 'salary'],
    ['Refund', 'refund'],
    ['Other income', 'other'],
  ];

  static void _seed(Batch b) {
    b.insert('people', {'name': 'Me', 'is_me': 1});
    b.insert('people', {'name': 'Household', 'relation': 'Home', 'is_household': 1});
    b.insert('accounts', {'name': 'Cash', 'type': 'cash'});
    for (final c in expenseCategories) {
      b.insert('categories', {'name': c[0], 'kind': 'expense', 'icon': c[1]});
    }
    for (final c in incomeCategories) {
      b.insert('categories', {'name': c[0], 'kind': 'income', 'icon': c[1]});
    }
  }
}
