import 'package:flutter/material.dart';

import '../data/native.dart';
import '../data/repo.dart';
import '../sms/sms_ingest.dart';
import '../ui/tokens.dart';
import '../ui/widgets.dart';

/// Explains and turns on SMS capture. Pops with true when enabled.
class SmsSetupScreen extends StatefulWidget {
  final bool embedded;
  final VoidCallback? onFinished;
  const SmsSetupScreen({super.key, this.embedded = false, this.onFinished});

  @override
  State<SmsSetupScreen> createState() => _SmsSetupScreenState();
}

class _SmsSetupScreenState extends State<SmsSetupScreen> {
  bool _granted = false;
  bool _denied = false;
  bool _busy = false;
  int _days = 90;
  String? _result;

  @override
  void initState() {
    super.initState();
    Native.hasSmsPermission().then((v) {
      if (mounted) setState(() => _granted = v);
    });
  }

  Future<void> _ask() async {
    final ok = await Native.requestSmsPermission();
    if (!mounted) return;
    setState(() {
      _granted = ok;
      _denied = !ok;
    });
  }

  Future<void> _turnOn() async {
    setState(() => _busy = true);
    await Repo.i.setBool(SmsIngest.enabledKey, true);
    await Native.requestNotificationPermission();
    await Native.setNotify(true);
    final since = _days == 0 ? DateTime.now() : DateTime.now().subtract(Duration(days: _days));
    final n = await SmsIngest.scan(since: since);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _result = n == 0
          ? 'SMS capture is on. New bank SMS will appear in Review.'
          : 'Found $n payment${n == 1 ? '' : 's'}. They are waiting in Review for a quick check.';
    });
  }

  void _finish() {
    if (widget.onFinished != null) {
      widget.onFinished!();
    } else {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.mail_outline, color: C.text, size: 28),
            const SizedBox(height: 12),
            const Text('Log payments from bank SMS', style: T.title),
            const SizedBox(height: 8),
            Text(
              'Tabs reads SMS from banks (HDFC, SBI, ICICI, Axis, IDBI, Union Bank and others) to log UPI, card and '
              'bank payments. Everything stays on this phone: nothing is uploaded, and OTPs and personal messages are skipped.',
              style: T.body.copyWith(color: C.textSecondary, height: 1.4),
            ),
          ]),
        ),
        const SizedBox(height: 14),
        _Step(
          n: 1,
          done: _granted,
          title: 'Allow SMS access',
          child: _granted
              ? const Text('Allowed', style: T.label)
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  PillButton(label: 'Allow SMS access', height: 46, onTap: _ask),
                  if (_denied) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Android blocks SMS access for apps installed outside the Play Store until you allow it:\n'
                      '1. Tap "Open app settings" below\n'
                      '2. Tap ⋮ (top-right) → "Allow restricted settings" and confirm\n'
                      '3. Go to Permissions → SMS → Allow\n'
                      '4. Come back here and tap "Allow SMS access" again',
                      style: T.label.copyWith(height: 1.5),
                    ),
                    const SizedBox(height: 10),
                    PillButton(label: 'Open app settings', primary: false, height: 44, onTap: Native.openAppSettings),
                  ],
                ]),
        ),
        const SizedBox(height: 10),
        _Step(
          n: 2,
          done: _result != null,
          title: 'Import past payments',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ChoiceChips<int>(
              options: const [0, 30, 90, 180],
              selected: _days,
              label: (d) => d == 0 ? 'From now on' : d == 180 ? 'Last 6 months' : 'Last $d days',
              onSelected: (d) => setState(() => _days = d),
            ),
            const SizedBox(height: 12),
            if (_result == null)
              PillButton(
                label: _busy ? 'Reading SMS…' : 'Turn on',
                height: 46,
                onTap: !_granted || _busy ? null : _turnOn,
              )
            else
              Text(_result!, style: T.body),
          ]),
        ),
        const SizedBox(height: 20),
        if (_result != null || widget.embedded)
          PillButton(label: _result != null ? 'Done' : 'Skip for now', primary: _result != null, onTap: _finish),
      ],
    );
    if (widget.embedded) return body;
    return Scaffold(
      backgroundColor: C.ground,
      body: SafeArea(child: Column(children: [const ScreenHeader('SMS capture'), Expanded(child: body)])),
    );
  }
}

class _Step extends StatelessWidget {
  final int n;
  final bool done;
  final String title;
  final Widget child;
  const _Step({required this.n, required this.done, required this.title, required this.child});

  @override
  Widget build(BuildContext context) => Panel(
        radius: R.card,
        padding: const EdgeInsets.all(16),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: done ? C.white : C.raised,
              border: Border.all(color: done ? C.white : C.borderStrong),
            ),
            child: done
                ? const Icon(Icons.check, size: 16, color: Colors.black)
                : Text('$n', style: const TextStyle(fontFamily: T.family, color: C.text, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: T.bodyStrong.copyWith(fontSize: 16)),
              const SizedBox(height: 10),
              child,
            ]),
          ),
        ]),
      );
}
