/// Money that moved without using one of the user's accounts, so it has no
/// transaction, but Activity still has to show it.
class ActivityNote {
  const ActivityNote({
    required this.route,
    required this.date,
    required this.title,
    required this.subtitle,
    required this.amount,
  });

  /// The record it belongs to.
  final String route;
  final DateTime date;
  final String title;
  final String subtitle;
  final int amount;
}
