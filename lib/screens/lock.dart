import 'package:flutter/material.dart';

import '../data/native.dart';
import '../ui/tokens.dart';

/// Full-screen lock shown over the app until the device lock is passed.
class LockScreen extends StatefulWidget {
  final VoidCallback onUnlocked;
  const LockScreen({super.key, required this.onUnlocked});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  Future<void> _unlock() async {
    if (_busy) return;
    setState(() => _busy = true);
    final ok = await Native.authenticate();
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) widget.onUnlocked();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: C.ground,
      child: SafeArea(
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(shape: BoxShape.circle, color: C.raised, border: Border.all(color: C.borderStrong)),
              child: const Icon(Icons.lock_outline, color: C.text, size: 34),
            ),
            const SizedBox(height: 20),
            const Text('Tabs is locked', style: T.title),
            const SizedBox(height: 6),
            const Text('Use your phone lock to continue', style: T.label),
            const SizedBox(height: 28),
            GestureDetector(
              onTap: _unlock,
              child: Container(
                height: 52,
                width: 200,
                alignment: Alignment.center,
                decoration: BoxDecoration(gradient: whiteGradient, borderRadius: BorderRadius.circular(R.pill)),
                child: Text(_busy ? 'Waiting…' : 'Unlock',
                    style: const TextStyle(fontFamily: T.family, fontSize: 16, fontWeight: FontWeight.w600, color: Colors.black)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
