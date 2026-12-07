import '../core/dates.dart';
import 'models.dart';
import 'native.dart';
import 'repo.dart';

/// Exports entries as CSV (opens in Excel / Google Sheets).
class CsvExport {
  static String _cell(Object? v) {
    final s = v?.toString() ?? '';
    if (s.contains(',') || s.contains('"') || s.contains('\n')) return '"${s.replaceAll('"', '""')}"';
    return s;
  }

  static Future<String> build({DateTime? from, DateTime? to}) async {
    final r = Repo.i;
    final txns = await r.allTxns(from: from, to: to);
    final people = await r.peopleById();
    final cats = await r.categoriesById();
    final accounts = {for (final a in await r.accounts()) a.id!: a};
    final b = StringBuffer()
      ..writeln('Date,Time,Type,Amount (₹),Direction,Category,Account,Person,For,Recover from,Note,Merchant / UPI,Tags,Source');
    for (final t in txns) {
      final out = TxnKind.isOut(t.kind);
      b.writeln([
        '${t.at.year}-${two(t.at.month)}-${two(t.at.day)}',
        '${two(t.at.hour)}:${two(t.at.minute)}',
        TxnKind.label(t.kind),
        (t.amount / 100).toStringAsFixed(2),
        out ? 'out' : 'in',
        cats[t.categoryId]?.name,
        accounts[t.accountId]?.name,
        people[t.personId]?.name,
        people[t.forPersonId]?.name,
        people[t.recoverFromId]?.name,
        t.note,
        t.counterparty,
        t.tags.join(' '),
        t.source,
      ].map(_cell).join(','));
    }
    return b.toString();
  }

  /// Asks where to save. Returns true if written.
  static Future<bool> save({DateTime? from, DateTime? to, String label = 'all'}) async {
    final csv = await build(from: from, to: to);
    return Native.saveFile('tabs-$label.csv', 'text/csv', '﻿$csv'); // BOM so Excel reads ₹ correctly
  }
}
