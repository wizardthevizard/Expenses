import 'dart:async';
import 'dart:convert';

import '../core/dates.dart';
import '../core/money.dart';
import '../domain/loans.dart';
import 'models.dart';
import 'native.dart';
import 'repo.dart';

/// Builds the list of local reminders (dues, EMIs, weekly backup) and hands it
/// to Android, which shows them even when the app is closed.
class ReminderSync {
  ReminderSync._();
  static Timer? _debounce;

  static const remindersKey = 'reminders_enabled';
  static const lastBackupKey = 'last_backup';
  static const dailyLimitKey = 'alert_daily';
  static const bigPaymentKey = 'alert_big';
  static const budgetAlertsKey = 'alert_budget';

  /// Notifies once when this month's spending passes 80% and 100% of the
  /// overall budget or a category budget.
  static Future<void> _budgetAlerts(int spent) async {
    final r = Repo.i;
    if (!await r.getBool(budgetAlertsKey, fallback: true)) return;
    final now = DateTime.now();
    final ym = '${now.year}${now.month.toString().padLeft(2, '0')}';
    final daysLeft = daysInMonth(now) - now.day;
    final month = monthsLong[now.month - 1];

    Future<void> check(String key, int notifId, String name, int used, int budget) async {
      if (budget <= 0) return;
      for (final pct in const [100, 80]) {
        if (used * 100 < budget * pct) continue;
        final k = 'alerted_${key}_${ym}_$pct';
        if (await r.getBool(k)) return;
        await r.setBool(k, true);
        if (pct == 100) await r.setBool('alerted_${key}_${ym}_80', true);
        await Native.notify(
          notifId,
          pct == 100 ? '$name budget crossed' : '80% of your $name budget used',
          pct == 100
              ? '${inr(used)} spent against ${inr(budget)} in $month.'
              : '${inr(used)} of ${inr(budget)} spent. ${inr(budget - used)} left for $daysLeft days.',
        );
        return;
      }
    }

    await check('all', 9200, 'Monthly', spent, await r.getInt('monthly_budget') ?? 0);
    final budgets = await r.categoryBudgets();
    if (budgets.isEmpty) return;
    final cats = await r.categoriesById();
    final totals = {for (final t in await r.spendByCategory(monthStart(now), nextMonthStart(now))) t.categoryId: t.total};
    for (final e in budgets.entries) {
      await check('cat${e.key}', 9300 + e.key % 500, cats[e.key]?.name ?? 'Category', totals[e.key] ?? 0, e.value);
    }
  }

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

    // Spending alerts: limits + today's spend for the SMS receiver to check.
    final day = '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    await Native.syncAlerts(
      daily: await r.getInt(dailyLimitKey) ?? 0,
      big: await r.getInt(bigPaymentKey) ?? 0,
      day: day,
      spent: await r.spentToday(),
    );
    await _budgetAlerts(spent);

    // Buttons on payment notifications: the two categories used most.
    String cats(List<Category> l) => jsonEncode([for (final c in l) {'id': c.id, 'name': c.name}]);
    await Native.setQuickCats(cats(await r.topCategories('expense')), cats(await r.topCategories('income')));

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

    // Monthly recap on the morning of the 1st.
    if (now.day == 1) {
      final prev = DateTime(now.year, now.month - 1);
      items.add({
        'id': 'recap:${prev.year}${prev.month}',
        'title': 'Your ${monthsLong[prev.month - 1]} recap is ready',
        'text': 'See what you spent, where it went and what you saved.',
        'at': DateTime(now.year, now.month, 1, 9).millisecondsSinceEpoch,
        'open': 'recap',
      });
    }
    final recapAt = DateTime(now.year, now.month + 1, 1, 9);
    items.add({
      'id': 'recap:${now.year}${now.month}',
      'title': 'Your ${monthsLong[now.month - 1]} recap is ready',
      'text': 'See what you spent, where it went and what you saved.',
      'at': recapAt.millisecondsSinceEpoch,
      'open': 'recap',
    });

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
