import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/utils/money_input_parser.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/services/recurring_calculator.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/domain/value_objects/domain_validation.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_selector_sheet.dart';
import 'package:uuid/uuid.dart';

class RecurringFormScreen extends ConsumerStatefulWidget {
  const RecurringFormScreen({this.ruleId, super.key});

  final String? ruleId;

  @override
  ConsumerState<RecurringFormScreen> createState() =>
      _RecurringFormScreenState();
}

class _RecurringFormScreenState extends ConsumerState<RecurringFormScreen> {
  final _nameController = TextEditingController();
  final _amountController = TextEditingController();
  final _intervalController = TextEditingController(text: '1');

  TransactionType _type = TransactionType.expense;
  RecurringFrequency _frequency = RecurringFrequency.monthly;
  String? _accountId;
  String? _destinationAccountId;
  String? _ledgerId;
  String? _contactId;
  late DateTime _startDate;
  DateTime? _endDate;
  late DateTime _nextRunDate;
  bool _isActive = true;
  bool _initialized = false;
  bool _isSaving = false;

  String? _nameError;
  String? _amountError;
  String? _intervalError;
  String? _formError;

  @override
  void initState() {
    super.initState();
    final today = RecurringCalculator.normalizeCalendarDate(
      DateTime.now().toLocal(),
    );
    _startDate = today;
    _nextRunDate = today;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    _intervalController.dispose();
    super.dispose();
  }

  void _initFromState(FinanceState state) {
    if (_initialized) return;
    _initialized = true;

    if (widget.ruleId != null) {
      final existing = state.recurringRules.cast<RecurringRule?>().firstWhere(
        (r) => r?.id == widget.ruleId,
        orElse: () => null,
      );
      if (existing != null) {
        _nameController.text = existing.name;
        _amountController.text = MoneyInputParser.formatEditable(
          existing.amountMinor,
        );
        _intervalController.text = existing.interval.toString();
        _type = existing.transactionType;
        _frequency = existing.frequency;
        _accountId = existing.accountId;
        _destinationAccountId = existing.destinationAccountId;
        _ledgerId = existing.ledgerId;
        _contactId = existing.contactId;
        _startDate = existing.startDate;
        _endDate = existing.endDate;
        _nextRunDate = existing.nextRunDate;
        _isActive = existing.isActive;
        return;
      }
    }

    final activeAccounts = state.accounts.where((a) => !a.isArchived).toList();
    if (activeAccounts.isNotEmpty) {
      _accountId = activeAccounts.first.id;
    }
    final expenseLedgers = state.ledgers
        .where((l) => !l.isArchived && l.type == LedgerType.expense)
        .toList();
    if (expenseLedgers.isNotEmpty) {
      _ledgerId = expenseLedgers.first.id;
    }
  }

  Future<void> _pickAccount(
    FinanceState state, {
    required bool isDestination,
  }) async {
    final active = state.accounts.where((a) => !a.isArchived).toList();
    final currentId = isDestination ? _destinationAccountId : _accountId;
    final chosen = await AppBottomSheet.show<Account>(
      context,
      title: isDestination ? 'Select To Account' : 'Select Account',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: active
            .map(
              (acc) => ListTile(
                title: Text(acc.name),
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
        if (isDestination) {
          _destinationAccountId = chosen.id;
        } else {
          _accountId = chosen.id;
        }
        _formError = null;
      });
    }
  }

  Future<void> _pickLedger(FinanceState state) async {
    final targetType = _type == TransactionType.income
        ? LedgerType.income
        : LedgerType.expense;
    final chosen = await LedgerSelectorSheet.show(
      context,
      typeFilter: targetType,
      selectedLedgerId: _ledgerId,
      title: 'Select Ledger',
    );
    if (chosen != null && mounted) {
      setState(() {
        _ledgerId = chosen.id;
        _formError = null;
      });
    }
  }

  Future<void> _pickContact(FinanceState state) async {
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

  Future<void> _pickDate({
    required DateTime initial,
    required ValueChanged<DateTime> onPicked,
  }) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(initial.year, initial.month, initial.day),
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 25),
    );
    if (picked != null && mounted) {
      onPicked(RecurringCalculator.normalizeCalendarDate(picked));
    }
  }

  Future<void> _submit(FinanceState state) async {
    if (_isSaving) return;
    FocusScope.of(context).unfocus();

    final name = _nameController.text.trim();
    final amountMinor = MoneyInputParser.tryParseMinor(_amountController.text);
    final interval = int.tryParse(_intervalController.text.trim());

    setState(() {
      _nameError = name.isEmpty
          ? 'Enter a name for this recurring rule.'
          : null;
      _amountError = (amountMinor == null || amountMinor <= 0)
          ? 'Enter a valid amount greater than zero.'
          : null;
      _intervalError = (interval == null || interval < 1)
          ? 'Interval must be 1 or greater.'
          : null;
      _formError = null;
    });

    if (_nameError != null || _amountError != null || _intervalError != null) {
      return;
    }

    if (_accountId == null) {
      setState(() => _formError = 'Select an account.');
      return;
    }
    if (_type == TransactionType.transfer) {
      if (_destinationAccountId == null) {
        setState(() => _formError = 'Select a destination account.');
        return;
      }
      if (_destinationAccountId == _accountId) {
        setState(() => _formError = 'Source and destination must differ.');
        return;
      }
    } else if (_ledgerId == null) {
      setState(() => _formError = 'Select a ledger.');
      return;
    }

    if (_endDate != null && _endDate!.isBefore(_startDate)) {
      setState(() => _formError = 'End date cannot be before start date.');
      return;
    }
    if (_nextRunDate.isBefore(_startDate)) {
      setState(() => _formError = 'Next due date cannot be before start date.');
      return;
    }

    setState(() => _isSaving = true);
    try {
      final now = DateTime.now().toUtc();
      final existing = widget.ruleId != null
          ? state.recurringRules.cast<RecurringRule?>().firstWhere(
              (r) => r?.id == widget.ruleId,
              orElse: () => null,
            )
          : null;
      final account = state.accounts.cast<Account?>().firstWhere(
        (a) => a?.id == _accountId,
        orElse: () => null,
      );

      final rule = RecurringRule(
        id: existing?.id ?? const Uuid().v4(),
        name: name,
        transactionType: _type,
        amountMinor: amountMinor!,
        currencyCode:
            account?.currencyCode ?? state.settings.defaultCurrencyCode,
        ledgerId: _type == TransactionType.transfer ? null : _ledgerId,
        accountId: _accountId!,
        destinationAccountId: _type == TransactionType.transfer
            ? _destinationAccountId
            : null,
        contactId: _type == TransactionType.transfer ? null : _contactId,
        frequency: _frequency,
        interval: interval!,
        startDate: _startDate,
        endDate: _endDate,
        nextRunDate: _nextRunDate,
        isActive: _isActive,
        createdAt: existing?.createdAt ?? now,
        updatedAt: now,
      );

      await ref.read(financeStateProvider.notifier).saveRecurringRule(rule);
      if (mounted) {
        context.pop();
      }
    } on DomainValidationException catch (e) {
      if (mounted) setState(() => _formError = e.message);
    } catch (e) {
      if (mounted) setState(() => _formError = '$e');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _applyPreset(
    FinanceState state,
    String presetName,
    TransactionType type,
  ) {
    final targetLedgerType = type == TransactionType.income
        ? LedgerType.income
        : LedgerType.expense;
    final compatible = state.ledgers
        .where((l) => !l.isArchived && l.type == targetLedgerType)
        .toList();
    setState(() {
      _nameController.text = presetName;
      _type = type;
      _frequency = RecurringFrequency.monthly;
      _intervalController.text = '1';
      if (compatible.isNotEmpty) {
        _ledgerId = compatible.first.id;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final financeAsync = ref.watch(financeStateProvider);
    final dateFmt = DateFormat.yMMMd();

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.ruleId == null ? 'New Recurring Rule' : 'Edit Recurring Rule',
        ),
      ),
      body: financeAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => AppErrorState(
          title: 'Failed to load form',
          message: '$err',
          onRetry: () => ref.read(financeStateProvider.notifier).retry(),
        ),
        data: (state) {
          _initFromState(state);

          final accountMap = {for (final a in state.accounts) a.id: a};
          final sourceAccount = _accountId != null
              ? accountMap[_accountId!]
              : null;
          final destAccount = _destinationAccountId != null
              ? accountMap[_destinationAccountId!]
              : null;
          final selectedLedger = _ledgerId != null
              ? state.ledgerTree.byId(_ledgerId!)
              : null;
          final selectedContact = _contactId != null
              ? state.contacts.cast<Contact?>().firstWhere(
                  (c) => c?.id == _contactId,
                  orElse: () => null,
                )
              : null;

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
              if (widget.ruleId == null) ...[
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    ActionChip(
                      label: const Text('Salary'),
                      onPressed: () => _applyPreset(
                        state,
                        'Monthly Salary',
                        TransactionType.income,
                      ),
                    ),
                    ActionChip(
                      label: const Text('Rent'),
                      onPressed: () => _applyPreset(
                        state,
                        'Monthly Rent',
                        TransactionType.expense,
                      ),
                    ),
                    ActionChip(
                      label: const Text('Subscription'),
                      onPressed: () => _applyPreset(
                        state,
                        'Subscription',
                        TransactionType.expense,
                      ),
                    ),
                    ActionChip(
                      label: const Text('EMI'),
                      onPressed: () => _applyPreset(
                        state,
                        'Loan EMI',
                        TransactionType.expense,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              AppSegmentedSelector<TransactionType>(
                options: const [
                  AppSegmentOption(
                    value: TransactionType.expense,
                    label: 'Expense',
                  ),
                  AppSegmentOption(
                    value: TransactionType.income,
                    label: 'Income',
                  ),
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
                      if (selectedLedger == null ||
                          selectedLedger.type != target) {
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
                controller: _nameController,
                label: 'Rule Name',
                hint: 'e.g. Monthly Salary, Office Rent, Netflix',
                errorText: _nameError,
                enabled: !_isSaving,
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                controller: _amountController,
                label: 'Amount',
                errorText: _amountError,
                enabled: !_isSaving,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              AppSelectorField(
                label: _type == TransactionType.transfer
                    ? 'From Account'
                    : 'Account',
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
              else ...[
                AppSelectorField(
                  label: 'Ledger',
                  valueText: selectedLedger?.name,
                  leadingIcon: Icons.account_tree_outlined,
                  enabled: !_isSaving,
                  onTap: () => _pickLedger(state),
                ),
                const SizedBox(height: AppSpacing.md),
                AppSelectorField(
                  label: 'Contact (optional)',
                  valueText: selectedContact?.name,
                  placeholder: 'None',
                  leadingIcon: Icons.person_outline_rounded,
                  enabled: !_isSaving,
                  onTap: () => _pickContact(state),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              Text(
                'Schedule',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: AppSpacing.sm),
              AppSegmentedSelector<RecurringFrequency>(
                options: const [
                  AppSegmentOption(
                    value: RecurringFrequency.daily,
                    label: 'Daily',
                  ),
                  AppSegmentOption(
                    value: RecurringFrequency.weekly,
                    label: 'Weekly',
                  ),
                  AppSegmentOption(
                    value: RecurringFrequency.monthly,
                    label: 'Monthly',
                  ),
                  AppSegmentOption(
                    value: RecurringFrequency.yearly,
                    label: 'Yearly',
                  ),
                ],
                selected: _frequency,
                onChanged: (next) => setState(() => _frequency = next),
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                controller: _intervalController,
                label: 'Repeat Every (Interval)',
                errorText: _intervalError,
                enabled: !_isSaving,
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: AppSpacing.md),
              AppSelectorField(
                label: 'Start Date',
                valueText: dateFmt.format(_startDate),
                leadingIcon: Icons.calendar_today_outlined,
                enabled: !_isSaving,
                onTap: () => _pickDate(
                  initial: _startDate,
                  onPicked: (picked) => setState(() {
                    _startDate = picked;
                    if (_nextRunDate.isBefore(_startDate)) {
                      _nextRunDate = _startDate;
                    }
                  }),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              AppSelectorField(
                label: 'Next Due Date',
                valueText: dateFmt.format(_nextRunDate),
                leadingIcon: Icons.event_available_outlined,
                enabled: !_isSaving,
                onTap: () => _pickDate(
                  initial: _nextRunDate,
                  onPicked: (picked) => setState(() => _nextRunDate = picked),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: AppSelectorField(
                      label: 'End Date (optional)',
                      valueText: _endDate != null
                          ? dateFmt.format(_endDate!)
                          : null,
                      placeholder: 'No end date',
                      leadingIcon: Icons.event_busy_outlined,
                      enabled: !_isSaving,
                      onTap: () => _pickDate(
                        initial: _endDate ?? _startDate,
                        onPicked: (picked) => setState(() => _endDate = picked),
                      ),
                    ),
                  ),
                  if (_endDate != null) ...[
                    const SizedBox(width: AppSpacing.xs),
                    IconButton(
                      tooltip: 'Clear end date',
                      onPressed: () => setState(() => _endDate = null),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Active'),
                subtitle: const Text(
                  'Paused rules will not generate due occurrences.',
                ),
                value: _isActive,
                onChanged: _isSaving
                    ? null
                    : (value) => setState(() => _isActive = value),
              ),
              const SizedBox(height: AppSpacing.xl),
              AppPrimaryButton(
                label: widget.ruleId == null ? 'Create Rule' : 'Save Changes',
                isFullWidth: true,
                isLoading: _isSaving,
                onPressed: () => _submit(state),
              ),
            ],
          );
        },
      ),
    );
  }
}
