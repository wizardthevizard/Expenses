import 'package:flutter/material.dart';

import '../core/dates.dart';
import '../core/money.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../sms/sms_ingest.dart';
import '../sms/sms_parser.dart';
import '../ui/tokens.dart';
import '../ui/widgets.dart';

/// Payments from SMS that were ignored, with a way to bring them back.
class IgnoredSmsScreen extends StatelessWidget {
  const IgnoredSmsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.ground,
      body: SafeArea(
        child: Column(children: [
          ScreenHeader('Ignored SMS', actions: [
            TextButton(
              onPressed: () async {
                final ok = await confirm(context, 'Clear the list?',
                    "These payments won't come back to Review. Tabs still remembers them so they aren't imported again.",
                    yes: 'Clear');
                if (ok) await Repo.i.dismissIgnoredSms();
              },
              child: const Text('Clear', style: TextStyle(color: C.text, fontWeight: FontWeight.w600)),
            ),
          ]),
          Expanded(
            child: Live<List<({SmsRecord sms, ParsedSms parsed})>>(
              load: SmsIngest.ignoredPayments,
              builder: (context, items) => ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(4, 0, 4, 12),
                    child: Text(
                        'Bank SMS you ignored in the last 30 days, or that matched an existing entry. Restore one to send it back to Review. Older ones clear themselves.',
                        style: T.label),
                  ),
                  if (items.isEmpty)
                    const Panel(radius: R.card, child: EmptyNote('Nothing ignored.', icon: Icons.check_circle_outline))
                  else
                    RowsCard(children: [
                      for (final x in items)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(x.parsed.counterparty ?? (x.parsed.isDebit ? 'Payment' : 'Money received'),
                                      style: T.body, maxLines: 1, overflow: TextOverflow.ellipsis),
                                  Text('${x.parsed.bank ?? x.sms.sender} · ${relativeDay(x.sms.receivedAt)}, ${timeOfDay(x.sms.receivedAt)}',
                                      style: T.small),
                                ]),
                              ),
                              Text(inr(x.parsed.isDebit ? -x.parsed.amount : x.parsed.amount, sign: !x.parsed.isDebit),
                                  style: T.amountStrong),
                            ]),
                            const SizedBox(height: 6),
                            Text(x.sms.body, style: T.small, maxLines: 3, overflow: TextOverflow.ellipsis),
                            const SizedBox(height: 8),
                            Align(
                              alignment: Alignment.centerRight,
                              child: PillButton(
                                label: 'Restore to Review',
                                primary: false,
                                height: 40,
                                icon: Icons.undo,
                                onTap: () async {
                                  final ok = await SmsIngest.restoreIgnored(x.sms);
                                  if (context.mounted) toast(context, ok ? 'Back in Review' : 'Could not read this SMS');
                                },
                              ),
                            ),
                          ]),
                        ),
                    ]),
                ],
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
