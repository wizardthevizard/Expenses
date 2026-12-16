import 'package:flutter/material.dart';

import '../core/money.dart';
import '../data/backup.dart';
import '../data/csv_export.dart';
import '../data/models.dart';
import '../data/native.dart';
import '../data/reminders.dart';
import '../data/repo.dart';
import '../sms/sms_ingest.dart';
import '../ui/tokens.dart';
import '../ui/widgets.dart';
import 'balance.dart';
import 'categories.dart';
import 'goals.dart';
import 'ignored_sms.dart';
import 'recurring.dart';
import 'person_edit.dart';
import 'sms_setup.dart';

class _SD {
  final String name;
  final String upi;
  final int budget;
  final bool lock;
  final bool sms;
  final bool notify;
  final bool reminders;
  final List<Account> accounts;
  final List<Rule> rules;
  final Map<int, Category> cats;
  final Map<int, Person> people;
  final List<Person> recoverRules;
  const _SD(this.name, this.upi, this.budget, this.lock, this.sms, this.notify, this.reminders, this.accounts, this.rules, this.cats, this.people,
      this.recoverRules);
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<_SD> _load() async {
    final r = Repo.i;
    final people = await r.people();
    return _SD(
      await r.getSetting('my_name') ?? '',
      await r.getSetting('my_upi') ?? '',
      await r.getInt('monthly_budget') ?? 0,
      await r.getBool('lock_enabled'),
      await r.getBool(SmsIngest.enabledKey) && await Native.hasSmsPermission(),
      await r.getBool('notify', fallback: true),
      await r.getBool(ReminderSync.remindersKey, fallback: true),
      await r.accounts(),
      await r.rules(),
      await r.categoriesById(),
      await r.peopleById(),
      people.where((p) => p.recoverFromId != null).toList(),
    );
  }

  Future<String?> _text(BuildContext context, String title, String initial,
      {String? hint, TextInputType type = TextInputType.text, bool obscure = false}) {
    final c = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: C.panel,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(R.card), side: const BorderSide(color: C.border)),
        title: Text(title, style: T.title),
        content: TextField(
          controller: c,
          autofocus: true,
          obscureText: obscure,
          keyboardType: type,
          style: T.body,
          decoration: fieldDecoration(title, hint: hint),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel', style: TextStyle(color: C.textSecondary))),
          TextButton(
            onPressed: () => Navigator.pop(d, c.text),
            child: const Text('Save', style: TextStyle(color: C.text, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  Future<void> _export(BuildContext context) async {
    final pw = await _text(context, 'Backup password', '', hint: 'At least 6 characters', obscure: true);
    if (pw == null) return;
    if (pw.length < 6) {
      if (context.mounted) toast(context, 'Use at least 6 characters');
      return;
    }
    final json = await Backup.exportJson();
    final now = DateTime.now();
    final name = 'tabs-${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}.tabsbackup';
    final ok = await Native.exportBackup(name, json, pw);
    if (ok) await Repo.i.setSetting(ReminderSync.lastBackupKey, '${DateTime.now().millisecondsSinceEpoch}');
    if (context.mounted) {
      toast(context, ok ? 'Backup saved. Keep the password safe: without it the file cannot be opened.' : 'Backup cancelled');
    }
  }

  Future<void> _import(BuildContext context) async {
    final sure = await confirm(context, 'Restore a backup?', 'This replaces everything in Tabs with the backup.', yes: 'Choose file');
    if (!sure || !context.mounted) return;
    final pw = await _text(context, 'Backup password', '', obscure: true);
    if (pw == null) return;
    try {
      final json = await Native.importBackup(pw);
      if (json == null) return;
      await Backup.importJson(json);
      if (context.mounted) toast(context, 'Backup restored');
    } catch (e) {
      if (context.mounted) toast(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.ground,
      body: SafeArea(
        child: Column(children: [
          const ScreenHeader('Settings'),
          Expanded(
            child: Live<_SD>(
              load: _load,
              builder: (context, d) => ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                children: [
                  const SectionHeader('You'),
                  RowsCard(children: [
                    _Item(
                      icon: Icons.person_outline,
                      title: 'Name',
                      value: d.name.isEmpty ? 'Not set' : d.name,
                      onTap: () async {
                        final v = await _text(context, 'Your name', d.name);
                        if (v == null) return;
                        await Repo.i.setSetting('my_name', v.trim());
                        final me = (await Repo.i.people(includeMe: true)).where((p) => p.isMe).toList();
                        if (me.isNotEmpty && v.trim().isNotEmpty) await Repo.i.savePerson(me.first.copyWith(name: v.trim()));
                      },
                    ),
                    _Item(
                      icon: Icons.qr_code_2,
                      title: 'Your UPI ID',
                      value: d.upi.isEmpty ? 'Not set · used in reminders' : d.upi,
                      onTap: () async {
                        final v = await _text(context, 'Your UPI ID', d.upi, hint: 'you@okaxis', type: TextInputType.emailAddress);
                        if (v != null) await Repo.i.setSetting('my_upi', v.trim().toLowerCase());
                      },
                    ),
                    _Item(
                      icon: Icons.account_balance_wallet_outlined,
                      title: 'Balance, accounts & cash',
                      value: 'Starting balance, bank check, cash in hand',
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BalanceScreen())),
                    ),
                    _Item(
                      icon: Icons.flag_outlined,
                      title: 'Savings goals',
                      value: 'Put money aside for something',
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GoalsScreen())),
                    ),
                    _Item(
                      icon: Icons.savings_outlined,
                      title: 'Monthly budget',
                      value: d.budget == 0 ? 'Not set' : inr(d.budget),
                      onTap: () async {
                        final v = await _text(context, 'Monthly budget (₹)', d.budget == 0 ? '' : '${d.budget ~/ 100}',
                            type: TextInputType.number);
                        if (v == null) return;
                        final p = parsePaise(v);
                        await Repo.i.setSetting('monthly_budget', p == null || p <= 0 ? null : '$p');
                      },
                    ),
                    _Item(
                      icon: Icons.event_repeat,
                      title: 'Repeating payments',
                      value: 'Rent, recharge, subscriptions',
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RecurringScreen())),
                    ),
                    _Item(
                      icon: Icons.category_outlined,
                      title: 'Categories & budgets',
                      value: 'Add categories, set a budget for each',
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CategoriesScreen())),
                    ),
                  ]),
                  const SectionHeader('Spending alerts'),
                  const _AlertsSection(),
                  const SectionHeader('SMS capture'),
                  ToggleRow(
                    icon: Icons.mail_outline,
                    label: 'Auto-capture SMS',
                    value: d.sms,
                    onChanged: (v) async {
                      if (v) {
                        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SmsSetupScreen()));
                      } else {
                        await Repo.i.setBool(SmsIngest.enabledKey, false);
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  ToggleRow(
                    icon: Icons.notifications_none,
                    label: 'Notify me about new payments',
                    value: d.notify,
                    onChanged: (v) async {
                      await Repo.i.setBool('notify', v);
                      await Native.setNotify(v);
                      if (v) await Native.requestNotificationPermission();
                    },
                  ),
                  const SizedBox(height: 8),
                  RowsCard(children: [
                    _Item(
                      icon: Icons.block,
                      title: 'Ignored SMS',
                      value: 'Bring back a payment you ignored by mistake',
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const IgnoredSmsScreen())),
                    ),
                    _Item(
                      icon: Icons.history,
                      title: 'Re-scan last 90 days',
                      value: 'Finds payments that were missed',
                      onTap: () async {
                        final n = await SmsIngest.scan(since: DateTime.now().subtract(const Duration(days: 90)));
                        if (context.mounted) toast(context, n == 0 ? 'Nothing new found' : 'Found $n new payments');
                      },
                    ),
                  ]),
                  const SectionHeader('Accounts'),
                  RowsCard(children: [
                    for (final a in d.accounts)
                      _Item(
                        icon: a.type == 'cash' ? Icons.payments_outlined : Icons.account_balance_outlined,
                        title: a.name,
                        value: a.last4 == null ? a.type : 'Digits ${a.last4!.replaceAll(',', ' · ')}',
                        onTap: () => _editAccount(context, a),
                      ),
                    _Item(icon: Icons.add, title: 'Add account', value: 'Bank, card or wallet', onTap: () => _editAccount(context, null)),
                  ]),
                  const SectionHeader('Recover rules'),
                  RowsCard(children: [
                    if (d.recoverRules.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child: Text('Open a person (e.g. your brother) → Edit → "Recover from" to set who pays back for them.',
                            style: T.label),
                      ),
                    for (final p in d.recoverRules)
                      _Item(
                        icon: Icons.undo,
                        title: 'For ${p.name} → ${d.people[p.recoverFromId]?.name ?? '?'}',
                        value: 'Bought for ${p.name}, recovered from ${d.people[p.recoverFromId]?.name ?? '?'}',
                        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PersonEditScreen(person: p))),
                      ),
                  ]),
                  const SectionHeader('Learned from SMS'),
                  RowsCard(children: [
                    if (d.rules.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child: Text('When you review an SMS payment and keep "Remember" on, it shows up here.', style: T.label),
                      ),
                    for (final r in d.rules)
                      _Item(
                        icon: r.autoConfirm ? Icons.bolt_outlined : Icons.auto_fix_high_outlined,
                        title: r.matchValue,
                        value: [
                          if (r.kind != null) TxnKind.label(r.kind!),
                          if (d.cats[r.categoryId] != null) d.cats[r.categoryId]!.name,
                          if (d.people[r.personId] != null) d.people[r.personId]!.name,
                          if (d.people[r.forPersonId] != null) 'for ${d.people[r.forPersonId]!.name}',
                          if (r.autoConfirm) 'auto',
                          '${r.hits}×',
                        ].join(' · '),
                        trailing: IconButton(
                          tooltip: 'Delete rule',
                          icon: const Icon(Icons.close, size: 18, color: C.muted),
                          onPressed: () => Repo.i.deleteRule(r.id!),
                        ),
                      ),
                  ]),
                  const SectionHeader('Privacy & backup'),
                  ToggleRow(
                    icon: Icons.lock_outline,
                    label: 'App lock',
                    sub: 'Uses your phone PIN or fingerprint',
                    value: d.lock,
                    onChanged: (v) async {
                      if (v && !await Native.deviceSecure()) {
                        if (context.mounted) toast(context, 'Set a screen lock on your phone first');
                        return;
                      }
                      if (v && !await Native.authenticate()) return;
                      await Repo.i.setBool('lock_enabled', v);
                    },
                  ),
                  const SizedBox(height: 8),
                  ToggleRow(
                    icon: Icons.alarm,
                    label: 'Reminders',
                    sub: 'Dues, EMIs and a weekly backup nudge',
                    value: d.reminders,
                    onChanged: (v) async {
                      await Repo.i.setBool(ReminderSync.remindersKey, v);
                      if (v) await Native.requestNotificationPermission();
                      await ReminderSync.sync();
                    },
                  ),
                  const SizedBox(height: 8),
                  RowsCard(children: [
                    const _Item(
                      icon: Icons.verified_user_outlined,
                      title: 'Automatic Google backup',
                      value: 'On. Android backs Tabs up to your Google account, encrypted with your screen lock (Android 9+). '
                          'Check under phone Settings → Google → Backup.',
                    ),
                    _Item(
                      icon: Icons.cloud_upload_outlined,
                      title: 'Back up',
                      value: 'Encrypted file → Drive, Downloads…',
                      onTap: () => _export(context),
                    ),
                    _Item(icon: Icons.restore, title: 'Restore', value: 'From a .tabsbackup file', onTap: () => _import(context)),
                    _Item(
                      icon: Icons.table_chart_outlined,
                      title: 'Export to CSV',
                      value: 'All entries, opens in Excel or Google Sheets',
                      onTap: () async {
                        final ok = await CsvExport.save();
                        if (context.mounted) toast(context, ok ? 'CSV saved' : 'Export cancelled');
                      },
                    ),
                  ]),
                  const SizedBox(height: 24),
                  const Center(child: Text('Tabs 0.1 · data stays on this phone', style: T.small)),
                ],
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Future<void> _editAccount(BuildContext context, Account? a) async {
    final name = TextEditingController(text: a?.name ?? '');
    final last4 = TextEditingController(text: a?.last4 ?? '');
    var type = a?.type ?? 'bank';
    final saved = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(
        builder: (c, setSt) => Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(c).viewInsets.bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a == null ? 'New account' : 'Edit account', style: T.title),
            const SizedBox(height: 14),
            ChoiceChips<String>(
              options: const ['bank', 'card', 'wallet', 'cash'],
              selected: type,
              label: (v) => v[0].toUpperCase() + v.substring(1),
              onSelected: (v) => setSt(() => type = v),
            ),
            const SizedBox(height: 12),
            TextField(controller: name, style: T.body, decoration: fieldDecoration('Name', hint: 'HDFC Savings')),
            const SizedBox(height: 10),
            TextField(
              controller: last4,
              style: T.body,
              keyboardType: TextInputType.text,
              decoration: fieldDecoration('Account digits seen in SMS', hint: '1234, 5010'),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 6, 4, 8),
              child: Text('Some bank SMS show the first 4 digits, others the last 4. Add both, separated by commas.', style: T.small),
            ),
            if (a != null && a.type != 'cash') ...[
              PillButton(
                label: 'Merge into another account',
                primary: false,
                height: 44,
                icon: Icons.merge_type,
                onTap: () => Navigator.pop(c, 'merge'),
              ),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 6),
            Row(children: [
              if (a != null && a.type != 'cash') ...[
                Expanded(
                  child: PillButton(
                    label: 'Remove',
                    primary: false,
                    onTap: () async {
                      await Repo.i.archiveAccount(a.id!);
                      if (c.mounted) Navigator.pop(c, 'removed');
                    },
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(child: PillButton(label: 'Save', onTap: () => Navigator.pop(c, 'save'))),
            ]),
          ]),
        ),
      ),
    );
    if (saved == 'merge' && a != null) {
      if (!context.mounted) return;
      final others = (await Repo.i.accounts()).where((x) => x.id != a.id).toList();
      if (!context.mounted || others.isEmpty) return;
      final target = await showModalBottomSheet<Account>(
        context: context,
        builder: (c) => ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 12), child: Text('Merge "${a.name}" into…', style: T.title)),
            for (final o in others)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                leading: const CategoryBadge(Icons.account_balance_outlined, size: 40),
                title: Text(o.name, style: T.body),
                subtitle: o.last4 == null ? null : Text('Digits ${o.last4}', style: T.small),
                onTap: () => Navigator.pop(c, o),
              ),
          ],
        ),
      );
      if (target == null || !context.mounted) return;
      final n = await Repo.i.accountTxnCount(a.id!);
      if (!context.mounted) return;
      final ok = await confirm(context, 'Merge into ${target.name}?',
          '$n entr${n == 1 ? 'y moves' : 'ies move'} to ${target.name}, and ${a.name} is removed. Future SMS with either set of digits go to ${target.name}.',
          yes: 'Merge');
      if (ok) await Repo.i.mergeAccounts(a.id!, target.id!);
      return;
    }
    if (saved == 'save' && name.text.trim().isNotEmpty) {
      await Repo.i.saveAccount(Account(
        id: a?.id,
        name: name.text.trim(),
        type: type,
        last4: last4.text.trim().isEmpty
            ? null
            : last4.text.split(RegExp(r'[,\s]+')).map((x) => x.replaceAll(RegExp(r'[^0-9]'), '')).where((x) => x.length >= 3).join(','),
        openingBalance: a?.openingBalance ?? 0,
      ));
    }
  }
}

class _Item extends StatelessWidget {
  final IconData icon;
  final String title;
  final String value;
  final VoidCallback? onTap;
  final Widget? trailing;
  const _Item({required this.icon, required this.title, required this.value, this.onTap, this.trailing});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(children: [
            Icon(icon, size: 20, color: C.textSecondary),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: T.body, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(value, style: T.small, maxLines: 2, overflow: TextOverflow.ellipsis),
              ]),
            ),
            trailing ?? (onTap != null ? const Icon(Icons.chevron_right, color: C.muted, size: 20) : const SizedBox()),
          ]),
        ),
      );
}

class _AlertsSection extends StatelessWidget {
  const _AlertsSection();

  @override
  Widget build(BuildContext context) {
    return Live<(int, int, bool)>(
      load: () async => (
        await Repo.i.getInt(ReminderSync.dailyLimitKey) ?? 0,
        await Repo.i.getInt(ReminderSync.bigPaymentKey) ?? 0,
        await Repo.i.getBool(ReminderSync.budgetAlertsKey, fallback: true),
      ),
      builder: (context, d) => Column(children: [
        RowsCard(children: [
          _Item(
            icon: Icons.today_outlined,
            title: 'Daily limit',
            value: d.$1 == 0 ? 'Off' : 'Tell me when I spend over ${inr(d.$1)} in a day',
            onTap: () async {
              final v = await askAmount(context, 'Daily limit',
                  help: "You'll get a notification the first time a day's spending goes over this.",
                  initial: d.$1, label: 'Limit', allowOff: true);
              if (v == null) return;
              await Repo.i.setSetting(ReminderSync.dailyLimitKey, v <= 0 ? null : '$v');
              if (v > 0) await Native.requestNotificationPermission();
            },
          ),
          _Item(
            icon: Icons.priority_high,
            title: 'Big payments',
            value: d.$2 == 0 ? 'Off' : 'Tell me about any payment of ${inr(d.$2)} or more',
            onTap: () async {
              final v = await askAmount(context, 'Big payment alert',
                  help: 'Get a notification as soon as a bank SMS shows a payment this big or bigger.',
                  initial: d.$2, label: 'Alert from', allowOff: true);
              if (v == null) return;
              await Repo.i.setSetting(ReminderSync.bigPaymentKey, v <= 0 ? null : '$v');
              if (v > 0) await Native.requestNotificationPermission();
            },
          ),
        ]),
        const SizedBox(height: 8),
        ToggleRow(
          icon: Icons.savings_outlined,
          label: 'Budget alerts',
          sub: 'At 80% and 100% of your monthly and category budgets',
          value: d.$3,
          onChanged: (v) => Repo.i.setBool(ReminderSync.budgetAlertsKey, v),
        ),
      ]),
    );
  }
}
