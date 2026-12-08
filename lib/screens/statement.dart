import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../core/dates.dart';
import '../core/money.dart';
import '../data/models.dart';
import '../data/native.dart';
import '../data/repo.dart';
import '../ui/tokens.dart';
import '../ui/widgets.dart';

class _SD {
  final Person person;
  final List<Due> dues;
  final Map<int, Person> people;
  final String? myName;
  final String? myUpi;
  const _SD(this.person, this.dues, this.people, this.myName, this.myUpi);
  int get total => dues.fold(0, (a, d) => a + d.outstanding);
}

/// A shareable statement card ("Dad's tab") as an image or text.
class StatementScreen extends StatefulWidget {
  final int personId;
  const StatementScreen({super.key, required this.personId});

  @override
  State<StatementScreen> createState() => _StatementScreenState();
}

class _StatementScreenState extends State<StatementScreen> {
  final _card = GlobalKey();
  bool _busy = false;

  Future<_SD?> _load() async {
    final p = await Repo.i.person(widget.personId);
    if (p == null) return null;
    final dues = (await Repo.i.dues(personId: widget.personId)).where((d) => d.theyOweMe).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return _SD(p, dues, await Repo.i.peopleById(), await Repo.i.getSetting('my_name'), await Repo.i.getSetting('my_upi'));
  }

  String _text(_SD d) {
    final b = StringBuffer('Hi ${d.person.name}, here is the tab');
    if (d.dues.isNotEmpty) b.write(' since ${dayMonth(d.dues.first.createdAt)}');
    b.writeln(':');
    for (final x in d.dues) {
      final forP = d.people[x.forPersonId];
      b.writeln('• ${dayMonth(x.createdAt)} — ${_title(x)}${forP != null ? ' (for ${forP.name})' : ''}: ${inr(x.outstanding)}');
    }
    b.writeln('Total: ${inr(d.total)}');
    final link = _upiLink(d);
    if (link != null) b.writeln('Pay by UPI: $link');
    b.write('— sent from Tabs');
    return b.toString();
  }

  String? _upiLink(_SD d) {
    final upi = d.myUpi;
    if (upi == null || upi.isEmpty || d.total <= 0) return null;
    return 'upi://pay?pa=$upi&pn=${Uri.encodeComponent(d.myName ?? 'Me')}&am=${(d.total / 100).toStringAsFixed(2)}&cu=INR';
  }

  static String _title(Due x) => (x.title == null || x.title!.isEmpty)
      ? (x.reason == 'lent' ? 'Lent' : 'Paid')
      : x.title!;

  Future<void> _shareImage(_SD d) async {
    setState(() => _busy = true);
    try {
      final boundary = _card.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      final img = await boundary?.toImage(pixelRatio: 3);
      final data = await img?.toByteData(format: ui.ImageByteFormat.png);
      final ok = data != null &&
          await Native.shareImage(data.buffer.asUint8List(), 'tabs-${d.person.name.toLowerCase()}-${DateTime.now().millisecondsSinceEpoch}.png',
              text: _upiLink(d) == null ? '' : 'Pay by UPI: ${_upiLink(d)}');
      if (!ok) await Native.shareText(_text(d));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _whatsapp(_SD d) async {
    final phone = (d.person.phones.isEmpty ? '' : d.person.phones.first).replaceAll(RegExp(r'[^0-9]'), '');
    final text = _text(d);
    if (phone.length >= 10) {
      final full = phone.length == 10 ? '91$phone' : phone;
      if (await Native.openUrl('https://wa.me/$full?text=${Uri.encodeComponent(text)}')) return;
    }
    await Native.shareText(text);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.ground,
      body: SafeArea(
        child: Column(children: [
          const ScreenHeader('Statement'),
          Expanded(
            child: Live<_SD?>(
              load: _load,
              builder: (context, d) {
                if (d == null) return const EmptyNote('Person not found.');
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  children: [
                    RepaintBoundary(key: _card, child: _Card(d: d)),
                    const SizedBox(height: 16),
                    PillButton(label: _busy ? 'Preparing…' : 'Share as image', icon: Icons.image_outlined, onTap: _busy ? null : () => _shareImage(d)),
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(
                        child: PillButton(label: 'WhatsApp text', primary: false, height: 46, icon: Icons.chat_bubble_outline, onTap: () => _whatsapp(d)),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: PillButton(label: 'Share text', primary: false, height: 46, icon: Icons.ios_share, onTap: () => Native.shareText(_text(d))),
                      ),
                    ]),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(4, 10, 4, 0),
                      child: Text('The image is also saved to Pictures/Tabs.', style: T.small),
                    ),
                  ],
                );
              },
            ),
          ),
        ]),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  final _SD d;
  const _Card({required this.d});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
      decoration: BoxDecoration(
        color: C.panel,
        borderRadius: BorderRadius.circular(R.panel),
        border: Border.all(color: C.border),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Avatar(person: d.person, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text("${d.person.name}'s tab", style: T.title),
              Text('As of ${fullDate(now)}', style: T.small),
            ]),
          ),
        ]),
        const SizedBox(height: 18),
        const Text('Total to pay', style: T.label),
        Text(inr(d.total), style: T.display(52)),
        const SizedBox(height: 14),
        const Divider(height: 1, color: C.divider),
        if (d.dues.isEmpty)
          const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Text('All settled.', style: T.body))
        else
          for (final x in d.dues)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 52, child: Text(dayMonth(x.createdAt), style: T.small)),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_StatementScreenState._title(x), style: T.body),
                    if (d.people[x.forPersonId] != null) Text('for ${d.people[x.forPersonId]!.name}', style: T.small),
                  ]),
                ),
                Text(inr(x.outstanding), style: T.amount),
              ]),
            ),
        const Divider(height: 1, color: C.divider),
        const SizedBox(height: 12),
        if (d.myUpi != null && d.myUpi!.isNotEmpty)
          Text('Pay by UPI to ${d.myUpi}', style: T.label.copyWith(color: C.textSecondary)),
        const SizedBox(height: 4),
        const Text('Tabs', style: T.small),
      ]),
    );
  }
}
