import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/database/app_database.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/widgets.dart';
import '../../../core/utils/money.dart';
import '../domain/old_models.dart';
import 'old_money_chooser.dart';

/// "Purana hisab kitab": old amounts, open first, then settled.
class OldMoneyPage extends ConsumerWidget {
  const OldMoneyPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final views = ref.watch(oldViewsProvider).value ?? const <OldView>[];
    final summary = ref.watch(oldSummaryProvider);
    final people = ref.watch(peopleProvider).value ?? const <PeopleData>[];
    final lent = views.where((v) => v.isOpen && v.lent).toList();
    final borrowed = views.where((v) => v.isOpen && !v.lent).toList();
    final done = views.where((v) => !v.isOpen).toList();
    List<Widget> tiles(List<OldView> list) => [
      for (final v in list) OldTile(v, personName(people, v.debt.personId)),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Purana Hisab Kitab')),
      floatingActionButton: FloatingActionButton.extended(
        shape: const StadiumBorder(),
        heroTag: 'add-old',
        onPressed: () => showOldMoneyChooser(context),
        icon: const Icon(Icons.add),
        label: const Text('Add'),
      ),
      body: views.isEmpty
          ? EmptyState(
              icon: Icons.history,
              title: 'No old money yet',
              message:
                  'Add money you lent or borrowed in the past and keep track until it is returned.',
              actionLabel: 'Add old money',
              onAction: () => showOldMoneyChooser(context),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
              children: [
                AppCard(
                  child: Column(
                    children: [
                      InfoRow(
                        'To collect',
                        null,
                        valueWidget: MoneyText(summary.toCollect, style: _big),
                      ),
                      const Divider(),
                      InfoRow(
                        'To pay',
                        null,
                        valueWidget: MoneyText(-summary.toPay, style: _big),
                      ),
                    ],
                  ),
                ),
                if (lent.isNotEmpty) ...[
                  const SectionTitle('Lent (they owe me)'),
                  ...tiles(lent),
                ],
                if (borrowed.isNotEmpty) ...[
                  const SectionTitle('Borrowed (I owe them)'),
                  ...tiles(borrowed),
                ],
                if (done.isNotEmpty) ...[
                  const SectionTitle('Settled'),
                  ...tiles(done),
                ],
              ],
            ),
    );
  }
}

const _big = TextStyle(fontSize: 18, fontWeight: FontWeight.w800);

String personName(List<PeopleData> people, String id) =>
    people.where((p) => p.id == id).firstOrNull?.name ?? 'Someone';

/// One old record in a list.
class OldTile extends StatelessWidget {
  const OldTile(this.view, this.name, {super.key});

  final OldView view;
  final String name;

  @override
  Widget build(BuildContext context) {
    final v = view;
    final scheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        onTap: () => context.push('/old-money/${v.debt.id}'),
        child: Row(
          children: [
            InitialsAvatar(name, size: 42),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    '${v.lent ? 'Lent' : 'Borrowed'} ${Money.format(v.debt.amount)} · ${DateFormat('d MMM y').format(v.debt.date)}',
                    style: TextStyle(
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if (v.isOverdue(DateTime.now()))
                    Text(
                      'Reminder date passed',
                      style: TextStyle(fontSize: 13, color: colors.negative),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (v.isOpen)
              MoneyText(v.lent ? v.remaining : -v.remaining, style: _big)
            else
              StatusChip('Settled', color: colors.settled),
          ],
        ),
      ),
    );
  }
}
