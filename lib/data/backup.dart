import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'db.dart';
import 'repo.dart';

/// Whole-database export/import as JSON (encrypted on the Kotlin side).
class Backup {
  static const tables = ['settings', 'people', 'accounts', 'categories', 'sms', 'loans', 'txns', 'dues', 'settlements', 'rules', 'recurring', 'adjustments', 'bank_balances', 'goals', 'goal_moves'];

  static Future<String> exportJson() async {
    final db = AppDb.instance.db;
    final data = <String, Object?>{};
    for (final t in tables) {
      data[t] = await db.query(t);
    }
    return jsonEncode({'app': 'tabs', 'version': AppDb.version, 'exportedAt': DateTime.now().toIso8601String(), 'tables': data});
  }

  /// Replaces all data with the backup's. Throws [FormatException] if invalid.
  static Future<void> importJson(String json) async {
    final decoded = jsonDecode(json);
    if (decoded is! Map || decoded['app'] != 'tabs' || decoded['tables'] is! Map) {
      throw const FormatException('Not a Tabs backup');
    }
    final t = decoded['tables'] as Map;
    final db = AppDb.instance.db;
    await db.execute('PRAGMA foreign_keys = OFF');
    try {
      await db.transaction((tx) async {
        for (final name in tables.reversed) {
          await tx.delete(name);
        }
        for (final name in tables) {
          final rows = t[name];
          if (rows is! List) continue;
          for (final r in rows) {
            if (r is Map) {
              await tx.insert(name, Map<String, Object?>.from(r), conflictAlgorithm: ConflictAlgorithm.replace);
            }
          }
        }
      });
    } finally {
      await db.execute('PRAGMA foreign_keys = ON');
    }
    Repo.i.notifyChanged();
  }
}
