import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/enums.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/pickers.dart';
import '../../../core/ui/widgets.dart';
import '../../../core/utils/money.dart';
import '../../transactions/data/transaction_repository.dart';
import '../domain/due_models.dart';
import 'due_widgets.dart';

/// "Received" for expected income whose amount was not fixed: enter what came
/// in (or the total, for a percentage). Returns true if it was saved.
class FlexibleReceiveSheet extends ConsumerStatefulWidget {
  const FlexibleReceiveSheet({super.key, required this.view});

  final DueView view;

  @override
  ConsumerState<FlexibleReceiveSheet> createState() =>
      _FlexibleReceiveSheetState();
}

class _FlexibleReceiveSheetState extends ConsumerState<FlexibleReceiveSheet> {
  /// The amount received, or the total a percentage is taken from.
  final _entry = TextEditingController();
  late String _accountId = widget.view.due.accountId;
  DateTime _date = DateUtils.dateOnly(DateTime.now());
  String? _error;
  bool _saving = false;

  bool get _percent => widget.view.due.amountMode == AmountMode.percentage;

  @override
  void dispose() {
    _entry.dispose();
    super.dispose();
  }

  int get _received {
    final typed = parseAmount(_entry.text) ?? 0;
    return _percent ? shareOf(typed, widget.view.due.percentBp ?? 0) : typed;
  }

  Future<void> _save() async {
    final typed = parseAmount(_entry.text) ?? 0;
    if (_received <= 0) {
      setState(
        () => _error = _percent
            ? 'Enter the total amount.'
            : 'Enter the amount you received.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(dueRepositoryProvider)
          .receiveFlexible(
            widget.view.due.id,
            accountId: _accountId,
            amount: _percent ? null : typed,
            base: _percent ? typed : null,
            date: _date,
          );
      if (mounted) Navigator.pop(context, true);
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
    ref.watch(sourceBalancesProvider);
    final account = accounts.where((a) => a.id == _accountId).firstOrNull;
    final colors = context.appColors;
    final percent = widget.view.due.percentBp ?? 0;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Received: ${widget.view.due.title}',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            AmountField(
              controller: _entry,
              label: _percent
                  ? 'Total amount (your ${formatPercent(percent)} is worked out from it)'
                  : 'Amount you received',
              onChanged: (_) => setState(() => _error = null),
            ),
            if (_percent) ...[
              const SizedBox(height: 12),
              InfoRow(
                'Your ${formatPercent(percent)}',
                null,
                valueWidget: MoneyText(
                  _received,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            PickerField(
              label: 'Into account',
              iconKey: account?.iconKey,
              iconColor: account == null ? null : Color(account.colorValue),
              value: account?.name,
              onTap: () async {
                final r = await pickAccount(
                  context,
                  ref,
                  selectedId: _accountId,
                );
                if (r?.value != null) setState(() => _accountId = r!.value!);
              },
            ),
            const SizedBox(height: 16),
            PickerField(
              label: 'Date',
              leading: const Icon(Icons.calendar_today_outlined),
              value: formatDate(_date),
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
            const SizedBox(height: 12),
            Text(
              'This completes the expected cash in.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: colors.negative)),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(
                  _received > 0
                      ? 'Add ${Money.format(_received)}'
                      : 'Add amount',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
