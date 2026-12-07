# Architecture

## 1. Overview

```
┌──────────────────────── Flutter UI (screens, widgets) ────────────────────────┐
│  Home · Transactions · People · Dues · Loans · Insights · Review inbox · Settings │
└───────────────▲───────────────────────────────────────────────────────────────┘
                │ Repo.changes notifier → Live<T> widgets reload
┌───────────────┴──────────── Domain layer (pure Dart) ─────────────────────────┐
│ Use-cases: AddTransaction, SettleDues, ApplyRules, ComputeBalances, EmiSchedule │
│ Models: Money (paise int), Txn, Person, Loan, Rule…                             │
└───────────────▲───────────────────────────────▲──────────────────────────────┘
                │                               │
┌───────────────┴───────── Data layer ──────────┴────────────────────────────────┐
│ sqflite DB (SQLite)          │  SMS ingest (Dart parser)  │  Backup (file/Drive) │
└──────────────────────────────┴──────────▲─────────────────┴────────────────────┘
                                          │ MethodChannel / EventChannel
                            ┌─────────────┴──────────────┐
                            │ Android (Kotlin)            │
                            │ SmsReceiver (RECEIVE_SMS)   │
                            │ SmsInboxReader (READ_SMS)   │
                            └─────────────────────────────┘
```

## 2. Rules of the codebase

- **Money is an `int` of paise.** Never use `double` for amounts.
- **The domain layer has no Flutter imports.** It is fully unit-testable.
- **Balances are computed, not stored.** Derive them from transactions and settlements in SQL views, so they can't drift. Cache only if it gets slow.
- **Every SMS-derived row keeps its raw SMS id + hash**, so we can re-parse after improving a parser, and dedupe.

## 3. SMS flow

1. **Kotlin `SmsReceiver`** gets an `SMS_RECEIVED` broadcast, filters by sender (bank-like IDs such as `XX-HDFCBK`), and hands the body to Dart. If the app isn't running, it stores the SMS in a small queue table, which the Dart side drains on next launch or via WorkManager.
2. **Dart `SmsParser`** tries the per-bank templates, then the generic patterns, and produces a `ParsedSms` (amount, direction, account last-4, counterparty/VPA, ref no, balance, timestamp, confidence).
3. **Dedupe** by `upi_ref`, or by (amount, account, ±2 min).
4. **Rules engine** matches the counterparty/VPA/merchant against rules, filling in category, person, `for`, and `recover_from`.
5. The result is a **draft transaction** in the **Review inbox** (or auto-confirmed if the rule is trusted). A notification offers quick actions.
6. When the user edits a draft, they get an offer to **"Remember this"**, which creates or updates a rule.

## 4. Folder layout

```
lib/
  main.dart, app.dart        # entry, theme, lock overlay, bottom-nav shell
  core/                      # money (paise, ₹ formatting), dates
  data/                      # db.dart schema, repo.dart queries, models, backup, native bridge, reminders
  sms/                       # sms_parser.dart (pure Dart), sms_ingest.dart (rules, dedupe, drafts)
  domain/                    # emi.dart maths, loans.dart status
  screens/                   # home, add_txn, transactions, people, person_*, dues, loans, review, insights,
                             # settings, categories, sms_setup, onboarding, lock
  ui/                        # tokens.dart (Mono), widgets.dart, pickers.dart
android/app/src/main/kotlin/com/wizardthevizard/tabs/
  MainActivity.kt            # MethodChannel tabs/native: SMS inbox, permissions, share, lock, backup crypto
  SmsReceiver.kt             # new-SMS notification
  Reminders.kt               # AlarmManager reminders + boot receiver
test/                        # parser fixtures, money/EMI, dates
tool/                        # patch_android.py (Gradle), fetch_fonts.sh
```

## 5. Testing

- **Parser golden tests:** every bank SMS sample in `test/sms_fixtures/*.yaml` must parse to its expected fields. Add a fixture every time a new SMS format shows up.
- Unit tests for balances, the EMI schedule, settlements.
- Widget tests for the key flows: add txn, settle dues.
