# Hisaab: Offline Money Manager (Flutter)

Offline personal finance app for Android and iPhone, for people with several income sources. It shows where money comes from, which account it lands in, where it is spent, what is left, who owes what, and what is coming up. Reminders everywhere.

**Read first:** `docs/PROJECT_STATE.md` (where we are). Then as needed: `docs/FEATURE_MAP.md` (code map), `docs/CONVENTIONS.md`, `docs/DECISIONS.md` (why), `docs/SPEC.md` (original spec; later decisions win).

## Rules that never change
- 100% offline. All data is in a local SQLite (Drift) database. No server, login, analytics or ads. The only internet use is manual backup/restore to the user's own Google Drive (Android) or iCloud (iPhone).
- PKR only: `Rs 12,500` (decimals only if present, negatives `-Rs 2,000`).
- Money is integer paisa (x 100). Never `double` for money.
- Green = money in / positive, red = money out / negative, via `AppColors` (theme extension).
- Light theme is cream + navy. **Dark theme is pure black, white and grey** (only money and status colours keep hue); use the `BrandContext` helpers, never navy constants, in widgets.
- Balances are computed from transactions, never stored. All money maths lives in `LedgerService` / repositories / DAO queries, never in widgets.
- Every transaction has allocations (`transaction_allocations`) that sum exactly to its amount, saved in one DB transaction. Source balances in an account always sum to the account balance.
- **Every movement of money must appear in Activity** (opening balances are starting amounts, not movements).
- Home total = included account balances - borrowed money still owed - 3rd party money being held.
- Old money ("Purana Hisab Kitab") moves an account only when the user chooses to add it to the total, asked again each time money is returned.
- Planned payments and expected money change nothing until the user marks them paid / received.
- Due status is computed, never stored. `due_events` is append-only (notes editable with an "edited" mark).
- Everything the user creates can be edited and archived or deleted (spec section 11; known gaps in PROJECT_STATE).
- Device local time zone for all dates and reminders. No runtime font downloads.

## Stack
Flutter 3.50.0 stable (the CI pins it), Dart 3.14, Material 3 via `package:material_ui/material_ui.dart`, Riverpod 3 (no codegen), Drift (schema v5), go_router, fl_chart, flutter_local_notifications, local_auth, flutter_secure_storage. Versions are in `pubspec.yaml`; check pub.dev before adding or upgrading. Feature-first: `lib/features/<feature>/{data,domain,presentation}`, shared code in `lib/core/`.

## How to work with this user
- On Windows, no Mac, new to Git: run the git and shell commands for them. Commit after every finished step.
- **A push to `main` starts the iOS build. Never push until the user says yes to a build.** Finish the changes, commit locally, then ask "Start the iOS build now?".
- Run `flutter analyze` and `flutter test` before every commit. Say plainly what was not tried on a device.
- Quality bar: smooth, polished, no broken UI in light or dark mode.
- If a request about money behaviour is ambiguous, ask with a small worked example.
- After changing Drift tables: bump `schemaVersion`, add an `onUpgrade` step and a migration test, run `dart run build_runner build`, `dart run drift_dev schema dump lib/core/database/app_database.dart drift_schemas/`, then `dart run drift_dev schema generate drift_schemas/ test/generated_migrations/`.
- Slash commands: `/checkpoint` saves progress to the docs and commits. `/pickup` reloads context.
