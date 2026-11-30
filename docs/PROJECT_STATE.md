# Project State

_Last updated: 2026-11-30_

## Where we are
All phases (1-9) are built. Work is now user feedback and new features after real use on the phone.

- Database schema **v5**. App version in `pubspec.yaml` is `0.1.0+1`.
- Latest iOS build: commit `002156e`, installed on the iPhone by the user (2026-11-30).
- Repo: `git@github-hisaab:RashidWurx/HisabKitab.git`, branch `main`. Pushing starts the iOS build, so push only when the user says to build. Commits made after the last push are local.

## Built since the phases
- **2026-11-30 (built and installed on iPhone):** old money ("Purana Hisab Kitab": Quick add > Old money, More, Home card, reminders) and flexible expected cash in (fixed / percentage / not known yet).
- Fixed the same day (committed locally, not pushed): saving old money showed "This record no longer exists" because two lists shared one Drift stream. The records were saved.
- Home period choice is remembered.
- Home total subtracts borrowed money still owed and 3rd party money being held (can be negative).
- Planned payments (reminder with an amount): "Mark paid" sheet records the expense; unpaid ones keep reminding. No on/off switch (it caused an accidental hide, reported on iPhone).
- 3rd party money (borrowed from one person for another): own screens, history, Home card, reminders, person page.
- Activity also lists money passed directly between two people.
- Dark mode pure black/white; keyboard no longer covers Save.
- Notifications: loud channel, ringtone picker, exact alarms when allowed, Missed reminders inbox, snooze.

## Verified on devices
- **Android (TECNO KJ7, Android 14, older builds):** Home, Activity, dues, subscriptions, theme switch, backup export, app lock + fingerprint (loop fixed), schema upgrade to v3 kept data, scheduled test notification with app swiped away, Missed inbox + snooze, Source month history, More and Settings pages.
- **iPhone (Sideloadly, free Apple ID):** app installs and runs; user screenshots show Add expense, and Dues in dark mode with planned payments (build before the Mark paid fix).

## Not yet verified on a device
- Everything in the latest build: Mark paid, 3rd party money, new Home total, remembered period, keyboard fix. The Android phone has none of the work since dark mode.
- Notifications on iPhone; Face ID; backup export/import and restore on either phone; reboot survival; custom ringtone; Android notification buttons; HiOS background/autostart behaviour.
- Google Drive (needs Google Cloud setup) and iCloud (needs paid Apple Developer account).

## Known gaps (found by checking the code)
1. **iPhone notifications have no action buttons** (`DarwinNotificationDetails` has no categories). Tapping still opens the right screen. Buttons are Android only.
2. Add expense / income forms have no **person** picker (spec section 4).
3. Receiving a lent-money repayment cannot change which **source** it goes back to (spec section 3; automatic only).
4. Activity filter sheet has no **person** filter (the filter model supports it; search finds names).
5. Subscriptions and reminders can be paused/cancelled/switched off and deleted, but have no archive.
6. Backup manifest says app version `1.0.0` (`backup_models.dart`) while pubspec says `0.1.0+1`.
7. Android release build is signed with the **debug key** (fine for testing, not for the Play Store).
8. iOS entitlements file is not wired into the Xcode project (only needed for iCloud).
9. The notification "Paid" button (Android) opens the Add expense form, not the Mark paid sheet.
10. Cleanup: `shell/presentation/placeholder_page.dart` is unused; `_tile` in `quick_add_sheet.dart` still has a "later phase" fallback.
11. Account and source detail periods are not remembered (only Home was asked for).
12. Deleting an expense that paid a planned payment does not make the payment unpaid again.
13. Paydays are still created only for sources that have an expected amount.

This list comes from targeted checks, not a full line-by-line spec audit.

## Open items with the user
- Earlier report "Home total includes money still to be received": not reproduced (test covers it); waiting for a screenshot if it still happens.
- A planned payment they switched off by mistake: restore in More > Reminders & payments > "Paid or finished" > "Not paid? Restore".
- Repo was made public for a while to read build results; they decide when to make it private. When private, build results cannot be read without access.
- Free Apple ID installs expire after 7 days (reinstall with the same Apple ID keeps data).

## Build and install (iPhone)
Push to `main` (or Actions > "iOS build" > Run workflow) > download artifact `Hisaab-ios-unsigned` > unzip > Sideloadly with the same Apple ID. Developer Mode must be on.

## Checks
`flutter analyze` clean, 199 tests pass (2026-11-30).
