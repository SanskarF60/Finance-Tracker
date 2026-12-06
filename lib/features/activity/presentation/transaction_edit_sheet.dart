import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/utils/money_input_parser.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/domain/value_objects/domain_validation.dart';
import 'package:my_expense_book/features/contacts/presentation/contact_form_sheet.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_selector_sheet.dart';
import 'package:uuid/uuid.dart';

/// Modal bottom sheet for editing or duplicating an existing [Transaction].
class TransactionEditSheet extends ConsumerStatefulWidget {
  const TransactionEditSheet({
    required this.initialTransaction,
    this.isDuplicate = false,
    super.key,
  });

  final Transaction initialTransaction;
  final bool isDuplicate;

  static Future<Transaction?> show(
    BuildContext context, {
    required Transaction initialTransaction,
    bool isDuplicate = false,
  }) {
    return AppBottomSheet.show<Transaction>(
      context,
      title: isDuplicate ? 'Duplicate Transaction' : 'Edit Transaction',
      child: TransactionEditSheet(
        initialTransaction: initialTransaction,
        isDuplicate: isDuplicate,
      ),
    );
  }

  @override
  ConsumerState<TransactionEditSheet> createState() =>
      _TransactionEditSheetState();
}

class _TransactionEditSheetState extends ConsumerState<TransactionEditSheet> {
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;
  late final TextEditingController _referenceController;

  late TransactionType _type;
  String? _ledgerId;
  late String _accountId;
  String? _destinationAccountId;
  String? _contactId;
  late DateTime _transactionDate;

  String? _amountError;
  String? _formError;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final tx = widget.initialTransaction;
    _type = tx.type == TransactionType.adjustment
        ? TransactionType.expense
        : tx.type;
    _amountController = TextEditingController(
      text: MoneyInputParser.formatEditable(tx.amountMinor),
    );
    _noteController = TextEditingController(text: tx.note ?? '');
    _referenceController = TextEditingController(
      text: tx.referenceNumber ?? '',
    );
    _ledgerId = tx.ledgerId;
    _accountId = tx.accountId;
    _destinationAccountId = tx.destinationAccountId;
    _contactId = tx.contactId;
    _transactionDate = widget.isDuplicate
        ? DateTime.now().toUtc()
        : tx.transactionDate;
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    _referenceController.dispose();
    super.dispose();
  }

  Future<void> _pickContact(FinanceState state) async {
    FocusScope.of(context).unfocus();
    final activeContacts = state.contacts.where((c) => !c.isArchived).toList();

    final chosen = await AppBottomSheet.show<String>(
      context,
      title: 'Select Contact',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.person_off_outlined),
            title: const Text('None'),
            onTap: () => Navigator.of(context).pop(''),
          ),
          ListTile(
            leading: const Icon(Icons.person_add_alt_1_rounded),
            title: const Text('Add New Contact'),
            onTap: () => Navigator.of(context).pop('__add__'),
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
    if (chosen == '__add__' && mounted) {
      final created = await ContactFormSheet.show(context);
      if (created != null && mounted) {
        setState(() => _contactId = created.id);
      }
      return;
    }
    if (chosen != null && mounted) {
      setState(() => _contactId = chosen.isEmpty ? null : chosen);
    }
  }

  Future<void> _pickLedger(FinanceState state) async {
    final targetType = _type == TransactionType.income
        ? LedgerType.income
        : LedgerType.expense;
    final chosen = await LedgerSelectorSheet.show(
      context,
      title: 'Select Ledger',
      typeFilter: targetType,
      selectedLedgerId: _ledgerId,
    );
    if (chosen != null && mounted) {
      setState(() {
        _ledgerId = chosen.id;
        _formError = null;
      });
    }
  }

  Future<void> _pickAccount(
    FinanceState state, {
    required bool isDestination,
  }) async {
    final activeAccounts = state.accounts.where((a) => !a.isArchived).toList();
    final chosen = await AppBottomSheet.show<Account>(
      context,
      title: isDestination ? 'Destination Account' : 'Source Account',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: activeAccounts
            .map(
              (acc) => ListTile(
                title: Text(acc.name),
                subtitle: Text(acc.type.displayLabel),
                trailing:
                    acc.id ==
                        (isDestination ? _destinationAccountId : _accountId)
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
        if (isDestination) {
          _destinationAccountId = chosen.id;
        } else {
          _accountId = chosen.id;
        }
        _formError = null;
      });
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _transactionDate.toLocal(),
      firstDate: DateTime(1990),
      lastDate: DateTime(now.year + 5),
    );
    if (picked != null && mounted) {
      setState(() {
        _transactionDate = DateTime.utc(picked.year, picked.month, picked.day);
      });
    }
  }

  Future<void> _submit(FinanceState state) async {
    final amountMinor = MoneyInputParser.tryParseMinor(_amountController.text);
    setState(() {
      _amountError = (amountMinor == null || amountMinor <= 0)
          ? 'Enter a valid amount greater than zero.'
          : null;
      _formError = null;
    });
    if (_amountError != null || amountMinor == null) return;

    if (_type == TransactionType.transfer) {
      if (_destinationAccountId == null) {
        setState(() => _formError = 'Select a destination account.');
        return;
      }
      if (_destinationAccountId == _accountId) {
        setState(() => _formError = 'Source and destination must differ.');
        return;
      }
    } else {
      final targetType = _type == TransactionType.income
          ? LedgerType.income
          : LedgerType.expense;
      final ledger = _ledgerId != null
          ? state.ledgerTree.byId(_ledgerId!)
          : null;
      if (ledger == null || ledger.type != targetType) {
        setState(
          () => _formError = 'Select a compatible ${targetType.name} ledger.',
        );
        return;
      }
    }

    setState(() => _isSaving = true);
    try {
      final now = DateTime.now().toUtc();
      final updated = Transaction(
        id: widget.isDuplicate
            ? const Uuid().v4()
            : widget.initialTransaction.id,
        type: _type,
        amountMinor: amountMinor,
        currencyCode: widget.initialTransaction.currencyCode,
        ledgerId: _type == TransactionType.transfer ? null : _ledgerId,
        accountId: _accountId,
        destinationAccountId: _type == TransactionType.transfer
            ? _destinationAccountId
            : null,
        contactId: _type == TransactionType.transfer ? null : _contactId,
        transactionDate: _transactionDate,
        note: _noteController.text.trim().isEmpty
            ? null
            : _noteController.text.trim(),
        referenceNumber: _referenceController.text.trim().isEmpty
            ? null
            : _referenceController.text.trim(),
        createdAt: widget.isDuplicate
            ? now
            : widget.initialTransaction.createdAt,
        updatedAt: now,
      );

      await ref.read(financeStateProvider.notifier).saveTransaction(updated);
      if (mounted) {
        Navigator.of(context).pop(updated);
      }
    } on DomainValidationException catch (e) {
      if (mounted) setState(() => _formError = e.message);
    } catch (e) {
      if (mounted) setState(() => _formError = e.toString());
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

    final accountMap = {for (final a in state.accounts) a.id: a};
    final sourceAccount = accountMap[_accountId];
    final destAccount = _destinationAccountId != null
        ? accountMap[_destinationAccountId!]
        : null;
    final selectedLedger = _ledgerId != null
        ? state.ledgerTree.byId(_ledgerId!)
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
        AppSegmentedSelector<TransactionType>(
          options: const [
            AppSegmentOption(value: TransactionType.expense, label: 'Expense'),
            AppSegmentOption(value: TransactionType.income, label: 'Income'),
            AppSegmentOption(
              value: TransactionType.transfer,
              label: 'Transfer',
            ),
          ],
          selected: _type,
          onChanged: (next) {
            setState(() {
              _type = next;
              _formError = null;
              if (next != TransactionType.transfer) {
                final target = next == TransactionType.income
                    ? LedgerType.income
                    : LedgerType.expense;
                if (selectedLedger == null || selectedLedger.type != target) {
                  final compatible = state.ledgers
                      .where((l) => !l.isArchived && l.type == target)
                      .toList();
                  _ledgerId = compatible.isNotEmpty
                      ? compatible.first.id
                      : null;
                }
              }
            });
          },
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
          label: _type == TransactionType.transfer ? 'From Account' : 'Account',
          valueText: sourceAccount?.name,
          leadingIcon: Icons.account_balance_wallet_outlined,
          enabled: !_isSaving,
          onTap: () => _pickAccount(state, isDestination: false),
        ),
        const SizedBox(height: AppSpacing.md),
        if (_type == TransactionType.transfer)
          AppSelectorField(
            label: 'To Account',
            valueText: destAccount?.name,
            leadingIcon: Icons.swap_horiz_rounded,
            enabled: !_isSaving,
            onTap: () => _pickAccount(state, isDestination: true),
          )
        else
          AppSelectorField(
            label: 'Ledger',
            valueText: selectedLedger?.name,
            leadingIcon: Icons.account_tree_outlined,
            enabled: !_isSaving,
            onTap: () => _pickLedger(state),
          ),
        const SizedBox(height: AppSpacing.md),
        AppSelectorField(
          label: 'Date',
          valueText: DateFormat.yMMMd().format(_transactionDate.toLocal()),
          leadingIcon: Icons.calendar_today_outlined,
          enabled: !_isSaving,
          onTap: _pickDate,
        ),
        if (_type != TransactionType.transfer) ...[
          const SizedBox(height: AppSpacing.md),
          AppSelectorField(
            label: 'Contact (optional)',
            valueText:
                state.contacts
                    .cast<Contact?>()
                    .firstWhere((c) => c?.id == _contactId, orElse: () => null)
                    ?.name ??
                (_contactId != null ? 'Deleted contact' : null),
            placeholder: 'None',
            leadingIcon: Icons.person_outline_rounded,
            enabled: !_isSaving,
            onTap: () => _pickContact(state),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          controller: _noteController,
          label: 'Note (optional)',
          enabled: !_isSaving,
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          controller: _referenceController,
          label: 'Reference Number (optional)',
          enabled: !_isSaving,
        ),
        const SizedBox(height: AppSpacing.xl),
        AppPrimaryButton(
          label: widget.isDuplicate ? 'Save Duplicate' : 'Update Transaction',
          isFullWidth: true,
          isLoading: _isSaving,
          onPressed: () => _submit(state),
        ),
      ],
    );
  }
}
