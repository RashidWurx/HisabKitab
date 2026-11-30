import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/enums.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/pickers.dart';
import '../../../core/ui/widgets.dart';
import '../../../core/utils/money.dart';
import '../../ledger/data/ledger_service.dart';
import '../../transactions/data/transaction_repository.dart';
import '../domain/old_models.dart';
import 'old_money_page.dart';

/// One old amount: what is left, recording what came back, and the history.
class OldMoneyDetailPage extends ConsumerWidget {
  const OldMoneyDetailPage({super.key, required this.debtId});

  final String debtId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final views = ref.watch(oldViewsProvider).value;
    final people = ref.watch(peopleProvider).value ?? const <PeopleData>[];
    // Loaded for the account picker in the sheet.
    ref.watch(accountsProvider);
    ref.watch(sourceBalancesProvider);
    final v = views?.where((x) => x.debt.id == debtId).firstOrNull;
    if (v == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: views == null
              ? const CircularProgressIndicator()
              : const Text('This record no longer exists.'),
        ),
      );
    }
    final name = personName(people, v.debt.personId);
    final scheme = Theme.of(context).colorScheme;
    final date = DateFormat('d MMM y');
    return Scaffold(
      appBar: AppBar(
        title: Text(name),
        actions: [
          IconButton(
            tooltip: 'Edit',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => context.push('/old-money/$debtId/edit'),
          ),
          IconButton(
            tooltip: 'Delete',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final ok = await confirmDialog(
                context,
                title: 'Delete this record?',
                message:
                    'Its history is removed and any money it moved through your accounts is undone.',
                confirmLabel: 'Delete',
                destructive: true,
              );
              if (!ok || !context.mounted) return;
              final repo = ref.read(oldMoneyRepositoryProvider);
              context.pop();
              await repo.delete(debtId);
            },
          ),
        ],
      ),
      bottomNavigationBar: v.isOpen
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton(
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    useSafeArea: true,
                    builder: (_) => _SettleSheet(view: v, name: name),
                  ),
                  child: Text(v.lent ? '$name returned money' : 'I paid $name'),
                ),
              ),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          AppCard(
            child: Column(
              children: [
                InfoRow(
                  v.lent ? 'Still to collect' : 'Still to pay',
                  null,
                  valueWidget: MoneyText(
                    v.lent ? v.remaining : -v.remaining,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const Divider(),
                InfoRow(
                  v.lent ? 'Lent' : 'Borrowed',
                  Money.format(v.debt.amount),
                ),
                const Divider(),
                InfoRow(
                  v.lent ? 'Returned' : 'Paid back',
                  Money.format(v.returned),
                ),
                const Divider(),
                InfoRow('Date', date.format(v.debt.date)),
                if (v.debt.dueDate != null) ...[
                  const Divider(),
                  InfoRow('Reminder', date.format(v.debt.dueDate!)),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          InlineEmpty(
            Icons.info_outline,
            v.addedToTotal
                ? 'The original amount was added to your total balance.'
                : 'The original amount was not added to your total balance.',
          ),
          if (v.debt.note != null) ...[
            const SizedBox(height: 10),
            Text(v.debt.note!),
          ],
          const SectionTitle('History'),
          if (v.settlements.isEmpty)
            const InlineEmpty(
              Icons.history,
              'Nothing has been returned yet.',
            )
          else
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  for (final e in v.settlements)
                    ListTile(
                      title: Text(
                        '${v.lent ? 'Returned' : 'Paid'} ${Money.format(e.amount)}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        [
                          date.format(e.date),
                          e.transactionId == null
                              ? 'Not added to total'
                              : 'Added to total',
                          if (e.note != null) e.note!,
                        ].join(' · '),
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                      trailing: IconButton(
                        tooltip: 'Remove',
                        icon: const Icon(Icons.close),
                        onPressed: () async {
                          final ok = await confirmDialog(
                            context,
                            title: 'Remove this entry?',
                            message:
                                'Any money it moved through your account is undone.',
                            confirmLabel: 'Remove',
                            destructive: true,
                          );
                          if (ok) {
                            await ref
                                .read(oldMoneyRepositoryProvider)
                                .deleteEntry(e.id);
                          }
                        },
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Money returned: amount, then whether it belongs in the total balance.
class _SettleSheet extends ConsumerStatefulWidget {
  const _SettleSheet({required this.view, required this.name});

  final OldView view;
  final String name;

  @override
  ConsumerState<_SettleSheet> createState() => _SettleSheetState();
}

class _SettleSheetState extends ConsumerState<_SettleSheet> {
  late final TextEditingController _amount = TextEditingController(
    text: Money.format(widget.view.remaining)
        .replaceFirst('Rs ', '')
        .replaceAll(',', ''),
  );

  /// Asked every time; nothing is chosen for the user.
  bool? _addToTotal;
  String? _accountId;
  DateTime _date = DateUtils.dateOnly(DateTime.now());
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final add = _addToTotal;
    if (add == null) {
      setState(() => _error = 'Choose whether to change your total balance.');
      return;
    }
    // Paying more than the account holds: warn, allow.
    final amount = parseAmount(_amount.text) ?? 0;
    if (add && !widget.view.lent && _accountId != null) {
      final balances = LedgerService.accountTotals(
        ref.read(sourceBalancesProvider).value ?? const {},
      );
      if ((balances[_accountId] ?? 0) < amount) {
        final ok = await confirmDialog(
          context,
          title: 'Not enough money',
          message: 'This account does not have that much. Pay it anyway?',
          confirmLabel: 'Pay anyway',
        );
        if (!ok || !mounted) return;
      }
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(oldMoneyRepositoryProvider)
          .settle(
            widget.view.debt.id,
            amount: amount,
            addToTotal: add,
            accountId: add ? _accountId : null,
            date: _date,
          );
      if (mounted) Navigator.pop(context);
    } on LedgerException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final account = accounts.where((a) => a.id == _accountId).firstOrNull;
    final lent = widget.view.debt.kind == OldKind.lent;
    final colors = context.appColors;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              lent ? '${widget.name} returned money' : 'I paid ${widget.name}',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            AmountField(controller: _amount, autofocus: false),
            const SizedBox(height: 16),
            Text(
              lent
                  ? 'Add this money to your total balance?'
                  : 'Take this money out of your total balance?',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: Text(lent ? 'Yes, add it' : 'Yes, take it out'),
                  selected: _addToTotal == true,
                  onSelected: (_) => setState(() {
                    _addToTotal = true;
                    _error = null;
                  }),
                ),
                ChoiceChip(
                  label: const Text('No, only record it'),
                  selected: _addToTotal == false,
                  onSelected: (_) => setState(() {
                    _addToTotal = false;
                    _error = null;
                  }),
                ),
              ],
            ),
            if (_addToTotal == true) ...[
              const SizedBox(height: 16),
              PickerField(
                label: lent ? 'Receive into account' : 'Pay from account',
                iconKey: account?.iconKey,
                iconColor: account == null ? null : Color(account.colorValue),
                value: account?.name,
                placeholder: 'Choose account',
                onTap: () async {
                  final r = await pickAccount(
                    context,
                    ref,
                    selectedId: _accountId,
                  );
                  if (r?.value != null) {
                    setState(() => _accountId = r!.value);
                  }
                },
              ),
            ],
            const SizedBox(height: 16),
            PickerField(
              label: 'Date',
              leading: const Icon(Icons.today_outlined),
              value: DateFormat('d MMM y').format(_date),
              onTap: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: _date,
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                );
                if (d != null) setState(() => _date = d);
              },
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: colors.negative)),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: const Text('Save'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
