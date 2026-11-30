import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hisaab/core/database/app_database.dart';
import 'package:hisaab/core/database/enums.dart';
import 'package:hisaab/features/oldmoney/data/old_money_repository.dart';
import 'package:hisaab/features/oldmoney/domain/old_models.dart';
import 'package:hisaab/features/people/data/person_repository.dart';
import 'package:hisaab/features/thirdparty/data/pass_repository.dart';
import 'package:hisaab/features/thirdparty/domain/pass_models.dart';

void main() {
  // Both lists are open at once on Home. Each must follow its own tables.
  test('old money and 3rd party lists both update while the app is open',
      () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final people = PersonRepository(db);
    final ali = await people.save(const PersonDraft(name: 'Ali'));
    final bilal = await people.save(const PersonDraft(name: 'Bilal'));

    var passes = <PassView>[];
    var old = <OldView>[];
    // The 3rd party list is watched first, as on Home.
    final a = PassRepository(db).watchViews().listen((v) => passes = v);
    final b = OldMoneyRepository(db).watchViews().listen((v) => old = v);
    addTearDown(a.cancel);
    addTearDown(b.cancel);
    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 200));
    await settle();

    await OldMoneyRepository(db).create(
      OldDraft(
        kind: OldKind.lent,
        personId: ali,
        amount: 1000,
        date: DateTime(2025),
        addToTotal: false,
      ),
    );
    await settle();
    expect(old, hasLength(1));

    await PassRepository(db).create(
      PassDraft(
        fromPersonId: ali,
        forPersonId: bilal,
        amount: 1000,
        date: DateTime(2026),
        throughMe: false,
      ),
    );
    await settle();
    expect(passes, hasLength(1));
  });
}
