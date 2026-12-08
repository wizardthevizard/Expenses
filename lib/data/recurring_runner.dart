import '../core/dates.dart';
import 'models.dart';
import 'repo.dart';

/// Creates entries for repeating payments that have come due.
class RecurringRunner {
  RecurringRunner._();
  static bool _running = false;

  static DateTime advance(DateTime d, String every) => switch (every) {
        'weekly' => d.add(const Duration(days: 7)),
        'yearly' => addMonths(d, 12),
        _ => addMonths(d, 1),
      };

  /// Returns how many entries were created.
  static Future<int> run() async {
    if (_running) return 0;
    _running = true;
    var created = 0;
    try {
      final now = DateTime.now();
      for (final r in await Repo.i.recurring()) {
        if (!r.active || r.trackOnly || r.nextAt.isAfter(now)) continue;
        var next = r.nextAt;
        var guard = 0;
        while (!next.isAfter(now) && guard < 24) {
          await Repo.i.addTxn(Txn(
            kind: r.kind,
            amount: r.amount,
            at: next,
            accountId: r.accountId,
            categoryId: r.categoryId,
            forPersonId: r.forPersonId,
            recoverFromId: r.recoverFromId,
            note: r.name,
            status: r.autoAdd ? 'confirmed' : 'draft',
            source: 'recurring',
          ));
          created++;
          guard++;
          next = advance(next, r.every);
        }
        await Repo.i.saveRecurring(Recurring(
          id: r.id,
          name: r.name,
          kind: r.kind,
          amount: r.amount,
          categoryId: r.categoryId,
          accountId: r.accountId,
          forPersonId: r.forPersonId,
          recoverFromId: r.recoverFromId,
          every: r.every,
          nextAt: next,
          autoAdd: r.autoAdd,
          active: r.active,
        ));
      }
    } finally {
      _running = false;
    }
    return created;
  }
}
