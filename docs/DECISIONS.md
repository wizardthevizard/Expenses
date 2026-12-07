# Decisions

## Made
| # | Decision | Why |
|---|---|---|
| D1 | Android-only, sideloaded APK | SMS reading is impossible on iOS; Play Store restricts SMS permissions |
| D2 | Flutter + sqflite, no code generation; native Kotlin for SMS, notifications, lock, backup crypto, sharing | The build runs only on CI (no local Flutter), so fewer plugins = fewer ways to break |
| D3 | Local-first, no backend | Privacy, ₹0, no maintenance |
| D4 | Money as integer paise | No floating-point errors |
| D5 | Custom Kotlin SMS channel instead of a plugin | Plugins are unmaintained; we need fine control |
| D6 | Distribute via GitHub Releases + Obtainium | Free, auto-updates |

| D7 | Name: **Tabs** | English, short: "keep tabs", "Dad's tab" |
| D8 | Built from scratch (not a Cashew fork) | Full understanding, no GPL obligations |
| D9 | Repo: github.com/wizardthevizard/Expenses (public) | Free CI minutes, portfolio |
| D10 | Design: D · Mono (black & white) | Chosen by user |

## Open
| # | Question | Options |
|---|---|---|
| Q5 | Landing page / domain | GitHub Pages now; is-a.dev or a Student Pack domain later |
| Q6 | Shared ledger with Dad's phone | Statement sharing (now) vs Supabase/Firebase (later) |
