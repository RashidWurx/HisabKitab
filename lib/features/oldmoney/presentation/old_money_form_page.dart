import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/enums.dart';
import '../../../core/providers.dart';
import '../../../core/ui/pickers.dart';
import '../../../core/ui/widgets.dart';
import '../../../core/utils/money.dart';
import '../../ledger/data/ledger_service.dart';
import '../../people/presentation/person_picker.dart';
import '../../transactions/data/transaction_repository.dart';
import '../data/old_money_repository.dart';

/// Add or edit one old amount (lent or borrowed in the past).
class OldMoneyFormPage extends ConsumerStatefulWidget {
  const OldMoneyFormPage({super.key, this.kind, this.debtId});

  final OldKind? kind;
  final String? debtId;

  @override
  ConsumerState<OldMoneyFormPage> createState() => _OldMoneyFormPageState();
}

class _OldMoneyFormPageState extends ConsumerState<OldMoneyFormPage> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  late OldKind _kind = widget.kind ?? OldKind.lent;
  String? _personId;
  String? _accountId;
  bool _addToTotal = false;
  DateTime _date = DateUtils.dateOnly(DateTime.now());
  DateTime? _dueDate;

  /// Money has been returned: amount, date and account are fixed.
  bool _locked = false;
  bool _loaded = false;
  bool _saving = false;

  bool get _isEdit => widget.debtId != null;
  bool get _lent => _kind == OldKind.lent;

  @override
  void initState() {
    super.initState();
    if (_isEdit) {
      _load();
    } else {
      _loaded = true;
    }
  }

  Future<void> _load() async {
    final v = await ref.read(oldMoneyRepositoryProvider).view(widget.debtId!);
    if (v == null || !mounted) return;
    String? accountId;
    for (final e in v.entries) {
      if (e.kind == OldEntryKind.opening && e.transactionId != null) {
        accountId = (await ref
                .read(transactionRepositoryProvider)
                .get(e.transactionId!))
            ?.accountId;
      }
    }
    if (!mounted) return;
    setState(() {
      final d = v.debt;
      _kind = d.kind;
      _amount.text = Money.format(d.amount)
          .replaceFirst('Rs ', '')
          .replaceAll(',', '');
      _note.text = d.note ?? '';
      _personId = d.personId;
      _accountId = accountId;
      _addToTotal = v.addedToTotal;
      _date = d.date;
      _dueDate = d.dueDate;
      _locked = !v.isRewritable;
      _loaded = true;
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<DateTime?> _pickDay(DateTime? current) => showDatePicker(
    context: context,
    initialDate: current ?? DateUtils.dateOnly(DateTime.now()),
    firstDate: DateTime(2000),
    lastDate: DateTime(2100),
  );

  Future<void> _save() async {
    final amount = parseAmount(_amount.text) ?? 0;
    final personId = _personId;
    final problem = amount <= 0
        ? 'Enter an amount above 0.'
        : personId == null
        ? 'Choose a person.'
        : !_locked && _addToTotal && _accountId == null
        ? 'Choose an account.'
        : null;
    if (problem != null) {
      showMessage(context, problem);
      return;
    }
    // Taking more than the account holds: warn, allow.
    if (!_isEdit && _addToTotal && _lent) {
      final balances = LedgerService.accountTotals(
        ref.read(sourceBalancesProvider).value ?? const {},
      );
      if ((balances[_accountId] ?? 0) < amount) {
        final ok = await confirmDialog(
          context,
          title: 'Not enough money',
          message: 'This account does not have that much. Save it anyway?',
          confirmLabel: 'Save anyway',
        );
        if (!ok || !mounted) return;
      }
    }

    final draft = OldDraft(
      id: widget.debtId,
      kind: _kind,
      personId: personId!,
      amount: amount,
      date: _date,
      addToTotal: !_locked && _addToTotal,
      accountId: _accountId,
      dueDate: _dueDate,
      note: _note.text,
    );
    setState(() => _saving = true);
    try {
      final repo = ref.read(oldMoneyRepositoryProvider);
      if (_isEdit) {
        await repo.update(draft);
        if (mounted) context.pop();
      } else {
        final id = await repo.create(draft);
        if (mounted) {
          context.pop();
          context.push('/old-money/$id');
        }
      }
    } on LedgerException catch (e) {
      if (mounted) showMessage(context, e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final people = ref.watch(peopleProvider).value ?? const <PeopleData>[];
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    ref.watch(sourceBalancesProvider);
    if (!_loaded) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final person = people.where((p) => p.id == _personId).firstOrNull;
    final account = accounts.where((a) => a.id == _accountId).firstOrNull;
    final what = _lent ? 'Old money I lent' : 'Old money I borrowed';
    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? 'Edit old money' : what)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          if (_locked)
            InlineEmpty(
              Icons.lock_outline,
              'Money has been returned, so the amount ${Money.format(parseAmount(_amount.text) ?? 0)}, date and account are fixed.',
            )
          else
            AmountField(controller: _amount, autofocus: !_isEdit),
          const SizedBox(height: 16),
          PickerField(
            label: _lent ? 'Who owes me' : 'Whom I owe',
            iconKey: 'people',
            value: person?.name,
            placeholder: 'Choose person',
            onTap: () async {
              final r = await pickPerson(context, ref, selectedId: _personId);
              if (r != null) setState(() => _personId = r.value);
            },
          ),
          if (!_locked) ...[
            const SizedBox(height: 16),
            PickerField(
              label: _lent ? 'When I lent it' : 'When I borrowed it',
              leading: const Icon(Icons.today_outlined),
              value: DateFormat('d MMM y').format(_date),
              onTap: () async {
                final d = await _pickDay(_date);
                if (d != null) setState(() => _date = d);
              },
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('Add to total balance'),
              subtitle: Text(
                _addToTotal
                    ? (_lent
                          ? 'The amount is taken out of the account below now.'
                          : 'The amount is added to the account below now.')
                    : 'Only recorded in Purana Hisab Kitab. No balance changes.',
              ),
              value: _addToTotal,
              onChanged: (v) => setState(() => _addToTotal = v ?? false),
            ),
            if (_addToTotal) ...[
              const SizedBox(height: 8),
              PickerField(
                label: _lent ? 'Pay from account' : 'Receive into account',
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
          ],
          const SizedBox(height: 16),
          PickerField(
            label: 'Remind me on (optional)',
            leading: const Icon(Icons.notifications_none),
            value: _dueDate == null
                ? null
                : DateFormat('d MMM y').format(_dueDate!),
            placeholder: 'No reminder',
            onTap: () async {
              final d = await _pickDay(_dueDate);
              if (d != null) setState(() => _dueDate = d);
            },
          ),
          if (_dueDate != null)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => setState(() => _dueDate = null),
                child: const Text('Clear date'),
              ),
            ),
          const SizedBox(height: 16),
          TextField(
            controller: _note,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Note (optional)'),
          ),
        ],
      ),
      bottomNavigationBar: SaveBar(
        onPressed: _saving ? null : _save,
        label: _isEdit ? 'Save changes' : 'Save',
      ),
    );
  }
}
