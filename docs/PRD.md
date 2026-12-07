# Product Requirements — Hisaab

## 1. Who it's for

| User | Needs |
|---|---|
| **Me** (primary) | Log every rupee with little effort. Know what friends owe me. Recover money from Dad for things bought for siblings. Track loans. |
| **Family** (Dad, siblings) | A simple expense log. Dad should see a clear statement of what he owes. |
| **Friends** | A private Splitwise-style ledger without an account. |

Everyone runs their own copy on their own phone. Data is never shared unless the user exports or shares it.

## 2. Principles

1. **Capture without friction.** SMS auto-capture first; manual add in under 3 taps.
2. **People are first-class.** Every transaction can involve a person, with a face on it.
3. **Recoverable money is never forgotten.** Anything someone owes stays visible until it's settled.
4. **Offline and private.** No server needed for any core feature.
5. **₹0 to build and run.**

## 3. Features

Priority: **P0** = MVP, **P1** = v1.0, **P2** = later.

### 3.1 Transactions
| # | Feature | Pri |
|---|---|---|
| T1 | Add expense / income / transfer: amount, date, account, category, note | P0 |
| T2 | Quick-add pad with calculator keypad (e.g. `120+45`) | P0 |
| T3 | Edit, delete, duplicate a transaction | P0 |
| T4 | Search and filter by text, date, category, person, account, amount | P0 |
| T5 | Attach a receipt photo | P1 |
| T6 | Recurring transactions and subscriptions (rent, Netflix, phone recharge) | P1 |
| T7 | Split one payment into parts, e.g. a ₹1,200 bill = ₹400 mine + ₹800 groceries for home | P1 |
| T8 | Tags (free-form), e.g. `#trip-goa` | P1 |

### 3.2 Accounts
| # | Feature | Pri |
|---|---|---|
| A1 | Accounts: Bank, Cash, Credit card, Wallet (Paytm etc.) | P0 |
| A2 | Balances computed from an opening balance plus transactions | P0 |
| A3 | Link an account to its SMS identity (bank sender ID + last 4 digits) | P0 |
| A4 | Credit card statement cycle and due date | P2 |

### 3.3 SMS auto-capture  *(see SMS_PARSING.md)*
| # | Feature | Pri |
|---|---|---|
| S1 | Read new bank/UPI/card SMS in real time | P0 |
| S2 | Import old SMS (last N months) on first run | P0 |
| S3 | "Review inbox": parsed SMS wait for one-tap confirm or edit | P0 |
| S4 | Duplicate detection (same UPI ref, or same amount + time from two SMS) | P0 |
| S5 | Rules: "UPI ID `xyz@ok…` → Person: Rahul, Category: Food", learned from my edits | P0 |
| S6 | Auto-confirm option for trusted rules (skips review) | P1 |
| S7 | Ignore list: OTPs, promos, balance alerts | P0 |
| S8 | Per-bank parser templates, easy to add new ones | P0 |
| S9 | Notification "₹250 to Swiggy — categorise?" with inline actions | P1 |
| S10 | On-device ML category suggestion (TFLite) | P2 |

### 3.4 People
| # | Feature | Pri |
|---|---|---|
| P1 | Person profile: name, photo (camera/gallery, crop to circle), relation, phone, UPI ID(s) | P0 |
| P2 | Groups: Family, College, Hostel… | P1 |
| P3 | Person page: running balance, full history, "settle up" | P0 |
| P4 | Import a person from contacts (name + photo) | P1 |

### 3.5 Lend / borrow (IOUs)
| # | Feature | Pri |
|---|---|---|
| L1 | "I gave Rahul ₹500" / "Rahul gave me ₹500", with optional due date | P0 |
| L2 | Partial repayments; balance updates automatically | P0 |
| L3 | Mark a received UPI SMS as a repayment from a person | P0 |
| L4 | Reminders before and after the due date | P1 |
| L5 | "Remind via WhatsApp": prefilled message + UPI payment link (`upi://pay?...`) | P1 |
| L6 | Home summary: "You'll get ₹X · You owe ₹Y" | P0 |

### 3.6 Loans
| # | Feature | Pri |
|---|---|---|
| N1 | Loan taken or given: lender/borrower (person or institution), principal, rate, start date, tenure | P1 |
| N2 | Interest types: none, simple, reducing balance (EMI) | P1 |
| N3 | Auto-generated EMI schedule, paid/upcoming status | P1 |
| N4 | Match EMI/NACH debit SMS to the loan | P1 |
| N5 | Prepayment, then recompute | P2 |
| N6 | Total debt and interest-paid insights | P2 |

### 3.7 Paid-on-behalf & reimbursement (the "Dad rule")
| # | Feature | Pri |
|---|---|---|
| R1 | Each transaction has **For** (me / a person / household) and **Recover from** (nobody / a person) | P0 |
| R2 | Standing rules, e.g. "Spent **for** Sibling → **recover from** Dad", applied automatically | P0 |
| R3 | "Dad owes me" screen: unsettled items grouped by month and person-for | P0 |
| R4 | Settle all or selected items; settlements are linked to an incoming payment | P0 |
| R5 | Share a statement as an image/PDF ("Nov: ₹2,340 — 9 items") via WhatsApp | P1 |
| R6 | Household mode: grocery and home purchases tagged `Household`, with a monthly household total | P1 |

### 3.8 Budgets & insights
| # | Feature | Pri |
|---|---|---|
| B1 | Monthly budget per category plus an overall budget, with progress | P1 |
| B2 | Dashboard: this month's spend, top categories, daily trend | P0 |
| B3 | Spending by person ("spent on/for Sibling this month") | P1 |
| B4 | Month-over-month comparison | P1 |
| B5 | Home-screen widget: today's spend + quick add | P2 |

### 3.9 Data, security, settings
| # | Feature | Pri |
|---|---|---|
| D1 | App lock: fingerprint or PIN | P0 |
| D2 | Encrypted backup file → share to Google Drive / anywhere; restore | P0 |
| D3 | Automatic weekly backup to Google Drive (appData folder) | P1 |
| D4 | CSV / Excel export | P1 |
| D5 | Light / dark / system theme | P0 |
| D6 | Languages: English first; Hindi and Telugu later | P2 |
| D7 | Hide amounts (privacy blur) toggle | P1 |
| D8 | In-app update check against GitHub Releases | P1 |

## 4. Out of scope (for now)

- iOS: iPhones don't allow apps to read SMS.
- Bank account linking or Account Aggregator APIs (not free, not needed).
- Investments and net-worth tracking.
- Real-time multi-device sync. Possible later as optional, using a free backend (see TECH_STACK.md §5).

## 5. Key user stories

1. *I pay ₹180 at a tea stall via GPay.* An SMS arrives and a notification asks me to categorise it. I tap **Food**, and it's done in 3 seconds.
2. *I buy ₹350 of snacks for my brother.* The SMS is captured and I set **For: Brother**. The Dad rule fills in **Recover from: Dad** automatically, and Dad's balance goes up by ₹350.
3. *End of month.* I open Dad's page, tap **Share statement**, and send the image on WhatsApp. He pays ₹2,340 by UPI; the incoming SMS is matched and I tap **Settle**.
4. *Rahul borrows ₹1,000, due in 2 weeks.* I get a reminder on the due date, tap **Remind**, and WhatsApp opens with a message and a UPI link.
5. *My bike loan EMI is debited.* The NACH SMS is matched to the loan and the schedule ticks one EMI as paid.

## 6. Success = 

- I log 95%+ of my spending for a full month without forgetting.
- Dad's statement is accurate to the rupee.
- Zero rupees spent on infrastructure.
