# Notes for AI coding sessions

- Read `docs/PRD.md`, `docs/ARCHITECTURE.md`, `docs/DATA_MODEL.md` before writing code.
- Flutter + sqflite (hand-written SQL in lib/data/repo.dart). Android only. Native bits are in android/app/src/main/kotlin (MethodChannel `tabs/native`).
- No local Flutter in the cloud workspace: CI (.github/workflows/build.yml) runs `flutter create` to fill in Gradle files, patches them with tool/patch_android.py, then analyze → test → build.
- Money is `int` paise everywhere. Never `double`.
- The domain layer (`lib/domain`) must not import Flutter.
- Every new SMS format needs a golden fixture in `test/sms_fixtures/` with account numbers masked.
- Design tokens live in `lib/ui/tokens.dart` and must match `docs/DESIGN.md`. Don't hardcode colors in widgets.
- Never commit keystores, `key.properties`, `google-services.json`, or unmasked SMS.
- Keep features behind the priorities in PRD.md (P0 before P1).
