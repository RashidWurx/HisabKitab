import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisaab/core/database/app_database.dart';
import 'package:hisaab/core/database/enums.dart';
import 'package:hisaab/features/accounts/data/account_repository.dart';
import 'package:hisaab/features/home/data/dashboard_service.dart';
import 'package:hisaab/features/ledger/data/ledger_service.dart';
import 'package:hisaab/features/notifications/domain/notification_models.dart';
import 'package:hisaab/features/oldmoney/data/old_money_repository.dart';
import 'package:hisaab/features/oldmoney/domain/old_activity.dart';
import 'package:hisaab/features/oldmoney/domain/old_models.dart';
import 'package:hisaab/features/people/data/person_repository.dart';
import 'package:hisaab/features/sources/data/source_repository.dart';
import 'package:hisaab/features/transactions/data/transaction_repository.dart';
import 'package:hisaab/features/transactions/domain/transaction_models.dart';

const rs = 100;

void main() {
  late AppDatabase db;
  late OldMoneyRepository repo;
  late String bank, job, ali;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    repo = OldMoneyRepository(db);
    job = await SourceRepository(db).save(
      const SourceDraft(name: 'Job', colorValue: 1, iconKey: 'work'),
    );
    bank = await AccountRepository(db).save(
      const AccountDraft(
        name: 'Bank',
        type: AccountType.bank,
        openingBalance: 0,
        colorValue: 1,
        iconKey: 'bank',
      ),
    );
    await TransactionRepository(db).save(
      TransactionInput(
        type: TransactionType.income,
        amount: 50000 * rs,
        accountId: bank,
        date: DateTime(2026, 11, 1),
        allocations: [AllocationInput(job, 50000 * rs)],
      ),
    );
    ali = await PersonRepository(db).save(const PersonDraft(name: 'Ali'));
  });
  tearDown(() => db.close());

  OldDraft draft({
    String? id,
    OldKind kind = OldKind.lent,
    int amount = 10000 * rs,
    bool add = true,
    DateTime? dueDate,
    String? note,
  }) => OldDraft(
    id: id,
    kind: kind,
    personId: ali,
    amount: amount,
    date: DateTime(2025, 1, 1),
    addToTotal: add,
    accountId: add ? bank : null,
    dueDate: dueDate,
    note: note,
  );

  Future<int> inBank() async => LedgerService.accountTotals(
    await LedgerService(db).sourceBalances(),
  )[bank]!;
  Future<int> fromJob() async =>
      LedgerService.sourceTotals(await LedgerService(db).sourceBalances())[job]!;

  Future<void> expectNotMineAsIncomeOrDue() async {
    final totals = await LedgerService(db)
        .watchPeriodTotals(DateRange.all)
        .first;
    expect((totals.moneyIn, totals.moneyOut), (50000 * rs, 0));
    final dues = await DashboardService(db).watchDueSummary().first;
    expect((dues.toPay, dues.toReceive), (0, 0));
  }

  test('unticked old money changes no balance', () async {
    final id = await repo.create(draft(add: false));
    expect(await inBank(), 50000 * rs);
    expect(OldSummary.of(await repo.views()).toCollect, 10000 * rs);

    await repo.settle(id, amount: 4000 * rs, addToTotal: false);
    expect(await inBank(), 50000 * rs);
    expect((await repo.view(id))!.remaining, 6000 * rs);

    // Still listed in Activity, although no account moved.
    final notes = oldMoneyNotes(
      await repo.views(),
      await db.select(db.people).get(),
      const TransactionFilter(),
    );
    expect(notes.single.amount, 4000 * rs);
  });

  test('ticked old lent money leaves the account and comes back', () async {
    final id = await repo.create(draft());
    expect(await inBank(), 40000 * rs);
    expect(await fromJob(), 40000 * rs);

    await repo.settle(
      id,
      amount: 10000 * rs,
      addToTotal: true,
      accountId: bank,
    );
    expect(await inBank(), 50000 * rs);
    // Back to the source it was taken from.
    expect(await fromJob(), 50000 * rs);
    expect((await repo.view(id))!.isOpen, isFalse);
    await expectNotMineAsIncomeOrDue();
  });

  test('ticked old borrowed money raises the total, paying lowers it',
      () async {
    final id = await repo.create(draft(kind: OldKind.borrowed));
    expect(await inBank(), 60000 * rs);

    await repo.settle(id, amount: 3000 * rs, addToTotal: true, accountId: bank);
    expect(await inBank(), 57000 * rs);
    await repo.settle(id, amount: 2000 * rs, addToTotal: false);
    expect(await inBank(), 57000 * rs);
    expect((await repo.view(id))!.remaining, 5000 * rs);
    expect(await fromJob(), 50000 * rs);
    await expectNotMineAsIncomeOrDue();
  });

  test('the choice at return time is independent of the first one', () async {
    final id = await repo.create(draft(add: false));
    await repo.settle(id, amount: 10000 * rs, addToTotal: true, accountId: bank);
    expect(await inBank(), 60000 * rs);
  });

  test('guards, corrections and deleting', () async {
    final id = await repo.create(draft());
    await repo.update(draft(id: id, add: false));
    expect(await inBank(), 50000 * rs);
    await repo.update(draft(id: id, amount: 8000 * rs));
    expect(await inBank(), 42000 * rs);

    Future<void> refused(Future<void> f) =>
        expectLater(f, throwsA(isA<LedgerException>()));
    await refused(repo.settle(id, amount: 9000 * rs, addToTotal: false));
    await refused(repo.settle(id, amount: rs, addToTotal: true));

    await repo.settle(id, amount: 1000 * rs, addToTotal: false);
    await refused(repo.update(draft(id: id, amount: 9000 * rs)));
    await repo.update(draft(id: id, amount: 8000 * rs, note: 'From 2025'));
    var v = (await repo.view(id))!;
    expect(v.entries, hasLength(2));
    expect(await inBank(), 42000 * rs);

    await repo.deleteEntry(v.settlements.single.id);
    v = (await repo.view(id))!;
    expect(v.remaining, 8000 * rs);
    await refused(repo.deleteEntry(v.entries.single.id));

    await expectLater(
      PersonRepository(db).delete(ali),
      throwsA(isA<BlockedDeleteException>()),
    );
    await repo.delete(id);
    expect(await inBank(), 50000 * rs);
    expect(await db.select(db.oldEntries).get(), isEmpty);
  });

  test('money moved now is dated today, even for a loan from long ago',
      () async {
    final id = await repo.create(draft()); // lent on 1 Jan 2025
    Future<Transaction> newest() async => (await TransactionRepository(
      db,
    ).watch(const TransactionFilter()).first).first;
    final today = DateTime.now();
    void movedToday(Transaction t) {
      expect(t.type, TransactionType.oldOut);
      expect(
        (t.date.year, t.date.month, t.date.day),
        (today.year, today.month, today.day),
      );
    }

    movedToday(await newest());
    await repo.update(draft(id: id, note: 'edited'));
    movedToday(await newest());
    expect((await repo.view(id))!.debt.date, DateTime(2025, 1, 1));
  });

  test('reminds on the date and shows in Upcoming', () async {
    await repo.create(draft(add: false, dueDate: DateTime(2026, 12, 10)));
    final people = await db.select(db.people).get();
    final plan = planReminders(
      PlanInput(
        now: DateTime(2026, 12, 1),
        prefs: NotificationPrefs.defaults,
        people: {for (final p in people) p.id: p},
        oldMoney: await repo.views(),
      ),
    );
    expect(plan.first.payload, startsWith('old:'));
    expect(
      plan.first.body,
      'Old money: collect Rs 10,000 from Ali. Due tomorrow.',
    );
    final upcoming = await DashboardService(db)
        .watchUpcoming(now: DateTime(2026, 12, 9))
        .first;
    expect(upcoming.single.kind, UpcomingKind.oldCollect);
    expect(upcoming.single.amount, 10000 * rs);
  });
}
