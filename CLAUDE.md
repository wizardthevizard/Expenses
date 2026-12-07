# Notes for AI coding sessions

- Read `docs/PRD.md`, `docs/ARCHITECTURE.md`, `docs/DATA_MODEL.md` before writing code.
- Flutter + Riverpod + go_router + Drift. Android only.
- Money is `int` paise everywhere. Never `double`.
- The domain layer (`lib/domain`) must not import Flutter.
- Every new SMS format needs a golden fixture in `test/sms_fixtures/` with account numbers masked.
- Design tokens live in `lib/ui/tokens.dart` and must match `docs/DESIGN.md`. Don't hardcode colors in widgets.
- Never commit keystores, `key.properties`, `google-services.json`, or unmasked SMS.
- Keep features behind the priorities in PRD.md (P0 before P1).
