# Conventions

## Code
- Feature-first: `lib/features/<feature>/{data,domain,presentation}`; shared code in `lib/core/`.
- Money is `int` paisa (`Money.format`, `Money.parse`). No `double` money.
- No money maths in widgets.
- Colours: `context.appColors` for money and status; `BrandContext` (`tone`, `accentFill`, `onAccent`, `heroGradient`, `series`) for anything that differs by theme.
- A transaction and its allocations are saved in one `db.transaction(...)`.
- Dates use local time. Due dates are date-only in meaning (local midnight).
- Plain Riverpod providers, no codegen. Import `package:material_ui/material_ui.dart`.

## UI
- Big readable numbers, friendly empty states with an action, status chips (pending amber, partial blue, overdue red, settled green).
- Forms: `SaveBar` as `bottomNavigationBar` (it stays above the keyboard) and `keyboardDismissBehavior: onDrag`.
- Dialogs with text fields use `showTextDialog`. Inside a bottom sheet show errors in the sheet or a dialog (a snackbar hides behind it).
- Never use an on/off switch where the user may read it as "done" / "paid"; give the action its own button.
- Performance: cached `ThemeData`, zero theme animation, lazy lists, `RepaintBoundary` on charts. Judge smoothness on a release build.
- New screens go into `test/ui/dark_mode_test.dart`.

## Adding a money feature
- New `TransactionType`: update `moneyInTypes` / `moneyOutTypes` AND the SQL type lists in `LedgerService` (two places), then check Activity, the transaction tile and `openTransaction`.
- New notification payload: router (`routeForPayload`), scheduler buttons, `resolveGone`, coordinator reschedule listener.
- New table: also `deleteAllData`, backup record counts, delete guards.

## Database
- A `customSelect(...).watch()` needs SQL text that is unique in the app: Drift shares one stream per (SQL, variables) and ignores `readsFrom` differences (this once made saved records look missing).
See the steps in `CLAUDE.md`. Never store balances or due status. Never rename an enum value without a migration.

## Git
- One commit per finished step, short imperative message (`feat:`, `fix:`, `docs:`).
- On Windows send multi-line messages from PowerShell with a single-quoted here-string.
- Never commit `build/`, `.dart_tool/`, secrets or keystores.
- Do not push without the user's yes (a push builds the iPhone app).

## Quality gate
`flutter analyze` clean, `flutter test` passing, docs updated, committed.
