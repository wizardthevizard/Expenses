import 'package:flutter/material.dart';

import '../core/money.dart';
import '../data/repo.dart';
import '../ui/tokens.dart';
import '../ui/widgets.dart';
import 'sms_setup.dart';

/// First-run: name, UPI ID and budget, then SMS setup.
class OnboardingScreen extends StatefulWidget {
  final VoidCallback onDone;
  const OnboardingScreen({super.key, required this.onDone});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int _page = 0;
  final _name = TextEditingController();
  final _upi = TextEditingController();
  final _budget = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _upi.dispose();
    _budget.dispose();
    super.dispose();
  }

  Future<void> _next() async {
    final r = Repo.i;
    final name = _name.text.trim();
    if (name.isNotEmpty) {
      await r.setSetting('my_name', name);
      final me = (await r.people(includeMe: true)).where((p) => p.isMe).toList();
      if (me.isNotEmpty) await r.savePerson(me.first.copyWith(name: name));
    }
    if (_upi.text.trim().contains('@')) await r.setSetting('my_upi', _upi.text.trim().toLowerCase());
    final b = parsePaise(_budget.text);
    if (b != null && b > 0) await r.setSetting('monthly_budget', '$b');
    setState(() => _page = 1);
  }

  Future<void> _finish() async {
    await Repo.i.setBool('onboarded', true);
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.ground,
      body: SafeArea(
        child: _page == 0
            ? ListView(
                padding: const EdgeInsets.fromLTRB(20, 40, 20, 24),
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: const BoxDecoration(shape: BoxShape.circle, gradient: whiteGradient),
                    child: const Icon(Icons.currency_rupee, color: Colors.black, size: 30),
                  ),
                  const SizedBox(height: 24),
                  Text('Keep tabs on\nyour money.', style: T.display(44)),
                  const SizedBox(height: 12),
                  Text(
                    'Expenses from SMS, money friends owe you, things Dad pays back, and loans. Private and on your phone.',
                    style: T.body.copyWith(color: C.textSecondary, height: 1.4),
                  ),
                  const SizedBox(height: 28),
                  TextField(controller: _name, style: T.body, textCapitalization: TextCapitalization.words, decoration: fieldDecoration('Your name')),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _upi,
                    style: T.body,
                    keyboardType: TextInputType.emailAddress,
                    decoration: fieldDecoration('Your UPI ID (optional)', hint: 'you@okaxis'),
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(4, 6, 4, 0),
                    child: Text('Added to reminders so people can pay you back in one tap.', style: T.small),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _budget,
                    style: T.body,
                    keyboardType: TextInputType.number,
                    decoration: fieldDecoration('Monthly budget (optional)', prefix: '₹ ', hint: '25000'),
                  ),
                  const SizedBox(height: 28),
                  PillButton(label: 'Continue', icon: Icons.arrow_forward, onTap: _next),
                ],
              )
            : Column(children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 20, 20, 8),
                  child: Align(alignment: Alignment.centerLeft, child: Text('Almost done', style: T.title)),
                ),
                Expanded(child: SmsSetupScreen(embedded: true, onFinished: _finish)),
              ]),
      ),
    );
  }
}
