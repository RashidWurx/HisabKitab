import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisaab/core/database/app_database.dart';
import 'package:hisaab/core/database/database_provider.dart';
import 'package:hisaab/core/database/enums.dart';
import 'package:hisaab/core/router/app_router.dart';
import 'package:hisaab/core/theme/app_theme.dart';
import 'package:hisaab/features/accounts/data/account_repository.dart';
import 'package:hisaab/features/dues/data/due_repository.dart';
import 'package:hisaab/features/oldmoney/data/old_money_repository.dart';
import 'package:hisaab/features/people/data/person_repository.dart';
import 'package:hisaab/features/settings/data/settings_repository.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('old money asks about the total; a percentage is worked out', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(780, 1700);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    final old = OldMoneyRepository(db);
    final dues = DueRepository(db);
    late String debt, due;
    await tester.runAsync(() async {
      await SettingsRepository(db).setBool(SettingKeys.onboardingDone, true);
      final bank = await AccountRepository(db).save(
        const AccountDraft(
          name: 'Bank',
          type: AccountType.bank,
          openingBalance: 0,
          colorValue: 1,
          iconKey: 'bank',
        ),
      );
      debt = await old.create(
        OldDraft(
          kind: OldKind.lent,
          personId: await PersonRepository(db).save(
            const PersonDraft(name: 'Ali'),
          ),
          amount: 1000000,
          date: DateTime(2025),
          addToTotal: false,
        ),
      );
      due = await dues.create(
        DueDraft(
          title: 'Commission',
          kind: DueKind.expectedIncome,
          totalAmount: 0,
          accountId: bank,
          dueDate: DateTime.now(),
          amountMode: AmountMode.percentage,
          percentBp: 4000,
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
    expect(find.text('Purana Hisab Kitab'), findsOneWidget); // Home card

    // Quick add -> Old money -> the two choices.
    await tester.tap(find.byType(FloatingActionButton));
    await settle();
    await tester.tap(find.text('Old money'));
    await settle();
    expect(find.text('I lent'), findsOneWidget);
    await tester.tap(find.text('I borrowed'));
    await settle();
    expect(find.text('Whom I owe'), findsOneWidget);
    expect(find.text('Receive into account'), findsNothing);
    await tester.tap(find.text('Add to total balance'));
    await settle();
    expect(find.text('Receive into account'), findsOneWidget);

    // A returned amount must answer the total balance question.
    container.read(routerProvider).go('/home');
    await settle();
    container.read(routerProvider).push('/old-money/$debt');
    await settle();
    await tester.tap(find.widgetWithText(FilledButton, 'Ali returned money'));
    await settle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await settle();
    expect(
      find.text('Choose whether to change your total balance.'),
      findsOneWidget,
    );
    await tester.tap(find.text('No, only record it'));
    await settle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await settle();
    await tester.runAsync(() async {
      expect((await old.view(debt))!.isOpen, isFalse);
      expect(await db.select(db.transactions).get(), isEmpty);
    });

    // Percentage: enter the total, the share is added.
    container.read(routerProvider).go('/home');
    await settle();
    container.read(routerProvider).push('/dues/$due');
    await settle();
    await tester.tap(find.text('Mark received'));
    await settle();
    await tester.enterText(find.byType(TextField), '20000');
    await settle();
    await tester.tap(find.text('Add Rs 8,000'));
    await settle();
    await tester.runAsync(() async {
      expect((await db.select(db.transactions).get()).single.amount, 800000);
    });

    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    await tester.pump(const Duration(seconds: 2));
    await tester.runAsync(db.close);
  });
}
