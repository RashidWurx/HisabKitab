import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/seed.dart';
import '../../ledger/data/ledger_service.dart';
import '../domain/transaction_models.dart';

/// What one record (a 3rd party or an old-money record) has moved so far, per
/// source: positive = money it brought in still sits in that source,
/// negative = the user's own money from that source has gone out for it.
///
/// [entriesTable] is the record's history table and [ownerColumn] its link to
/// the record; both are fixed names from this code, never user input.
Future<Map<String, int>> recordNetBySource(
  AppDatabase db, {
  required String entriesTable,
  required String ownerColumn,
  required String recordId,
}) async {
  final rows = await db
      .customSelect(
        '''
SELECT a.source_id AS source_id,
       SUM(CASE WHEN t.type IN ('passIn','oldIn') THEN a.amount
                ELSE -a.amount END) AS net
  FROM $entriesTable e
  JOIN transactions t ON t.id = e.transaction_id
  JOIN transaction_allocations a ON a.transaction_id = t.id
 WHERE e.$ownerColumn = ? GROUP BY a.source_id
''',
        variables: [Variable(recordId)],
      )
      .get();
  return {
    for (final r in rows) r.read<String>('source_id'): r.read<int>('net'),
  };
}

/// Which source tags a record's movement of [amount] through [accountId].
/// Money coming in first returns to sources the user's own money came from,
/// the rest is "Other money". Money going out uses the record's own money in
/// that account first, then the user's biggest sources there.
Future<List<AllocationInput>> recordAllocations(
  AppDatabase db, {
  required Map<String, int> net,
  required String accountId,
  required int amount,
  required bool incoming,
}) async {
  final out = <String, int>{};
  var left = amount;
  void take(String source, int upTo) {
    final n = upTo < left ? upTo : left;
    if (n <= 0) return;
    out[source] = (out[source] ?? 0) + n;
    left -= n;
  }

  if (incoming) {
    final owed = net.entries.where((e) => e.value < 0).toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    for (final e in owed) {
      take(e.key, -e.value);
    }
  } else {
    final balances = LedgerService.sourcesInAccount(
      await LedgerService(db).sourceBalances(),
      accountId,
    );
    for (final e in net.entries) {
      final here = balances[e.key] ?? 0;
      if (e.value <= 0 || here <= 0) continue;
      take(e.key, e.value < here ? e.value : here);
    }
    final own = balances.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    for (final e in own) {
      take(e.key, e.value - (out[e.key] ?? 0));
    }
  }
  // Anything left is "Other money" (going out, it drops below zero).
  take(otherMoneySourceId, left);
  return [for (final e in out.entries) AllocationInput(e.key, e.value)];
}
