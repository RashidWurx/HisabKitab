import '../../../core/database/app_database.dart';
import '../../../core/database/enums.dart';
import '../../dues/domain/due_models.dart' show dateOnly;

/// "Purana hisab kitab": one old amount with its history.
class OldView {
  const OldView({required this.debt, required this.entries});

  final OldDebt debt;

  /// Newest first.
  final List<OldEntry> entries;

  bool get lent => debt.kind == OldKind.lent;

  Iterable<OldEntry> get settlements =>
      entries.where((e) => e.kind == OldEntryKind.settlement);

  /// Returned so far.
  int get returned => settlements.fold(0, (s, e) => s + e.amount);

  /// Still to collect (lent) or to pay (borrowed).
  int get remaining => debt.amount - returned;

  bool get isOpen => remaining > 0;

  /// True when adding the old amount moved money through an account.
  bool get addedToTotal =>
      entries.any((e) => e.kind == OldEntryKind.opening);

  /// Amount, date and "add to total" can change only before anything returns.
  bool get isRewritable => settlements.isEmpty;

  bool isOverdue(DateTime now) =>
      isOpen &&
      debt.dueDate != null &&
      dateOnly(now).isAfter(dateOnly(debt.dueDate!));
}

class OldSummary {
  const OldSummary({
    required this.openCount,
    required this.toCollect,
    required this.toPay,
  });

  final int openCount;
  final int toCollect;
  final int toPay;

  static const empty = OldSummary(openCount: 0, toCollect: 0, toPay: 0);

  factory OldSummary.of(Iterable<OldView> views) {
    var open = 0, collect = 0, pay = 0;
    for (final v in views) {
      if (!v.isOpen) continue;
      open++;
      if (v.lent) {
        collect += v.remaining;
      } else {
        pay += v.remaining;
      }
    }
    return OldSummary(openCount: open, toCollect: collect, toPay: pay);
  }
}
