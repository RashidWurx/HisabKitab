import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/enums.dart';
import '../../../core/utils/money.dart';
import '../../transactions/data/held_allocations.dart';
import '../../transactions/data/transaction_repository.dart';
import '../../transactions/domain/transaction_models.dart';
import '../domain/old_models.dart';

/// Everything needed to add (or edit) an old amount.
class OldDraft {
  const OldDraft({
    this.id,
    required this.kind,
    required this.personId,
    required this.amount,
    required this.date,
    required this.addToTotal,
    this.accountId,
    this.dueDate,
    this.note,
  });

  final String? id;
  final OldKind kind;
  final String personId;
  final int amount;
  final DateTime date;

  /// Ticked: the money moves through [accountId] now. Unticked: it is only
  /// recorded here.
  final bool addToTotal;
  final String? accountId;
  final DateTime? dueDate;
  final String? note;
}

/// Old money. Movements the user adds to the total are real transactions
/// (`oldIn` / `oldOut`); they are never income, expense or dues.
class OldMoneyRepository {
  OldMoneyRepository(this._db) : _txs = TransactionRepository(_db);

  final AppDatabase _db;
  final TransactionRepository _txs;
  static const _uuid = Uuid();

  // ---- reading -------------------------------------------------------------

  /// Emits whenever the old money tables change.
  ///
  /// Drift shares one stream between queries with the same SQL and variables,
  /// whatever they read from, so [sql] must be unique in the whole app.
  Stream<void> _changes(String sql, [List<Variable> variables = const []]) =>
      _db
          .customSelect(
            sql,
            variables: variables,
            readsFrom: {_db.oldDebts, _db.oldEntries, _db.transactions},
          )
          .watch();

  Stream<List<OldView>> watchViews() =>
      _changes("SELECT 'old_money_list'").asyncMap((_) => views());

  /// One record, read fresh when first listened to (so a record saved a moment
  /// ago is found).
  Stream<OldView?> watchView(String id) => _changes(
    'SELECT ? AS old_money_record',
    [Variable(id)],
  ).asyncMap((_) => view(id));

  Future<List<OldView>> views() async {
    final debts = await (_db.select(
      _db.oldDebts,
    )..orderBy([(d) => OrderingTerm.desc(d.date)])).get();
    final entries =
        await (_db.select(_db.oldEntries)..orderBy([
              (e) => OrderingTerm.desc(e.date),
              (e) => OrderingTerm.desc(e.createdAt),
            ]))
            .get();
    return [
      for (final d in debts)
        OldView(
          debt: d,
          entries: [
            for (final e in entries)
              if (e.debtId == d.id) e,
          ],
        ),
    ];
  }

  Future<OldView?> view(String id) async =>
      (await views()).where((v) => v.debt.id == id).firstOrNull;

  /// The record an `oldIn` / `oldOut` transaction belongs to.
  Future<String?> debtIdForTransaction(String transactionId) async =>
      (await (_db.select(_db.oldEntries)
                ..where((e) => e.transactionId.equals(transactionId)))
              .getSingleOrNull())
          ?.debtId;

  // ---- writing -------------------------------------------------------------

  void _validate(OldDraft d) {
    if (d.amount <= 0) throw LedgerException('Amount must be above 0.');
    if (d.addToTotal && d.accountId == null) {
      throw LedgerException('Choose an account.');
    }
  }

  static String? _clean(String? s) =>
      (s == null || s.trim().isEmpty) ? null : s.trim();

  Future<String> create(OldDraft d) async {
    _validate(d);
    final id = d.id ?? _uuid.v4();
    await _db.transaction(() async {
      await _db
          .into(_db.oldDebts)
          .insert(
            OldDebtsCompanion.insert(
              id: id,
              personId: d.personId,
              kind: d.kind,
              amount: d.amount,
              date: d.date,
              dueDate: Value(d.dueDate),
              note: Value(_clean(d.note)),
              createdAt: DateTime.now(),
            ),
          );
      if (d.addToTotal) await _writeOpening(id, d);
    });
    return id;
  }

  /// Lent money leaves the account; borrowed money comes into it. The account
  /// changes now, so it is dated [movedOn] (today unless it already moved), not
  /// the long-ago date of the loan. That keeps it visible in Activity.
  Future<void> _writeOpening(String id, OldDraft d, {DateTime? movedOn}) =>
      _addEntry(
    id,
    OldEntryKind.opening,
    amount: d.amount,
    date: movedOn ?? DateTime.now(),
    accountId: d.accountId,
    incoming: d.kind == OldKind.borrowed,
  );

  /// Edits a record. Person, reminder date and note can always change. The
  /// kind never changes; the amount, date and "add to total" only before
  /// anything has been returned.
  Future<void> update(OldDraft d) async {
    _validate(d);
    final id = d.id!;
    await _db.transaction(() async {
      final old = await view(id);
      if (old == null) throw LedgerException('This record no longer exists.');
      if (!old.isRewritable && d.amount != old.debt.amount) {
        throw LedgerException(
          'The amount cannot change after money has been returned.',
        );
      }
      await (_db.update(_db.oldDebts)..where((x) => x.id.equals(id))).write(
        OldDebtsCompanion(
          personId: Value(d.personId),
          amount: Value(d.amount),
          date: Value(old.isRewritable ? d.date : old.debt.date),
          dueDate: Value(d.dueDate),
          note: Value(_clean(d.note)),
        ),
      );
      final fixed = OldDraft(
        id: id,
        kind: old.debt.kind,
        personId: d.personId,
        amount: d.amount,
        date: d.date,
        addToTotal: d.addToTotal,
        accountId: d.accountId,
      );
      if (old.isRewritable) {
        final movedOn = old.entries.firstOrNull?.date;
        await _deleteEntries(old.entries);
        if (d.addToTotal) {
          await _writeOpening(id, fixed, movedOn: movedOn);
        }
      } else if (d.personId != old.debt.personId) {
        // Keep Activity pointing at the right person.
        for (final e in old.entries) {
          if (e.transactionId == null) continue;
          await (_db.update(_db.transactions)
                ..where((t) => t.id.equals(e.transactionId!)))
              .write(
                TransactionsCompanion(
                  personId: Value(d.personId),
                  note: Value(await _label(d.personId, old.debt.kind)),
                ),
              );
        }
      }
    });
  }

  /// Records money returned: collected (lent) or paid (borrowed). With
  /// [addToTotal] it moves through [accountId]; without, only the old balance
  /// goes down.
  Future<void> settle(
    String id, {
    required int amount,
    required bool addToTotal,
    String? accountId,
    DateTime? date,
    String? note,
  }) => _db.transaction(() async {
    if (amount <= 0) throw LedgerException('Amount must be above 0.');
    final v = await view(id);
    if (v == null) throw LedgerException('This record no longer exists.');
    if (!v.isOpen) throw LedgerException('Nothing is left on this record.');
    if (amount > v.remaining) {
      throw LedgerException(
        'Only ${Money.format(v.remaining)} is remaining.',
      );
    }
    if (addToTotal && accountId == null) {
      throw LedgerException('Choose an account.');
    }
    await _addEntry(
      id,
      OldEntryKind.settlement,
      amount: amount,
      date: date ?? DateTime.now(),
      accountId: addToTotal ? accountId : null,
      incoming: v.lent,
      note: note,
    );
  });

  /// Removes one returned part (to fix a mistake).
  Future<void> deleteEntry(String entryId) => _db.transaction(() async {
    final e = await (_db.select(
      _db.oldEntries,
    )..where((x) => x.id.equals(entryId))).getSingleOrNull();
    if (e == null) return;
    if (e.kind == OldEntryKind.opening) {
      throw LedgerException(
        'This is the start of the record. Edit or delete the record instead.',
      );
    }
    await _deleteEntries([e]);
  });

  /// Deletes the record, its history and its account movements.
  Future<void> delete(String id) => _db.transaction(() async {
    final entries = await (_db.select(
      _db.oldEntries,
    )..where((e) => e.debtId.equals(id))).get();
    await _deleteEntries(entries);
    await (_db.delete(_db.oldDebts)..where((d) => d.id.equals(id))).go();
    await (_db.delete(
      _db.notificationLog,
    )..where((l) => l.payload.equals('old:$id'))).go();
  });

  // ---- helpers -------------------------------------------------------------

  Future<void> _deleteEntries(List<OldEntry> entries) async {
    for (final e in entries) {
      await (_db.delete(_db.oldEntries)..where((x) => x.id.equals(e.id))).go();
      if (e.transactionId != null) await _txs.delete(e.transactionId!);
    }
  }

  Future<String> _label(String personId, OldKind kind) async {
    final name = (await (_db.select(
      _db.people,
    )..where((p) => p.id.equals(personId))).getSingleOrNull())?.name;
    return '${kind == OldKind.lent ? 'Lent to' : 'Borrowed from'} ${name ?? '?'}';
  }

  /// Adds a history entry, with its transaction when [accountId] is given.
  Future<void> _addEntry(
    String debtId,
    OldEntryKind kind, {
    required int amount,
    required DateTime date,
    required String? accountId,
    required bool incoming,
    String? note,
  }) async {
    String? txId;
    if (accountId != null) {
      final debt = await (_db.select(
        _db.oldDebts,
      )..where((d) => d.id.equals(debtId))).getSingle();
      txId = await _txs.save(
        TransactionInput(
          type: incoming ? TransactionType.oldIn : TransactionType.oldOut,
          amount: amount,
          accountId: accountId,
          personId: debt.personId,
          date: date,
          note: await _label(debt.personId, debt.kind),
          allocations: await recordAllocations(
            _db,
            net: await recordNetBySource(
              _db,
              entriesTable: 'old_entries',
              ownerColumn: 'debt_id',
              recordId: debtId,
            ),
            accountId: accountId,
            amount: amount,
            incoming: incoming,
          ),
        ),
      );
    }
    await _db
        .into(_db.oldEntries)
        .insert(
          OldEntriesCompanion.insert(
            id: _uuid.v4(),
            debtId: debtId,
            kind: kind,
            amount: amount,
            date: date,
            transactionId: Value(txId),
            note: Value(_clean(note)),
            createdAt: DateTime.now(),
          ),
        );
  }
}
