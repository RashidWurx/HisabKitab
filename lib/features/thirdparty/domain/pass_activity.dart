import '../../../core/database/app_database.dart';
import '../../../core/database/enums.dart';
import '../../transactions/data/transaction_repository.dart';
import '../../transactions/domain/activity_note.dart';
import 'pass_models.dart';

/// 3rd party money passed straight between two people, newest first, as far as
/// [filter] lets it through. Filtering by type, account, source or category
/// leaves these out, as they have none.
List<ActivityNote> directMoves(
  Iterable<PassView> views,
  List<PeopleData> people,
  TransactionFilter filter,
) {
  if (filter.types.isNotEmpty ||
      filter.accountId != null ||
      filter.sourceId != null ||
      filter.categoryId != null) {
    return const [];
  }
  String name(String id) =>
      people.where((p) => p.id == id).firstOrNull?.name ?? 'Someone';
  final search = filter.search.trim().toLowerCase();
  final out = <ActivityNote>[];
  for (final v in views) {
    final lender = v.pass.fromPersonId;
    final receiver = v.pass.forPersonId;
    if (filter.personId != null &&
        filter.personId != lender &&
        filter.personId != receiver) {
      continue;
    }
    for (final e in v.entries) {
      final lent = e.kind == PassEntryKind.lentDirect;
      if (!lent && e.kind != PassEntryKind.returnedDirect) continue;
      if (filter.from != null && e.date.isBefore(filter.from!)) continue;
      if (filter.to != null && !e.date.isBefore(filter.to!)) continue;
      final from = name(lent ? lender : receiver);
      final to = name(lent ? receiver : lender);
      final text = '$from $to ${e.note ?? ''}'.toLowerCase();
      if (search.isNotEmpty && !text.contains(search)) continue;
      out.add(
        ActivityNote(
          route: '/third-party/${v.pass.id}',
          date: e.date,
          title: '$from → $to',
          subtitle: '3rd party, directly · no account used',
          amount: e.amount,
        ),
      );
    }
  }
  out.sort((a, b) => b.date.compareTo(a.date));
  return out;
}
