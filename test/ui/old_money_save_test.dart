import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisaab/core/database/app_database.dart';
import 'package:hisaab/core/database/database_provider.dart';
import 'package:hisaab/core/database/enums.dart';
import 'package:hisaab/core/router/app_router.dart';
import 'package:hisaab/core/theme/app_theme.dart';
import 'package:hisaab/features/accounts/data/account_repository.dart';
import 'package:hisaab/features/settings/data/settings_repository.dart';
import 'package:material_ui/material_ui.dart';

/// Exactly what a user does: add old money from the "+" button with a new
/// person, press Save, and see the record.
void main() {
  for (final choice in ['I lent', 'I borrowed']) {
    testWidgets('$choice: Save shows the new record', (tester) async {
      tester.view.physicalSize = const Size(780, 1700);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      await tester.runAsync(() async {
        await SettingsRepository(db).setBool(SettingKeys.onboardingDone, true);
        await AccountRepository(db).save(
          const AccountDraft(
            name: 'Bank',
            type: AccountType.bank,
            openingBalance: 0,
            colorValue: 1,
            iconKey: 'bank',
          ),
        );
      });
      final container = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
      Future<void> settle() async {
        for (var i = 0; i < 10; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump(const Duration(milliseconds: 300));
        }
      }

      Future<void> tap(Finder finder) async {
        await tester.tap(finder);
        await settle();
      }

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: Consumer(
            builder: (context, ref, _) => MaterialApp.router(
              theme: AppTheme.light(),
              routerConfig: ref.watch(routerProvider),
            ),
          ),
        ),
      );
      await settle();

      await tap(find.byType(FloatingActionButton));
      await tap(find.text('Old money'));
      await tap(find.text(choice));
      await tester.enterText(find.byType(TextField).first, '10000');
      await tap(find.text('Choose person'));
      await tap(find.text('New person'));
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'Ali',
      );
      await tap(find.widgetWithText(TextButton, 'Add'));
      await tap(find.widgetWithText(FilledButton, 'Save'));

      expect(find.text('This record no longer exists.'), findsNothing);
      expect(
        find.text(choice == 'I lent' ? 'Still to collect' : 'Still to pay'),
        findsOneWidget,
      );

      // Back on Home the card is there too.
      container.read(routerProvider).go('/home');
      await settle();
      expect(find.text('Purana Hisab Kitab'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      await tester.pump(const Duration(seconds: 2));
      await tester.runAsync(db.close);
    });
  }
}
