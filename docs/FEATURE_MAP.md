# Feature Map

| Phase | Scope | Status |
|---|---|---|
| 1-3 | Setup, accounts/sources/categories/transactions, dashboard | Done |
| 4-5 | Dues, people, paydays, subscriptions, savings, custom reminders | Done |
| 6 | Notifications, Missed reminders inbox | Done (device gaps in PROJECT_STATE) |
| 7 | App lock | Done |
| 8 | Backup: local export/import, Google Drive, iCloud | Built; cloud needs setup, restore not phone-tested |
| 9 | Polish, tests, iOS CI build | Done |
| + | Planned payments, 3rd party money, saved Home period, black dark mode | Built, newest not device-tested |

## Database (schema v5)
`income_sources`, `accounts`, `account_opening_allocations`, `categories`, `people`, `dues`, `subscriptions`, `transactions`, `transaction_allocations`, `due_events`, `custom_reminders`, `app_settings`, `notification_log` (v3), `pass_throughs` + `pass_entries` (v4), `old_debts` + `old_entries` and `dues.amount_mode` / `dues.percent_bp` (v5). v2 added `subscriptions.anchor_day`.

- `TransactionType`: income, expense, transfer, lendOut, borrowIn, repayIn, repayOut, passIn, passOut, oldIn, oldOut (money in: income, borrowIn, repayIn, passIn, oldIn).
- `DueKind`: expectedIncome, lent, borrowed.
- Settings keys: `ask_source_each_expense`, `onboarding_done`, `month_start_day`, `theme_mode`, `home_period`, `notif.*`.

## Code map
`lib/core/`
- `database/` tables, enums, `AppDatabase` + migrations, seed
- `providers.dart` repositories and streams
- `router/app_router.dart` all routes
- `theme/app_theme.dart` themes, `AppColors`, `BrandContext`
- `ui/` `widgets.dart` (MoneyText, AppCard, AmountField, PickerField, SaveBar, InlineEmpty, EmptyState, dialogs), pickers, manager list, detail widgets
- `utils/` money, period

`lib/features/`
| Folder | Holds |
|---|---|
| `ledger` | `LedgerService`: balances, totals, net balance |
| `home` | `DashboardService` (due summary, source/account rows, Upcoming), Home, charts, period |
| `transactions` | repository, allocation logic, form, split sheet, Activity, quick add, `open_transaction.dart` |
| `accounts`, `sources`, `categories`, `people` | repositories, lists, detail, forms |
| `dues` | due repository, payday service, status logic, screens, payment/extend sheets |
| `subscriptions`, `savings` | logic and screens |
| `reminders` | custom reminders and planned payments (`payNow`, `recordPaid`, `planned_pay_sheet.dart`) |
| `thirdparty` | `PassRepository`, `PassView`/`PassSummary`, direct moves for Activity, screens |
| `oldmoney` | Purana Hisab Kitab: `OldMoneyRepository`, `OldView`/`OldSummary`, screens |
| `notifications` | pure planner (`planReminders`), coordinator + payload routing, scheduler, log repository, settings and Missed screens |
| `applock` | PIN, biometrics, lock screen |
| `backup` | zip export/restore, Drive, iCloud |
| `onboarding`, `settings`, `more`, `shell` | app chrome |

Native: `android/.../MainActivity.kt` (channels `hisaab/privacy`, `hisaab/sound`), `ios/Runner/AppDelegate.swift` (`hisaab/icloud`).

Notification payloads: `due:`, `sub:`, `reminder:`, `pay:`, `pass:`, `old:`, `backup`, `test`.

## Tests (`test/`)
`ledger/` (balances, invariants, Home total, Activity coverage), `dues`, `oldmoney`, `subscriptions`, `reminders`, `thirdparty`, `notifications`, `backup`, `migrations` (+ `generated_migrations`), `applock`, `core`, `ui/` (dark-mode render + contrast, planned payment and 3rd party flows; `--dart-define=SHOTS=<dir>` saves screen pictures).
