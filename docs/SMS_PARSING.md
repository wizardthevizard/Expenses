# SMS Parsing

## 1. Permissions

- `RECEIVE_SMS`: new messages in real time.
- `READ_SMS`: backfill old messages and re-scan.
- Sideloaded APKs on Android 13+ may show **"Restricted setting"** for SMS. Onboarding must explain: *App info → ⋮ → Allow restricted settings → grant SMS.*
- These permissions can't go on the Play Store without Google's approval. Irrelevant for us, but don't plan a Play release with them.

## 2. Which SMS to look at

Indian transactional senders look like `XY-HDFCBK`, `AD-ICICIT`, `VM-SBIUPI`, `JX-KOTAKB-S`. Strip the 2-letter prefix and the `-S/-T/-P` suffix, then match against a known-banks list plus user-added senders.

Ignore anything containing: `OTP`, `one time password`, `offer`, `cashback upto`, `pre-approved`, `KYC`. Also ignore messages with no amount.

## 3. Fields to extract

| Field | Example patterns |
|---|---|
| amount | `Rs.250.00`, `INR 1,250`, `₹ 99`, `Rs 250` |
| direction | debited / sent / paid / spent / withdrawn → **out**; credited / received / deposited → **in** |
| account last4 | `A/c XX1234`, `a/c no. **1234`, `Card XX1234`, `ending 1234` |
| counterparty | `to VPA rahul@okaxis`, `trf to SWIGGY`, `at AMAZON`, `from RAHUL K` |
| ref | `UPI Ref 412345678901`, `Ref No 4123…`, `RRN 4123…` |
| balance | `Avl Bal Rs 12,345.67` (optional) |
| datetime | from the SMS body if present, else the received time |

## 4. Parser design

```dart
abstract class SmsTemplate {
  String get id;                 // 'hdfc_upi_debit_v1'
  bool matchesSender(String s);
  ParsedSms? parse(String body, DateTime receivedAt);
}
```

- **Per-bank templates** first (high confidence), then a **generic fallback**: amount regex + direction keywords + VPA regex (lower confidence, so always sent to review).
- Templates are pure Dart with **golden tests** in `test/sms_fixtures/<bank>.yaml`:

```yaml
- sender: VM-HDFCBK
  body: "Sent Rs.250.00 From HDFC Bank A/C *1234 To RAHUL K On 05/12/26 Ref 412345678901 Not You? Call 18002586161/SMS BLOCK UPI to 7308080808"
  expect: { amount: 25000, direction: out, last4: "1234", counterparty: "RAHUL K", ref: "412345678901" }
```

> The sample above is illustrative. Build the real fixtures from actual (masked) SMS from my phone and my family's phones.

## 5. Dedupe

Some payments produce 2 SMS: one from the bank and one from the UPI app or card network.

1. Same `ref` → duplicate.
2. Else same amount + same account + same direction within ±2 minutes → likely duplicate; keep the richer one.

## 6. Learning

When the user changes a draft's category/person and taps **Remember**, create a rule keyed on VPA (best), merchant name, or sender. Show the rule hit count in Settings → Rules. Rules can be set to auto-confirm.

## 7. Banks to support first

Fill in from family phones: HDFC, SBI, ICICI, Axis, Kotak, plus UPI-app SMS if any. Collect 5–10 samples per bank covering: UPI debit, UPI credit, card spend, ATM, NEFT/IMPS, NACH/EMI, refund.
