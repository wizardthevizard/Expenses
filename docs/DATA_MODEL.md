# Data Model (SQLite via sqflite)

Source of truth: `lib/data/db.dart` (schema) and `lib/data/repo.dart` (queries).
Amounts are `INTEGER` paise. Timestamps are `INTEGER` epoch millis.

| Table | Purpose | Key columns |
|---|---|---|
| `settings` | Key/value settings | `my_name`, `my_upi`, `monthly_budget`, `budget_cat_<id>`, `sms_enabled`, `sms_last_scan`, `lock_enabled`, `reminders_enabled`, `last_backup`, `onboarded`, `hide_amounts` |
| `people` | Everyone you deal with. Row 1 is **Me**; one **Household** row | `name`, `photo_path`, `relation`, `phone`, `upi_ids` (comma list), `recover_from_id` → people (the "Dad rule"), `archived` |
| `accounts` | Cash, bank, card, wallet | `type`, `last4` (matched against SMS), `opening_balance` |
| `categories` | Spending / income categories | `kind`, `icon` (key in `ui/widgets.dart`) |
| `sms` | Every bank SMS seen once (for dedupe and re-parsing) | `android_id` UNIQUE, `sender`, `body`, `status` parsed/ignored |
| `txns` | All money movements | `kind` (expense, income, lend, borrow, repay_in, repay_out, emi), `amount`, `at`, `account_id`, `category_id`, `counterparty`, `person_id`, `for_person_id`, `recover_from_id`, `status` draft/confirmed, `source` manual/sms/recurring, `sms_id`, `loan_id`, `ref`, `due_date`, `receipt_path`, `tags` |
| `dues` | One receivable/payable, created by a confirmed txn | `person_id`, `direction` they_owe_me / i_owe_them, `amount`, `txn_id` (cascade), `reason` lent / borrowed / on_behalf, `due_date` |
| `settlements` | Repayments allocated to dues (oldest first) | `due_id`, `txn_id`, `amount` |
| `loans` | Formal loans | `direction` taken/given, `principal`, `rate_bp`, `interest_type` reducing/simple/none, `start`, `tenure_months`, `emi`, `sms_hint`, `closed` |
| `loan_prepayments` | Extra principal paid on a loan | `loan_id`, `amount`, `at` |
| `rules` | Learned from reviewed SMS | `match_field` vpa/counterparty, `match_value`, `category_id`, `person_id`, `for_person_id`, `kind`, `auto_confirm`, `hits` |
| `recurring` | Repeating payments (rent, recharge, subscriptions) | template fields, `every` monthly/weekly/yearly, `next_at`, `active` |

## How dues work

- Expense with `recover_from_id` → due `they_owe_me` (reason `on_behalf`).
- Lend → `they_owe_me`; Borrow → `i_owe_them`.
- Got back / Paid back → settlements against that person's oldest open dues.
- Outstanding = `dues.amount − Σ settlements`. Balances are always computed, never stored.
- Editing or deleting a txn removes and re-applies its dues and settlements in one DB transaction.

## Split payments

A split creates separate expense rows (one per part) on the same date and account. The original row keeps the remainder (and the SMS link).

## Migrations

`AppDb.version` increases with each schema change; `onUpgrade` in `db.dart` applies the steps in order.

## Version 6 (v0.1.17)

- `bank_balances(account_id, amount, at, sms_id UNIQUE, source)` — every "Avl Bal" a bank SMS reports (or a figure typed in). An account's balance now = its latest reading + confirmed entries on it after that moment.
- `adjustments(amount signed, at, note, account_id)` — "Match bank" corrections. Counted in the overall balance only, never in spending.
- `goals(name, target, deadline, created_at, done)` + `goal_moves(goal_id, amount signed, at)` — savings goals; money set aside on paper.
- `txns.kind = 'withdraw'` — ATM cash withdrawal (bank → cash in hand), only when "Track cash separately" is on. Not spending.
- `txns.status = 'reversed'` — a payment the bank reversed (failed UPI etc.). Left out of every total.
- Categories added: Doctor (`doctor`), Medicines (`medicine`).
