# Decisions

## Made
| # | Decision | Why |
|---|---|---|
| D1 | Android-only, sideloaded APK | SMS reading is impossible on iOS; Play Store restricts SMS permissions |
| D2 | Flutter + Riverpod + Drift | Fast UI, typed SQL, offline |
| D3 | Local-first, no backend | Privacy, ₹0, no maintenance |
| D4 | Money as integer paise | No floating-point errors |
| D5 | Custom Kotlin SMS channel instead of a plugin | Plugins are unmaintained; we need fine control |
| D6 | Distribute via GitHub Releases + Obtainium | Free, auto-updates |

## Open
| # | Question | Options |
|---|---|---|
| Q1 | App name | Hisaab (working) · Paisa Diary · Lekha · Kharcha · something else |
| Q2 | Design direction | A / B / C in the design canvas, or a mix |
| Q3 | Build from scratch or fork Cashew | Scratch: full understanding, a cleaner portfolio piece. Fork: faster, but GPL-3.0 and a big codebase. **Leaning: scratch**, borrowing ideas, not code |
| Q4 | Repo public or private | Public = unlimited Actions minutes + portfolio; keep real SMS fixtures out either way |
| Q5 | Landing page / domain | GitHub Pages now; is-a.dev or a Student Pack domain later |
| Q6 | Shared ledger with Dad's phone | Statement sharing (now) vs Supabase/Firebase (later) |
