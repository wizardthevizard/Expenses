# Hisaab

> *hisaab (हिसाब)* — the tally. Who paid, who owes, and where the money went.

A personal expense tracker for Android, built for me, my family and friends. It is not on the Play Store and never will be: it ships as an APK from GitHub Releases.

**Working name.** Rename it any time before v1.0 (see `docs/DECISIONS.md`).

## What it does

- **Logs spending automatically** by reading bank, UPI and card SMS on the phone, then lets you confirm or categorise each one.
- **Tracks people, not just categories.** Each friend or family member has a photo and a running balance.
- **Handles IOUs.** Money you lent, money you borrowed, partial repayments and reminders.
- **Tracks loans.** Principal, interest, EMI schedule, with EMI SMS matched automatically.
- **Paid-on-behalf and reimbursements.** Example: food bought for a sibling is recovered from Dad. Everything outstanding sits on one "Dad owes me ₹X" screen with a shareable statement.
- **Budgets and insights.** By category, by person, by month.
- **Private by default.** Data stays on the phone, with an app lock and encrypted backups to your own Google Drive.

## Docs

| File | What it covers |
|---|---|
| [docs/PRD.md](docs/PRD.md) | Every feature, user stories, MVP vs later |
| [docs/TECH_STACK.md](docs/TECH_STACK.md) | Framework, database, hosting, domain. Total cost: ₹0 |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | App layers, folder layout, how SMS flows in |
| [docs/DATA_MODEL.md](docs/DATA_MODEL.md) | Tables, fields, relationships |
| [docs/SMS_PARSING.md](docs/SMS_PARSING.md) | How bank SMS becomes a transaction |
| [docs/DESIGN.md](docs/DESIGN.md) | Design inspiration, directions, design tokens |
| [docs/PRIVACY_SECURITY.md](docs/PRIVACY_SECURITY.md) | Permissions, data handling, backups |
| [docs/ROADMAP.md](docs/ROADMAP.md) | Milestones from first build to v1.0 |
| [docs/DECISIONS.md](docs/DECISIONS.md) | Log of decisions made and still open |
| [CLAUDE.md](CLAUDE.md) | Notes for AI coding sessions on this repo |

## Status

📐 Planning. No app code yet. Next step: pick a design direction, then run `flutter create`.

## Install (once released)

1. Install [Obtainium](https://github.com/ImranR98/Obtainium) and add this repo's GitHub URL. It installs the APK and auto-updates from Releases.
2. Or download the latest `.apk` from Releases and allow "Install unknown apps."
3. On first launch, grant SMS permission. If Android blocks it: **App info → ⋮ → Allow restricted settings.**

## License

Private, for personal use. If code from Cashew (GPL-3.0) is reused, this repo must also be GPL-3.0. See `docs/DECISIONS.md`.
