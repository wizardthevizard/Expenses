# Tech Stack — everything free

**Total running cost: ₹0.** The app is local-first: no server is needed for any core feature.

## 1. App

| Layer | Choice | Why |
|---|---|---|
| Framework | **Flutter** (stable) + Dart | One codebase; fast UI; Cashew is Flutter so we can borrow ideas. Android-first. |
| State management | Plain Dart: a repository with a change notifier, widgets reload on change | No code generation, nothing to break in CI |
| Navigation | Flutter Navigator + bottom bar | Simple, no extra package |
| Local database | **sqflite** (SQLite), hand-written SQL in `lib/data` | Works offline, no code generation step |
| DB encryption | Later (SQLCipher). Backups are already AES-256-GCM encrypted | |
| SMS | Native **Kotlin** platform channel: `READ_SMS` + `RECEIVE_SMS` BroadcastReceiver | Full control; the community plugins (`telephony`, forks) are poorly maintained |
| Background work | Manifest `SmsReceiver` (Kotlin) + inbox scan on app resume | No background service needed |
| Notifications | Native Kotlin `Notification` from the SMS receiver | No plugin |
| Charts | Hand-drawn bars in widgets | Matches the Mono design exactly |
| Images | `image_picker` + `image_cropper`, stored in the app's files dir | Person photos, receipts |
| App lock | Android device-credential screen (PIN/pattern/fingerprint) via Kotlin | No plugin |
| Backup crypto | PBKDF2-SHA256 (120k) + AES-256-GCM in Kotlin (`javax.crypto`) | Built into Android |
| Sharing | Android share sheet and `wa.me` / `upi://` intents via Kotlin | No plugin |
| Export | Statement as text (WhatsApp/share); CSV later | |
| Fonts | Barlow (OFL), fetched by `tool/fetch_fonts.sh` and bundled | Offline, free |

## 2. Database — why local SQLite, not a cloud DB

- Financial SMS are private: keeping them on-device is the safest default.
- No sign-in, no server to maintain, works with no internet.
- Each family member's phone holds their own DB.
- SQL gives us joins for "who owes what" queries, which a document store makes painful.

## 3. Backup (free)

| Option | Cost | Notes |
|---|---|---|
| Manual: export an encrypted `.hisaab` file → share sheet → Drive/WhatsApp/anywhere | Free | P0 |
| Auto: Google Drive **appDataFolder** via `googleapis` + `google_sign_in` | Free (uses the user's own 15 GB) | P1. Needs a free Google Cloud project + OAuth client; no billing required |

## 4. Build, distribution, updates (free)

| Need | Choice |
|---|---|
| Source hosting | **GitHub** (private or public repo) |
| CI builds | **GitHub Actions**: builds a signed release APK on every tag (free minutes; unlimited for public repos) |
| Distribution | **GitHub Releases**: attach `app-release.apk` |
| Auto-updates for family | **Obtainium** app pointed at the repo, or an in-app check of the GitHub Releases API |
| Signing | One keystore, generated locally, stored as GitHub Actions secrets (base64). **Back it up**: lose it and existing installs can't update. |

## 5. Optional later: shared ledger between phones

Only if we want Dad's phone to see the "Dad owes" ledger live.

| Option | Free tier | Caveat |
|---|---|---|
| **Supabase** (Postgres + Auth) | 500 MB DB, 50k MAU | Free projects **pause after ~1 week of inactivity** |
| **Firebase Firestore** (Spark plan) | 1 GiB storage, 50k reads/day | NoSQL; needs denormalising |
| **No backend**: share the statement as an image or file | Free forever | Recommended to start |

Decision: **start with no backend.** Revisit after v1.0.

## 6. Domain & website

The app doesn't *need* a domain: an APK on GitHub Releases is enough. If we want a small landing/download page:

| Option | Cost | Notes |
|---|---|---|
| `<username>.github.io/hisaab` via **GitHub Pages** | Free | Recommended |
| **is-a.dev** subdomain (`hisaab.is-a.dev`) | Free | Open-source registry for developer subdomains; needs a PR |
| **GitHub Student Developer Pack** domain offers (e.g. a free year of `.me` or `.tech`) | Free for 1 year as a student | Offers change; check the pack's current list. Renewal is paid. |
| Cloudflare Pages for hosting | Free | Alternative to GitHub Pages |

Avoid "free forever" TLD registrars: the Freenom-style free domains are gone or unreliable.

## 7. Dev tooling (free)

- **Android Studio** or **VS Code** + Flutter extension
- A real Android phone over USB/Wi-Fi debugging (best for SMS testing)
- Emulator: `adb emu sms send <sender> "<text>"` to fake bank SMS
- **Figma** (free tier, or free Education plan) for design tweaks
- `flutter test`, `integration_test`, plus a golden-file test suite for SMS parsers

## 8. Rough sizes

- APK size: ~20–30 MB (split per ABI to cut it down)
- Minimum Android: 8.0 (API 26). Target: latest stable API.
