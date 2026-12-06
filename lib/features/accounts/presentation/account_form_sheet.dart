import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/utils/money_input_parser.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/domain/entities/account.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:uuid/uuid.dart';

/// Modal bottom sheet for creating or editing an [Account].
class AccountFormSheet extends ConsumerStatefulWidget {
  const AccountFormSheet({this.initialAccount, super.key});

  final Account? initialAccount;

  static Future<Account?> show(
    BuildContext context, {
    Account? initialAccount,
  }) {
    return AppBottomSheet.show<Account>(
      context,
      title: initialAccount == null ? 'Add Account' : 'Edit Account',
      child: AccountFormSheet(initialAccount: initialAccount),
    );
  }

  @override
  ConsumerState<AccountFormSheet> createState() => _AccountFormSheetState();
}

class _AccountFormSheetState extends ConsumerState<AccountFormSheet> {
  static const List<AccountType> _supportedTypes = [
    AccountType.cash,
    AccountType.bank,
    AccountType.wallet,
    AccountType.card,
    AccountType.other,
  ];

  late final TextEditingController _nameController;
  late final TextEditingController _balanceController;
  late AccountType _selectedType;
  late DateTime _openingDate;
  String? _nameError;
  String? _balanceError;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialAccount;
    _nameController = TextEditingController(text: initial?.name ?? '');
    _balanceController = TextEditingController(
      text: initial == null
          ? '0.00'
          : MoneyInputParser.formatEditable(initial.openingBalanceMinor),
    );
    _selectedType = initial?.type ?? AccountType.cash;
    _openingDate = initial?.openingDate ?? DateTime.now().toUtc();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _balanceController.dispose();
    super.dispose();
  }

  Future<void> _pickOpeningDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _openingDate.toLocal(),
      firstDate: DateTime(1990),
      lastDate: DateTime(now.year + 5),
    );
    if (picked != null && mounted) {
      setState(() {
        _openingDate = DateTime.utc(picked.year, picked.month, picked.day);
      });
    }
  }

  Future<void> _pickType() async {
    final chosen = await AppBottomSheet.show<AccountType>(
      context,
      title: 'Account Type',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: _supportedTypes
            .map(
              (type) => ListTile(
                title: Text(type.displayLabel),
                subtitle: Text(
                  type.isLiability ? 'Liability account' : 'Asset account',
                ),
                trailing: type == _selectedType
                    ? Icon(
                        Icons.check_rounded,
                        color: Theme.of(context).colorScheme.primary,
                      )
                    : null,
                onTap: () => Navigator.of(context).pop(type),
              ),
            )
            .toList(),
      ),
    );
    if (chosen != null && mounted) {
      setState(() => _selectedType = chosen);
    }
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    final parsedBalance = MoneyInputParser.tryParseMinor(
      _balanceController.text,
    );

    setState(() {
      _nameError = name.isEmpty ? 'Account name is required.' : null;
      _balanceError = parsedBalance == null
          ? 'Enter a valid amount (e.g. 500.00 or -250.00).'
          : null;
    });

    if (_nameError != null || _balanceError != null || parsedBalance == null) {
      return;
    }

    setState(() => _isSaving = true);
    try {
      final financeState = ref.read(financeStateProvider).asData?.value;
      final currencyCode =
          widget.initialAccount?.currencyCode ??
          financeState?.activeBook?.currencyCode ??
          financeState?.settings.defaultCurrencyCode ??
          'INR';

      final account = Account(
        id: widget.initialAccount?.id ?? const Uuid().v4(),
        name: name,
        type: _selectedType,
        openingBalanceMinor: parsedBalance,
        currencyCode: currencyCode,
        openingDate: _openingDate,
        isArchived: widget.initialAccount?.isArchived ?? false,
      );

      await ref.read(financeStateProvider.notifier).saveAccount(account);
      if (mounted) {
        Navigator.of(context).pop(account);
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dateText = DateFormat.yMMMd().format(_openingDate.toLocal());

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          controller: _nameController,
          label: 'Account Name',
          hint: 'e.g. Main Bank, Cash Wallet',
          errorText: _nameError,
          enabled: !_isSaving,
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: AppSpacing.md),
        AppSelectorField(
          label: 'Account Type',
          valueText: _selectedType.displayLabel,
          leadingIcon: Icons.account_balance_wallet_outlined,
          enabled: !_isSaving,
          onTap: _pickType,
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          controller: _balanceController,
          label: 'Opening Balance',
          hint: '0.00',
          helperText:
              'Not counted as income. Negative values allowed for liabilities.',
          errorText: _balanceError,
          enabled: !_isSaving,
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        AppSelectorField(
          label: 'Opening Date',
          valueText: dateText,
          leadingIcon: Icons.calendar_today_outlined,
          enabled: !_isSaving,
          onTap: _pickOpeningDate,
        ),
        const SizedBox(height: AppSpacing.xl),
        AppPrimaryButton(
          label: widget.initialAccount == null
              ? 'Save Account'
              : 'Update Account',
          isFullWidth: true,
          isLoading: _isSaving,
          onPressed: _submit,
        ),
      ],
    );
  }
}
