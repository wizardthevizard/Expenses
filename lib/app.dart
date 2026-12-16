import 'dart:async';

import 'package:flutter/material.dart';

import 'data/native.dart';
import 'data/recurring_runner.dart';
import 'data/reminders.dart';
import 'data/repo.dart';
import 'screens/add_txn.dart';
import 'screens/balance.dart';
import 'screens/recap.dart';
import 'screens/dues.dart';
import 'screens/home.dart';
import 'screens/insights.dart';
import 'screens/lock.dart';
import 'screens/onboarding.dart';
import 'screens/people.dart';
import 'screens/review.dart';
import 'sms/sms_ingest.dart';
import 'ui/tokens.dart';

final navigatorKey = GlobalKey<NavigatorState>();

class TabsApp extends StatefulWidget {
  const TabsApp({super.key});

  @override
  State<TabsApp> createState() => _TabsAppState();
}

class _TabsAppState extends State<TabsApp> with WidgetsBindingObserver {
  bool? _onboarded;
  bool _lockEnabled = false;
  bool _locked = false;
  DateTime? _pausedAt;
  final _subs = <StreamSubscription<void>>[];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _subs.add(Native.smsArrived.stream.listen((_) {
      // Give the SMS provider a moment to store the message.
      Future.delayed(const Duration(seconds: 2), () => SmsIngest.scan());
    }));
    _subs.add(Native.openReview.stream.listen((_) => _openReview()));
    _subs.add(Native.openAdd.stream.listen((_) => _openAdd()));
    _subs.add(Native.openTarget.stream.listen(_openTarget));
    Repo.i.changes.addListener(ReminderSync.schedule);
    _start();
  }

  Future<void> _start() async {
    final onboarded = await Repo.i.getBool('onboarded');
    final lock = await Repo.i.getBool('lock_enabled');
    setState(() {
      _onboarded = onboarded;
      _lockEnabled = lock;
      _locked = lock;
    });
    if (onboarded) {
      unawaited(SmsIngest.reparseStoredMandates()
          .then((_) => Repo.i.pruneIgnoredSms())
          .then((_) => SmsIngest.scan())
          .then((_) => SmsIngest.linkPendingSubscriptions())
          .then((_) => SmsIngest.backfillReadings()));
      unawaited(RecurringRunner.run());
      unawaited(ReminderSync.sync());
      if (await Native.launchedForReview()) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _openReview());
      } else if (await Native.launchedForAdd()) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _openAdd());
      } else {
        final target = await Native.launchedTarget();
        if (target != null) WidgetsBinding.instance.addPostFrameCallback((_) => _openTarget(target));
      }
    }
  }

  void _openReview() {
    final nav = navigatorKey.currentState;
    if (nav == null) return;
    nav.push(MaterialPageRoute(builder: (_) => const ReviewScreen()));
  }

  void _openTarget(String target) {
    final nav = navigatorKey.currentState;
    if (nav == null || _onboarded != true) return;
    if (target == 'recap') {
      final now = DateTime.now();
      nav.push(MaterialPageRoute(builder: (_) => RecapScreen(month: DateTime(now.year, now.month - 1))));
    } else if (target == 'balance') {
      nav.push(MaterialPageRoute(builder: (_) => const BalanceScreen()));
    }
  }

  void _openAdd() {
    final nav = navigatorKey.currentState;
    if (nav == null || _onboarded != true) return;
    nav.push(MaterialPageRoute(builder: (_) => const AddTxnScreen()));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (Native.authInProgress) return; // the unlock prompt itself pauses/resumes the app
    if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      unawaited(_onResume());
    }
  }

  Future<void> _onResume() async {
    _lockEnabled = await Repo.i.getBool('lock_enabled');
    final away = _pausedAt == null ? Duration.zero : DateTime.now().difference(_pausedAt!);
    if (_lockEnabled && away > const Duration(seconds: 30) && !_locked) {
      setState(() => _locked = true);
    }
    if (_onboarded == true) {
      unawaited(SmsIngest.scan());
      unawaited(RecurringRunner.run());
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    Repo.i.changes.removeListener(ReminderSync.schedule);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget home;
    if (_onboarded == null) {
      home = const Scaffold(backgroundColor: C.ground);
    } else if (_onboarded == false) {
      home = OnboardingScreen(onDone: () {
        setState(() => _onboarded = true);
        unawaited(SmsIngest.scan());
      });
    } else {
      home = const Shell();
    }
    return MaterialApp(
      title: 'Tabs',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      theme: buildTheme(),
      darkTheme: buildTheme(),
      themeMode: ThemeMode.dark,
      home: home,
      builder: (context, child) => Stack(fit: StackFit.expand, children: [
        if (child != null) child,
        if (_locked)
          LockScreen(onUnlocked: () => setState(() {
                _locked = false;
                _pausedAt = null;
              })),
      ]),
    );
  }
}

/// Bottom-nav shell: Home · People · [+] · Dues · Insights.
class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;

  void _go(int i) => setState(() => _tab = i);

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(onOpenTab: _go),
      const PeopleScreen(),
      const DuesScreen(),
      const InsightsScreen(),
    ];
    return PopScope(
      // Back on People / Dues / Insights goes to Home first instead of closing the app.
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _tab != 0) setState(() => _tab = 0);
      },
      child: Scaffold(
      backgroundColor: C.ground,
      body: SafeArea(bottom: false, child: IndexedStack(index: _tab, children: pages)),
      extendBody: true,
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Container(
            height: 64,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: C.tile,
              borderRadius: BorderRadius.circular(32),
              border: Border.all(color: const Color(0xFF262626)),
            ),
            child: Row(children: [
              _NavItem(label: 'Home', icon: Icons.home_outlined, selected: _tab == 0, onTap: () => _go(0)),
              _NavItem(label: 'People', icon: Icons.people_outline, selected: _tab == 1, onTap: () => _go(1)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Tooltip(
                  message: 'Add entry',
                  child: Container(
                    width: 52,
                    height: 52,
                    decoration: const BoxDecoration(shape: BoxShape.circle, gradient: whiteGradient),
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AddTxnScreen())),
                        child: const Icon(Icons.add, color: Colors.black, size: 26),
                      ),
                    ),
                  ),
                ),
              ),
              _NavItem(label: 'Dues', icon: Icons.swap_horiz, selected: _tab == 2, onTap: () => _go(2)),
              _NavItem(label: 'Insights', icon: Icons.bar_chart, selected: _tab == 3, onTap: () => _go(3)),
            ]),
          ),
        ),
      ),
    ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  const _NavItem({required this.label, required this.icon, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) => Expanded(
        child: Semantics(
          selected: selected,
          button: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: onTap,
            child: SizedBox(
              height: 56,
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(icon, size: 22, color: selected ? C.text : C.muted),
                const SizedBox(height: 2),
                Text(label,
                    style: TextStyle(
                      fontFamily: T.family,
                      fontSize: 11,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: selected ? C.text : C.muted,
                    )),
              ]),
            ),
          ),
        ),
      );
}
