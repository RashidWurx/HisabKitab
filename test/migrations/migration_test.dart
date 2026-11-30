import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisaab/core/database/app_database.dart';
import 'package:hisaab/core/database/enums.dart';

import '../generated_migrations/schema.dart';

void main() {
  late SchemaVerifier verifier;

  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  test('upgrading from v1 keeps data and fills the subscription anchor day',
      () async {
    final schema = await verifier.schemaAt(1);
    final due = DateTime(2026, 12, 25, 12).millisecondsSinceEpoch ~/ 1000;
    final created = DateTime(2026, 1, 1).millisecondsSinceEpoch ~/ 1000;
    schema.rawDatabase.execute(
      "INSERT INTO accounts (id, name, created_at) VALUES ('a', 'Meezan', $created)",
    );
    schema.rawDatabase.execute(
      "INSERT INTO subscriptions (id, name, amount, billing_unit, next_due_date, account_id, created_at) "
      "VALUES ('s', 'Spotify', 110000, 'month', $due, 'a', $created)",
    );

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, db.schemaVersion);
    final rows = await db
        .customSelect('SELECT name, anchor_day FROM subscriptions')
        .get();
    expect(rows.single.read<String>('name'), 'Spotify');
    expect(rows.single.read<int>('anchor_day'), 25);
    final accounts = await db.select(db.accounts).get();
    expect(accounts.single.name, 'Meezan');
    await db.close();
  });

  test('upgrading from v2 adds the notification log and keeps data', () async {
    final schema = await verifier.schemaAt(2);
    final created = DateTime(2026, 1, 1).millisecondsSinceEpoch ~/ 1000;
    schema.rawDatabase.execute(
      "INSERT INTO accounts (id, name, created_at) VALUES ('a', 'Meezan', $created)",
    );
    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, db.schemaVersion);
    expect((await db.select(db.accounts).get()).single.name, 'Meezan');
    expect(await db.select(db.notificationLog).get(), isEmpty);
    await db.close();
  });
  test('upgrading from v3 adds 3rd party money and keeps data', () async {
    final schema = await verifier.schemaAt(3);
    final created = DateTime(2026, 1, 1).millisecondsSinceEpoch ~/ 1000;
    schema.rawDatabase.execute(
      "INSERT INTO accounts (id, name, created_at) VALUES ('a', 'Meezan', $created)",
    );
    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, db.schemaVersion);
    expect((await db.select(db.accounts).get()).single.name, 'Meezan');
    expect(await db.select(db.passThroughs).get(), isEmpty);
    expect(await db.select(db.passEntries).get(), isEmpty);
    await db.close();
  });
  test('upgrading from v4 keeps dues as fixed and adds old money', () async {
    final schema = await verifier.schemaAt(4);
    final at = DateTime(2026, 1, 1).millisecondsSinceEpoch ~/ 1000;
    schema.rawDatabase.execute(
      "INSERT INTO accounts (id, name, created_at) VALUES ('a', 'Meezan', $at)",
    );
    schema.rawDatabase.execute(
      "INSERT INTO dues (id, title, kind, total_amount, account_id, original_due_date, current_due_date, created_at) "
      "VALUES ('d', 'Salary', 'expectedIncome', 500000, 'a', $at, $at, $at)",
    );
    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, db.schemaVersion);
    final due = (await db.select(db.dues).get()).single;
    expect(due.amountMode, AmountMode.fixed);
    expect(due.totalAmount, 500000);
    expect(await db.select(db.oldDebts).get(), isEmpty);
    expect(await db.select(db.oldEntries).get(), isEmpty);
    await db.close();
  });
}
