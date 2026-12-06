import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/utils/money_input_parser.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/domain/value_objects/domain_validation.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_selector_sheet.dart';
import 'package:uuid/uuid.dart';

/// Screen for recording an account-to-account transfer with optional linked fee.
class TransferScreen extends ConsumerStatefulWidget {
  const TransferScreen({this.initialTransfer, super.key});

  final Transaction? initialTransfer;

  @override
  ConsumerState<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends ConsumerState<TransferScreen> {
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _feeController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();

  bool _initialized = false;
  bool _isSaving = false;

  String? _sourceAccountId;
  String? _destinationAccountId;
  String? _feeLedgerId;
  late DateTime _transactionDate;

  String? _amountError;
  String? _feeError;
  String? _formError;

  @override
  void dispose() {
    _amountController.dispose();
    _feeController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _initFromState(FinanceState state) {
    if (_initialized) return;
    _initialized = true;

    final existing = widget.initialTransfer;
    if (existing != null) {
      _amountController.text = MoneyInputParser.formatEditable(
        existing.amountMinor,
      );
      _noteController.text = existing.note ?? '';
      _sourceAccountId = existing.accountId;
      _destinationAccountId = existing.destinationAccountId;
      _transactionDate = existing.transactionDate;
    } else {
      _transactionDate = DateTime.now().toUtc();
      final activeAccounts = state.accounts
          .where((a) => !a.isArchived)
          .toList();
      if (activeAccounts.isNotEmpty) {
        _sourceAccountId = activeAccounts.first.id;
      }
      if (activeAccounts.length > 1) {
        _destinationAccountId = activeAccounts[1].id;
      }
    }

    final expenseLedgers = state.ledgers
        .where((l) => !l.isArchived && l.type == LedgerType.expense)
        .toList();
    if (expenseLedgers.isNotEmpty) {
      _feeLedgerId = expenseLedgers.first.id;
    }
  }

  Future<void> _pickAccount(
    FinanceState state, {
    required bool isDestination,
  }) async {
    final activeAccounts = state.accounts.where((a) => !a.isArchived).toList();
    final chosen = await AppBottomSheet.show<Account>(
      context,
      title: isDestination ? 'To Account' : 'From Account',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: activeAccounts
            .map(
              (acc) => ListTile(
                title: Text(acc.name),
                subtitle: Text(acc.type.displayLabel),
                trailing:
                    acc.id ==
                        (isDestination
                            ? _destinationAccountId
                            : _sourceAccountId)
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
          _sourceAccountId = chosen.id;
        }
        _formError = null;
      });
    }
  }

  Future<void> _pickFeeLedger() async {
    final chosen = await LedgerSelectorSheet.show(
      context,
      title: 'Select Fee Ledger',
      typeFilter: LedgerType.expense,
      selectedLedgerId: _feeLedgerId,
    );
    if (chosen != null && mounted) {
      setState(() => _feeLedgerId = chosen.id);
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

  Future<void> _submit(FinanceState state, Map<String, int> balances) async {
    if (_isSaving) return;

    final amountMinor = MoneyInputParser.tryParseMinor(_amountController.text);
    final rawFee = _feeController.text.trim();
    final feeMinor = rawFee.isEmpty
        ? 0
        : MoneyInputParser.tryParseMinor(rawFee);

    setState(() {
      _amountError = (amountMinor == null || amountMinor <= 0)
          ? 'Enter a valid amount greater than zero.'
          : null;
      _feeError = (feeMinor == null || feeMinor < 0)
          ? 'Enter a valid non-negative fee.'
          : null;
      _formError = null;
    });

    if (_amountError != null ||
        _feeError != null ||
        amountMinor == null ||
        feeMinor == null) {
      return;
    }

    if (_sourceAccountId == null || _destinationAccountId == null) {
      setState(
        () => _formError = 'Select both source and destination accounts.',
      );
      return;
    }

    if (_sourceAccountId == _destinationAccountId) {
      setState(() => _formError = 'Self-transfers are not allowed.');
      return;
    }

    final sourceAccount = state.accounts.cast<Account?>().firstWhere(
      (a) => a?.id == _sourceAccountId,
      orElse: () => null,
    );
    if (sourceAccount == null) {
      setState(() => _formError = 'Source account not found.');
      return;
    }

    if (feeMinor > 0 && _feeLedgerId == null) {
      setState(() => _formError = 'Select an expense ledger for the fee.');
      return;
    }

    // Negative balance check for Asset accounts
    final sourceBalance =
        balances[sourceAccount.id] ?? sourceAccount.openingBalanceMinor;
    final projectedBalance = sourceBalance - amountMinor - feeMinor;
    if (sourceAccount.type.isAsset && projectedBalance < 0) {
      final proceed = await AppConfirmationDialog.show(
        context,
        title: 'Insufficient Balance',
        message:
            'This transfer will make ${sourceAccount.name} negative. Continue anyway?',
        confirmLabel: 'Proceed',
      );
      if (!proceed || !mounted) return;
    }

    setState(() => _isSaving = true);
    try {
      final now = DateTime.now().toUtc();
      final currencyCode =
          state.activeBook?.currencyCode ?? sourceAccount.currencyCode;
      final transferId = widget.initialTransfer?.id ?? const Uuid().v4();

      final transfer = Transaction(
        id: transferId,
        type: TransactionType.transfer,
        amountMinor: amountMinor,
        currencyCode: currencyCode,
        accountId: _sourceAccountId!,
        destinationAccountId: _destinationAccountId!,
        transactionDate: _transactionDate,
        note: _noteController.text.trim().isEmpty
            ? null
            : _noteController.text.trim(),
        createdAt: widget.initialTransfer?.createdAt ?? now,
        updatedAt: now,
      );

      final Transaction? feeExpense = feeMinor > 0
          ? Transaction(
              id: const Uuid().v4(),
              type: TransactionType.expense,
              amountMinor: feeMinor,
              currencyCode: currencyCode,
              ledgerId: _feeLedgerId!,
              accountId: _sourceAccountId!,
              transactionDate: _transactionDate,
              note: 'Transfer fee',
              referenceNumber: 'FEE:$transferId',
              createdAt: now,
              updatedAt: now,
            )
          : null;

      await ref
          .read(financeStateProvider.notifier)
          .saveTransferWithFee(transfer: transfer, feeExpense: feeExpense);

      if (mounted) {
        final messenger = ScaffoldMessenger.maybeOf(context);
        final router = GoRouter.of(context);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (router.canPop()) router.pop();
          messenger?.showSnackBar(
            const SnackBar(content: Text('Transfer saved')),
          );
        });
      }
    } on DomainValidationException catch (e) {
      if (mounted) setState(() => _formError = e.message);
    } catch (e) {
      if (mounted) setState(() => _formError = 'Transfer failed: $e');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final financeAsync = ref.watch(financeStateProvider);
    final balances = ref.watch(accountBalancesProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.initialTransfer == null ? 'Account Transfer' : 'Edit Transfer',
        ),
      ),
      body: financeAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => AppErrorState(
          title: 'Could Not Load Accounts',
          message: error.toString(),
          onRetry: () => ref.read(financeStateProvider.notifier).retry(),
        ),
        data: (state) {
          _initFromState(state);
          final accountMap = {for (final a in state.accounts) a.id: a};
          final sourceAcc = _sourceAccountId != null
              ? accountMap[_sourceAccountId!]
              : null;
          final destAcc = _destinationAccountId != null
              ? accountMap[_destinationAccountId!]
              : null;
          final feeLedger = _feeLedgerId != null
              ? state.ledgerTree.byId(_feeLedgerId!)
              : null;

          final parsedAmount =
              MoneyInputParser.tryParseMinor(_amountController.text) ?? 0;
          final parsedFee =
              MoneyInputParser.tryParseMinor(_feeController.text) ?? 0;
          final sourceBalance = sourceAcc != null
              ? (balances[sourceAcc.id] ?? sourceAcc.openingBalanceMinor)
              : 0;
          final showInsufficientWarning =
              sourceAcc != null &&
              sourceAcc.type.isAsset &&
              parsedAmount > 0 &&
              (sourceBalance - parsedAmount - parsedFee) < 0;

          return ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              if (_formError != null) ...[
                AppStatusBadge(
                  label: _formError!,
                  tone: StatusTone.expense,
                  icon: Icons.error_outline_rounded,
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              if (showInsufficientWarning) ...[
                AppStatusBadge(
                  label:
                      'Insufficient balance: ${sourceAcc.name} will become negative.',
                  tone: StatusTone.warning,
                  icon: Icons.warning_amber_rounded,
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              AppTextField(
                controller: _amountController,
                label: 'Transfer Amount',
                hint: '0.00',
                errorText: _amountError,
                enabled: !_isSaving,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: AppSpacing.md),
              AppSelectorField(
                label: 'From Account',
                valueText: sourceAcc?.name,
                leadingIcon: Icons.account_balance_wallet_outlined,
                enabled: !_isSaving,
                onTap: () => _pickAccount(state, isDestination: false),
              ),
              const SizedBox(height: AppSpacing.md),
              AppSelectorField(
                label: 'To Account',
                valueText: destAcc?.name,
                leadingIcon: Icons.swap_horiz_rounded,
                enabled: !_isSaving,
                onTap: () => _pickAccount(state, isDestination: true),
              ),
              const SizedBox(height: AppSpacing.md),
              AppSelectorField(
                label: 'Date',
                valueText: DateFormat.yMMMd().format(
                  _transactionDate.toLocal(),
                ),
                leadingIcon: Icons.calendar_today_outlined,
                enabled: !_isSaving,
                onTap: _pickDate,
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                controller: _noteController,
                label: 'Note (optional)',
                enabled: !_isSaving,
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                controller: _feeController,
                label: 'Transfer Fee (optional)',
                hint: '0.00',
                helperText: 'Recorded as a separate linked expense.',
                errorText: _feeError,
                enabled: !_isSaving,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(() {}),
              ),
              if (parsedFee > 0) ...[
                const SizedBox(height: AppSpacing.md),
                AppSelectorField(
                  label: 'Fee Expense Ledger',
                  valueText: feeLedger?.name,
                  leadingIcon: Icons.account_tree_outlined,
                  enabled: !_isSaving,
                  onTap: _pickFeeLedger,
                ),
              ],
              const SizedBox(height: AppSpacing.xl),
              AppPrimaryButton(
                label: widget.initialTransfer == null
                    ? 'Save Transfer'
                    : 'Update Transfer',
                isFullWidth: true,
                isLoading: _isSaving,
                onPressed: () => _submit(state, balances),
              ),
            ],
          );
        },
      ),
    );
  }
}
