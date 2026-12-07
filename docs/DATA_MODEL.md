# Data Model (SQLite via sqflite)

All amounts are `INTEGER` paise. All timestamps are `INTEGER` epoch millis (UTC); display in IST.

## Tables

### accounts
| col | type | notes |
|---|---|---|
| id | int pk | |
| name | text | "HDFC Savings", "Cash" |
| type | enum | bank, cash, credit_card, wallet |
| opening_balance | int | paise |
| sms_sender_pattern | text? | e.g. `HDFCBK` |
| last4 | text? | account/card last 4 digits, used to match SMS |
| color, icon | text | |
| archived | bool | |

### categories
| id | name | type (expense/income) | parent_id? | icon | color | is_household bool |

### people
| col | type | notes |
|---|---|---|
| id | int pk | |
| name | text | |
| photo_path | text? | local file |
| relation | text? | Dad, Brother, Friend… |
| phone | text? | |
| upi_ids | text (json list) | for SMS matching |
| group_id | int? | |
| is_me | bool | one row for "Me" |

### transactions
| col | type | notes |
|---|---|---|
| id | int pk | |
| kind | enum | expense, income, transfer, lend, borrow, repayment_in, repayment_out, settlement_in |
| amount | int | paise, always positive |
| occurred_at | int | |
| account_id | fk | |
| to_account_id | fk? | for transfers |
| category_id | fk? | |
| counterparty | text? | merchant / VPA as seen |
| person_id | fk? | who you paid/received from (lend, repay) |
| **for_person_id** | fk? | whom the spend was *for* (null = me) |
| **recover_from_person_id** | fk? | who owes it back (Dad rule) |
| note | text? | |
| status | enum | draft, confirmed |
| source | enum | manual, sms, recurring |
| sms_id | fk? | → sms_messages |
| loan_id | fk? | EMI / loan disbursal |
| parent_id | fk? | for split children |
| receipt_path | text? | |
| created_at, updated_at | int | |

### dues  *(one row per receivable/payable item; drives the "who owes" screens)*
| col | type | notes |
|---|---|---|
| id | int pk | |
| person_id | fk | who owes / is owed |
| direction | enum | they_owe_me, i_owe_them |
| amount | int | original amount |
| source_txn_id | fk | the lend or the on-behalf purchase |
| due_date | int? | |
| reason | enum | lent, borrowed, on_behalf |

### settlements  *(many-to-many: a payment can clear several dues, and a due can be cleared in parts)*
| id | due_id fk | payment_txn_id fk | amount int | settled_at |

Outstanding on a due = `dues.amount − SUM(settlements.amount)`. A person's balance is that summed over their dues, as a SQL view `person_balances`.

### loans
| col | type | notes |
|---|---|---|
| id | int pk | |
| direction | enum | taken, given |
| counterparty_person_id | fk? | |
| institution | text? | "HDFC Bank" |
| principal | int | |
| annual_rate_bp | int | basis points (10.5% = 1050) |
| interest_type | enum | none, simple, reducing |
| start_date | int | |
| tenure_months | int? | |
| emi_amount | int? | computed or entered |
| sms_match_hint | text? | e.g. loan a/c last4 or "NACH" |

### loan_installments
| id | loan_id | seq | due_date | principal_part | interest_part | paid_txn_id? |

### rules
| col | type | notes |
|---|---|---|
| id | int pk | |
| match_field | enum | vpa, merchant, sender, note_contains, for_person |
| match_value | text | |
| set_category_id | fk? | |
| set_person_id | fk? | |
| set_for_person_id | fk? | |
| set_recover_from_person_id | fk? | **Dad rule**: match `for_person = Sibling` → recover from Dad |
| auto_confirm | bool | |
| hit_count, last_hit_at | int | |

### sms_messages
| id | android_sms_id | sender | body | received_at | hash unique | parse_status (parsed/ignored/failed) | parser_id | parsed_json |

### budgets
| id | category_id? (null = overall) | period (monthly) | amount | start_month |

### recurring
| id | template_txn_json | rrule text | next_at | active |

### tags / transaction_tags
Standard many-to-many.

## Key views

- `person_balances(person_id, they_owe_me, i_owe_them, net)`
- `account_balances(account_id, balance)`
- `monthly_spend(month, category_id, for_person_id, total)`
