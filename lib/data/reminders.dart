import 'dart:async';
import 'dart:convert';

import '../core/dates.dart';
import '../core/money.dart';
import '../domain/loans.dart';
import 'native.dart';
import 'repo.dart';

/// Builds the list of local reminders (dues, EMIs, weekly backup) and hands it
/// to Android, which shows them even when the app is closed.
class ReminderSync {
  ReminderSync._();
  static Timer? _debounce;

  static const remindersKey = 'reminders_enabled';
  static const lastBackupKey = 'last_backup';

  /// Call after data changes; coalesces bursts of writes.
  static void schedule() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), () => unawaited(sync()));
  }

  static DateTime _at(DateTime day, int hour) => DateTime(day.year, day.month, day.day, hour);

  static Future<void> sync() async {
    final r = Repo.i;
    // Home-screen widget: this month's spend.
    final now = DateTime.now();
    final spent = await r.spendBetween(monthStart(now), nextMonthStart(now));
    await Native.updateWidget(inr(spent), 'Spent in ${monthsLong[now.month - 1]}');

    final items = <Map<String, Object>>[];
    if (!await r.getBool(remindersKey, fallback: true)) {
      await Native.setReminders('[]');
      return;
    }
    final people = await r.peopleById();

    // Dues with a due date: remind on the morning it's due.
    for (final d in await r.dues()) {
      final due = d.dueDate;
      if (due == null) continue;
      final name = people[d.personId]?.name ?? 'Someone';
      final when = _at(due, 9);
      items.add({
        'id': 'due:${d.id}:${due.millisecondsSinceEpoch}',
        'title': d.theyOweMe ? '$name owes you ${inr(d.outstanding)}' : 'You owe $name ${inr(d.outstanding)}',
        'text': d.theyOweMe
            ? 'Due ${dayMonth(due)}. Open Tabs to send a reminder with your UPI link.'
            : 'Due ${dayMonth(due)}. Settle up in Tabs once you have paid.',
        'at': when.millisecondsSinceEpoch,
      });
    }

    // Next EMI of each running loan: the morning before.
    for (final s in await allLoanStatus()) {
      final n = s.next;
      if (s.loan.closed || n == null) continue;
      final taken = s.loan.direction == 'taken';
      items.add({
        'id': 'emi:${s.loan.id}:${n.seq}',
        'title': taken ? '${s.loan.name}: EMI ${inr(n.emi)} tomorrow' : '${s.loan.name}: ${inr(n.emi)} due to you tomorrow',
        'text': 'Instalment ${n.seq} of ${s.plan.length}, due ${dayMonth(n.due)}.',
        'at': _at(n.due.subtract(const Duration(days: 1)), 9).millisecondsSinceEpoch,
      });
    }

    // Weekly backup nudge.
    final last = await r.getInt(lastBackupKey);
    final base = last != null ? DateTime.fromMillisecondsSinceEpoch(last) : DateTime.now();
    final nextBackup = _at(base.add(const Duration(days: 7)), 20);
    items.add({
      'id': 'backup:${dayStart(nextBackup).millisecondsSinceEpoch}',
      'title': 'Back up Tabs',
      'text': 'It has been a week. Settings → Back up saves an encrypted copy to Drive or anywhere you like.',
      'at': nextBackup.millisecondsSinceEpoch,
    });

    await Native.setReminders(jsonEncode(items));
  }
}
