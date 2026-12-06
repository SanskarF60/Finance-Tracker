import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/utils/money_input_parser.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/services/accounting_engine.dart';

/// Optional modal bottom sheet for explicit advanced double-entry accounting
/// operations (asset purchase, loan, owner equity, receivable, payable).
class AdvancedAccountingSheet extends ConsumerStatefulWidget {
  const AdvancedAccountingSheet({super.key});

  static Future<void> show(BuildContext context) {
    return AppBottomSheet.show<void>(
      context,
      title: 'Advanced Accounting Entry',
      child: const AdvancedAccountingSheet(),
    );
  }

  @override
  ConsumerState<AdvancedAccountingSheet> createState() =>
      _AdvancedAccountingSheetState();
}

class _AdvancedAccountingSheetState
    extends ConsumerState<AdvancedAccountingSheet> {
  final _amountController = TextEditingController();
  final _memoController = TextEditingController();

  AccountingOperationType _operation = AccountingOperationType.assetAcquisition;
  String? _primaryAccountId;
  String? _secondaryAccountId;
  String? _contactId;
  DateTime _entryDate = DateTime.now().toUtc();
  bool _initialized = false;
  bool _isSaving = false;
  String? _amountError;
  String? _formError;

  @override
  void dispose() {
    _amountController.dispose();
    _memoController.dispose();
    super.dispose();
  }

  void _init(FinanceState state) {
    if (_initialized) return;
    _initialized = true;
    final active = state.accounts.where((a) => !a.isArchived).toList();
    if (active.isNotEmpty) {
      _primaryAccountId = active.first.id;
      if (active.length > 1) {
        _secondaryAccountId = active[1].id;
      }
    }
  }

  bool get _needsSecondary =>
      _operation == AccountingOperationType.assetAcquisition ||
      _operation == AccountingOperationType.loanReceived ||
      _operation == AccountingOperationType.loanRepayment;

  bool get _supportsContact =>
      _operation == AccountingOperationType.receivableRecorded ||
      _operation == AccountingOperationType.payableRecorded;

  Future<void> _pickContact(FinanceState state) async {
    final activeContacts = state.contacts.where((c) => !c.isArchived).toList();
    final chosen = await AppBottomSheet.show<String>(
      context,
      title: 'Select Person / Vendor',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: const Text('None'),
            onTap: () => Navigator.of(context).pop(''),
          ),
          ...activeContacts.map(
            (c) => ListTile(
              title: Text(c.name),
              trailing: c.id == _contactId
                  ? Icon(
                      Icons.check_rounded,
                      color: Theme.of(context).colorScheme.primary,
                    )
                  : null,
              onTap: () => Navigator.of(context).pop(c.id),
            ),
          ),
        ],
      ),
    );
    if (chosen != null && mounted) {
      setState(() => _contactId = chosen.isEmpty ? null : chosen);
    }
  }

  Future<void> _pickOperation() async {
    final chosen = await AppBottomSheet.show<AccountingOperationType>(
      context,
      title: 'Operation Type',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: AccountingOperationType.values
            .map(
              (op) => ListTile(
                title: Text(op.label),
                trailing: op == _operation
                    ? Icon(
                        Icons.check_rounded,
                        color: Theme.of(context).colorScheme.primary,
                      )
                    : null,
                onTap: () => Navigator.of(context).pop(op),
              ),
            )
            .toList(),
      ),
    );
    if (chosen != null && mounted) {
      setState(() {
        _operation = chosen;
        _formError = null;
      });
    }
  }

  Future<void> _pickAccount(
    FinanceState state, {
    required bool isSecondary,
  }) async {
    final active = state.accounts.where((a) => !a.isArchived).toList();
    final currentId = isSecondary ? _secondaryAccountId : _primaryAccountId;
    final chosen = await AppBottomSheet.show<Account>(
      context,
      title: isSecondary ? 'Target / Counter Account' : 'Primary Account',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: active
            .map(
              (acc) => ListTile(
                title: Text(acc.name),
                subtitle: Text(acc.type.name.toUpperCase()),
                trailing: acc.id == currentId
                    ? Icon(
                        Icons.check_rounded,
                        color: Theme.of(context).colorScheme.primary,
                      )
                    : null,
                onTap: () => Navigator.of(context).pop(acc),
              ),
            )
            .toList(),
      ),
    );
    if (chosen != null && mounted) {
      setState(() {
        if (isSecondary) {
          _secondaryAccountId = chosen.id;
        } else {
          _primaryAccountId = chosen.id;
        }
        _formError = null;
      });
    }
  }

  Future<void> _submit(FinanceState state) async {
    if (_isSaving) return;
    final amountMinor = MoneyInputParser.tryParseMinor(_amountController.text);
    setState(() {
      _amountError = (amountMinor == null || amountMinor <= 0)
          ? 'Enter a valid positive amount.'
          : null;
      _formError = null;
    });
    if (_amountError != null || amountMinor == null) return;

    if (_primaryAccountId == null) {
      setState(() => _formError = 'Select a primary account.');
      return;
    }
    if (_needsSecondary && _secondaryAccountId == null) {
      setState(() => _formError = 'Select a counter account.');
      return;
    }
    if (_needsSecondary && _secondaryAccountId == _primaryAccountId) {
      setState(() => _formError = 'Primary and counter accounts must differ.');
      return;
    }

    setState(() => _isSaving = true);
    try {
      final primary = state.accounts.firstWhere(
        (a) => a.id == _primaryAccountId,
      );
      await ref
          .read(financeStateProvider.notifier)
          .postAdvancedAccountingOperation(
            operationType: _operation,
            primaryAccountId: _primaryAccountId!,
            secondaryAccountId: _needsSecondary ? _secondaryAccountId : null,
            contactId: _supportsContact ? _contactId : null,
            amountMinor: amountMinor,
            currencyCode: primary.currencyCode,
            entryDate: _entryDate,
            memo: _memoController.text.trim().isEmpty
                ? null
                : _memoController.text.trim(),
          );
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) setState(() => _formError = '$e');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(financeStateProvider).asData?.value;
    if (state == null) {
      return const Center(child: CircularProgressIndicator());
    }
    _init(state);

    final accountMap = {for (final a in state.accounts) a.id: a};
    final primaryAcc = _primaryAccountId != null
        ? accountMap[_primaryAccountId!]
        : null;
    final secondaryAcc = _secondaryAccountId != null
        ? accountMap[_secondaryAccountId!]
        : null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_formError != null) ...[
          AppStatusBadge(
            label: _formError!,
            tone: StatusTone.expense,
            icon: Icons.error_outline_rounded,
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        AppSelectorField(
          label: 'Operation',
          valueText: _operation.label,
          leadingIcon: Icons.account_balance_outlined,
          enabled: !_isSaving,
          onTap: _pickOperation,
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          controller: _amountController,
          label: 'Amount',
          errorText: _amountError,
          enabled: !_isSaving,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        const SizedBox(height: AppSpacing.md),
        AppSelectorField(
          label: _needsSecondary ? 'Primary / Cash Account' : 'Account',
          valueText: primaryAcc?.name,
          leadingIcon: Icons.account_balance_wallet_outlined,
          enabled: !_isSaving,
          onTap: () => _pickAccount(state, isSecondary: false),
        ),
        if (_needsSecondary) ...[
          const SizedBox(height: AppSpacing.md),
          AppSelectorField(
            label: _operation == AccountingOperationType.assetAcquisition
                ? 'Asset Account'
                : 'Loan / Liability Account',
            valueText: secondaryAcc?.name,
            leadingIcon: Icons.swap_horiz_rounded,
            enabled: !_isSaving,
            onTap: () => _pickAccount(state, isSecondary: true),
          ),
        ],
        if (_supportsContact) ...[
          const SizedBox(height: AppSpacing.md),
          AppSelectorField(
            label: 'Person / Vendor (optional)',
            valueText: state.contacts
                .cast<Contact?>()
                .firstWhere((c) => c?.id == _contactId, orElse: () => null)
                ?.name,
            placeholder: 'None',
            leadingIcon: Icons.person_outline_rounded,
            enabled: !_isSaving,
            onTap: () => _pickContact(state),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        AppSelectorField(
          label: 'Entry Date',
          valueText: DateFormat.yMMMd().format(_entryDate.toLocal()),
          leadingIcon: Icons.calendar_today_outlined,
          enabled: !_isSaving,
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: _entryDate.toLocal(),
              firstDate: DateTime(2000),
              lastDate: DateTime(DateTime.now().year + 5),
            );
            if (picked != null && mounted) {
              setState(() {
                _entryDate = DateTime.utc(
                  picked.year,
                  picked.month,
                  picked.day,
                );
              });
            }
          },
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          controller: _memoController,
          label: 'Memo (optional)',
          enabled: !_isSaving,
        ),
        const SizedBox(height: AppSpacing.xl),
        AppPrimaryButton(
          label: 'Post Balanced Entry',
          isFullWidth: true,
          isLoading: _isSaving,
          onPressed: () => _submit(state),
        ),
      ],
    );
  }
}
