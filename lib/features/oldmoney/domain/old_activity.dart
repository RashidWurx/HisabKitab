import '../../../core/database/app_database.dart';
import '../../transactions/data/transaction_repository.dart';
import '../../transactions/domain/activity_note.dart';
import 'old_models.dart';

/// Old money returned without being added to an account, newest first, as far
/// as [filter] lets it through.
List<ActivityNote> oldMoneyNotes(
  Iterable<OldView> views,
  List<PeopleData> people,
  TransactionFilter filter,
) {
  if (filter.types.isNotEmpty ||
      filter.accountId != null ||
      filter.sourceId != null ||
      filter.categoryId != null) {
    return const [];
  }
  final search = filter.search.trim().toLowerCase();
  final out = <ActivityNote>[];
  for (final v in views) {
    if (filter.personId != null && filter.personId != v.debt.personId) {
      continue;
    }
    final name =
        people.where((p) => p.id == v.debt.personId).firstOrNull?.name ??
        'Someone';
    for (final e in v.settlements) {
      if (e.transactionId != null) continue;
      if (filter.from != null && e.date.isBefore(filter.from!)) continue;
      if (filter.to != null && !e.date.isBefore(filter.to!)) continue;
      final title = v.lent ? '$name returned old money' : 'Paid $name back';
      if (search.isNotEmpty &&
          !'$title ${e.note ?? ''}'.toLowerCase().contains(search)) {
        continue;
      }
      out.add(
        ActivityNote(
          route: '/old-money/${v.debt.id}',
          date: e.date,
          title: title,
          subtitle: 'Old money · not added to total balance',
          amount: e.amount,
        ),
      );
    }
  }
  return out..sort((a, b) => b.date.compareTo(a.date));
}
