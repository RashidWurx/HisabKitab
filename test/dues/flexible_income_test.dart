import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisaab/core/database/app_database.dart';
import 'package:hisaab/core/database/enums.dart';
import 'package:hisaab/features/accounts/data/account_repository.dart';
import 'package:hisaab/features/dues/data/due_repository.dart';
import 'package:hisaab/features/dues/domain/due_models.dart';
import 'package:hisaab/features/home/data/dashboard_service.dart';
import 'package:hisaab/features/ledger/data/ledger_service.dart';
import 'package:hisaab/features/notifications/domain/notification_models.dart';
import 'package:hisaab/features/transactions/data/transaction_repository.dart';

const rs = 100;

void main() {
  late AppDatabase db;
  late DueRepository dues;
  late String bank;
  final date = DateTime(2026, 12, 10);

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    dues = DueRepository(db);
    bank = await AccountRepository(db).save(
      const AccountDraft(
        name: 'Bank',
        type: AccountType.bank,
        openingBalance: 0,
        colorValue: 1,
        iconKey: 'bank',
      ),
    );
  });
  tearDown(() => db.close());

  Future<String> expect_(AmountMode mode, {int? percentBp}) => dues.create(
    DueDraft(
      title: 'Commission',
      kind: DueKind.expectedIncome,
      totalAmount: 0,
      accountId: bank,
      dueDate: date,
      amountMode: mode,
      percentBp: percentBp,
    ),
  );

  Future<int> inBank() async =>
      LedgerService.accountTotals(
        await LedgerService(db).sourceBalances(),
      )[bank] ??
      0;

  test('percent text and share', () {
    expect(formatPercent(4000), '40%');
    expect(formatPercent(1250), '12.5%');
    expect(formatPercent(5), '0.05%');
    expect(shareOf(20000 * rs, 4000), 8000 * rs);
    expect(shareOf(100, 3333), 33);
  });

  test('an unknown amount waits, then the first receipt completes it',
      () async {
    final id = await expect_(AmountMode.open);
    var v = (await dues.getView(id))!;
    expect(v.awaitingAmount, isTrue);
    expect(v.isOpen, isTrue);
    expect(v.awaitingLabel, 'Not decided');

    await dues.receiveFlexible(id, accountId: bank, amount: 7000 * rs);

    v = (await dues.getView(id))!;
    expect(v.status, DueStatus.settled);
    expect(v.total, 7000 * rs);
    expect(await inBank(), 7000 * rs);
    await expectLater(
      dues.receiveFlexible(id, accountId: bank, amount: rs),
      throwsA(isA<LedgerException>()),
    );
  });

  test('a percentage takes its share of the total entered', () async {
    final id = await expect_(AmountMode.percentage, percentBp: 4000);
    await expectLater(
      dues.receiveFlexible(id, accountId: bank),
      throwsA(isA<LedgerException>()),
    );

    await dues.receiveFlexible(id, accountId: bank, base: 20000 * rs);

    expect(await inBank(), 8000 * rs);
    final events = await db.select(db.dueEvents).get();
    expect(
      events.map((e) => e.note),
      contains('40% of Rs 20,000 = Rs 8,000'),
    );
  });

  test('removing or editing the receipt keeps the due consistent', () async {
    final id = await expect_(AmountMode.open);
    final tx = await dues.receiveFlexible(
      id,
      accountId: bank,
      amount: 7000 * rs,
    );
    await dues.editPayment(tx, amount: 6500 * rs);
    var v = (await dues.getView(id))!;
    expect((v.status, v.total), (DueStatus.settled, 6500 * rs));

    await dues.deletePayment(tx);
    v = (await dues.getView(id))!;
    expect(v.awaitingAmount, isTrue);
    expect(v.isOpen, isTrue);
    expect(await inBank(), 0);
  });

  test('it counts as overdue and reminds, but adds nothing to totals',
      () async {
    await expect_(AmountMode.percentage, percentBp: 1000);

    final summary = await DashboardService(db)
        .watchDueSummary(now: DateTime(2026, 12, 12))
        .first;
    expect((summary.toReceive, summary.overdueCount), (0, 1));

    final upcoming = await DashboardService(db)
        .watchUpcoming(now: DateTime(2026, 12, 9))
        .first;
    expect(upcoming.single.amount, isNull);

    final views = await dues.watchViews().first;
    final plan = planReminders(
      PlanInput(
        now: DateTime(2026, 12, 1),
        prefs: NotificationPrefs.defaults,
        dues: views,
      ),
    );
    expect(
      plan.first.body,
      'Commission: 10% share, expected tomorrow. Add the amount when you receive it.',
    );
  });

  test('only expected income can leave the amount open', () async {
    await expectLater(
      dues.create(
        DueDraft(
          title: 'x',
          kind: DueKind.borrowed,
          totalAmount: 0,
          accountId: bank,
          dueDate: date,
          amountMode: AmountMode.open,
        ),
      ),
      throwsA(isA<LedgerException>()),
    );
    await expectLater(
      expect_(AmountMode.percentage, percentBp: 20000),
      throwsA(isA<LedgerException>()),
    );
  });
}
