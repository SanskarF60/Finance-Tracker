import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/utils/money_input_parser.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/services/budget_calculator.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/domain/value_objects/domain_validation.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_selector_sheet.dart';
import 'package:uuid/uuid.dart';

/// Screen for creating or editing a [Budget].
class BudgetFormScreen extends ConsumerStatefulWidget {
  const BudgetFormScreen({this.budgetId, this.initialLedgerId, super.key});

  final String? budgetId;
  final String? initialLedgerId;

  @override
  ConsumerState<BudgetFormScreen> createState() => _BudgetFormScreenState();
}

class _BudgetFormScreenState extends ConsumerState<BudgetFormScreen> {
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _cycleDayController = TextEditingController(
    text: '1',
  );

  bool _initialized = false;
  bool _isSaving = false;

  String? _ledgerId;
  BudgetPeriodType _periodType = BudgetPeriodType.monthly;
  late DateTime _startDate;
  late DateTime _endDate;
  bool _inheritFromParent = false;

  String? _amountError;
  String? _cycleError;
  String? _formError;

  @override
  void dispose() {
    _amountController.dispose();
    _cycleDayController.dispose();
    super.dispose();
  }

  void _initFromState(FinanceState state) {
    if (_initialized) return;
    _initialized = true;

    final now = DateTime.now().toUtc();
    _startDate = DateTime.utc(now.year, now.month, 1);
    _endDate = DateTime.utc(
      now.year,
      now.month,
      BudgetCalculator.daysInMonth(now.year, now.month),
    );

    final existing = widget.budgetId != null
        ? state.budgets.cast<Budget?>().firstWhere(
            (b) => b?.id == widget.budgetId,
            orElse: () => null,
          )
        : null;

    if (existing != null) {
      _ledgerId = existing.ledgerId;
      _amountController.text = MoneyInputParser.formatEditable(
        existing.amountMinor,
      );
      _periodType = existing.periodType;
      _startDate = existing.startDate;
      _endDate = existing.endDate;
      _cycleDayController.text = '${existing.cycleStartDay ?? 1}';
      return;
    }

    _ledgerId = widget.initialLedgerId;
    if (_ledgerId == null) {
      final expenseLedgers = state.ledgers
          .where((l) => !l.isArchived && l.type == LedgerType.expense)
          .toList();
      if (expenseLedgers.isNotEmpty) {
        _ledgerId = expenseLedgers.first.id;
      }
    }
  }

  Future<void> _pickLedger() async {
    final chosen = await LedgerSelectorSheet.show(
      context,
      title: 'Select Expense Ledger',
      typeFilter: LedgerType.expense,
      selectedLedgerId: _ledgerId,
    );
    if (chosen != null && mounted) {
      setState(() {
        _ledgerId = chosen.id;
        _formError = null;
      });
    }
  }

  Future<void> _pickDate({required bool isStart}) async {
    final initial = isStart ? _startDate : _endDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.toLocal(),
      firstDate: DateTime(1990),
      lastDate: DateTime(DateTime.now().year + 10),
    );
    if (picked != null && mounted) {
      setState(() {
        final utc = DateTime.utc(picked.year, picked.month, picked.day);
        if (isStart) {
          _startDate = utc;
          if (_endDate.isBefore(_startDate)) _endDate = _startDate;
        } else {
          _endDate = utc;
        }
      });
    }
  }

  Future<void> _submit(FinanceState state, Budget? existing) async {
    final amountMinor = MoneyInputParser.tryParseMinor(_amountController.text);
    final cycleDay = int.tryParse(_cycleDayController.text.trim());

    setState(() {
      _amountError = (amountMinor == null || amountMinor <= 0)
          ? 'Enter a valid budget greater than zero.'
          : null;
      _cycleError =
          (_periodType == BudgetPeriodType.monthly &&
              (cycleDay == null || cycleDay < 1 || cycleDay > 31))
          ? 'Enter a day between 1 and 31.'
          : null;
      _formError = _ledgerId == null ? 'Select an expense ledger.' : null;
    });

    if (_amountError != null ||
        _cycleError != null ||
        _formError != null ||
        amountMinor == null) {
      return;
    }

    if (_periodType == BudgetPeriodType.custom &&
        _endDate.isBefore(_startDate)) {
      setState(() => _formError = 'End date cannot precede start date.');
      return;
    }

    setState(() => _isSaving = true);
    try {
      final candidate = Budget(
        id: existing?.id ?? const Uuid().v4(),
        ledgerId: _ledgerId!,
        amountMinor: amountMinor,
        periodType: _periodType,
        startDate: _startDate,
        endDate: _endDate,
        cycleStartDay: _periodType == BudgetPeriodType.monthly
            ? cycleDay
            : null,
        isActive: existing?.isActive ?? true,
      );

      await ref.read(financeStateProvider.notifier).saveBudget(candidate);
      if (mounted) {
        final router = GoRouter.of(context);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (router.canPop()) router.pop();
        });
      }
    } on DomainValidationException catch (e) {
      if (mounted) setState(() => _formError = e.message);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final financeAsync = ref.watch(financeStateProvider);

    return financeAsync.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (error, _) => Scaffold(
        appBar: AppBar(title: const Text('Budget')),
        body: AppErrorState(
          title: 'Error Loading Budget',
          message: error.toString(),
          onRetry: () => ref.read(financeStateProvider.notifier).retry(),
        ),
      ),
      data: (state) {
        _initFromState(state);
        final existing = widget.budgetId != null
            ? state.budgets.cast<Budget?>().firstWhere(
                (b) => b?.id == widget.budgetId,
                orElse: () => null,
              )
            : null;
        final selectedLedger = _ledgerId != null
            ? state.ledgerTree.byId(_ledgerId!)
            : null;
        final ancestorBudget = _ledgerId != null
            ? BudgetCalculator.findAncestorBudget(
                ledgerId: _ledgerId!,
                activeBudgets: state.budgets.where((b) => b.isActive).toList(),
                tree: state.ledgerTree,
              )
            : null;

        // Check if current amount would cause child allocations to exceed parent
        ChildAllocationWarning? allocationWarning;
        final parsedAmount = MoneyInputParser.tryParseMinor(
          _amountController.text,
        );
        if (selectedLedger?.parentId != null &&
            parsedAmount != null &&
            parsedAmount > 0) {
          final simulatedBudgets = [
            for (final b in state.budgets)
              if (b.isActive && b.id != existing?.id) b,
            Budget(
              id: existing?.id ?? const Uuid().v4(),
              ledgerId: selectedLedger!.id,
              amountMinor: parsedAmount,
              periodType: _periodType,
              startDate: _startDate,
              endDate: _endDate,
            ),
          ];
          allocationWarning =
              BudgetCalculator.checkChildAllocationExceedsParent(
                parentLedgerId: selectedLedger.parentId!,
                activeBudgets: simulatedBudgets,
                tree: state.ledgerTree,
              );
        }

        return Scaffold(
          appBar: AppBar(
            title: Text(existing == null ? 'Create Budget' : 'Edit Budget'),
          ),
          body: ListView(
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
              if (allocationWarning != null) ...[
                AppStatusBadge(
                  label:
                      'Child allocations (${MoneyInputParser.formatEditable(allocationWarning.childrenTotalMinor)}) exceed parent budget (${MoneyInputParser.formatEditable(allocationWarning.parentBudgetMinor)}).',
                  tone: StatusTone.warning,
                  icon: Icons.warning_amber_rounded,
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              AppSelectorField(
                label: 'Expense Ledger',
                valueText: selectedLedger?.name,
                leadingIcon: Icons.account_tree_outlined,
                enabled: !_isSaving && existing == null,
                onTap: _pickLedger,
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                controller: _amountController,
                label: 'Budget Amount',
                hint: '0.00',
                errorText: _amountError,
                enabled: !_isSaving,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(() {}),
              ),
              if (ancestorBudget != null) ...[
                const SizedBox(height: AppSpacing.sm),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Inherit period from parent ledger'),
                  value: _inheritFromParent,
                  onChanged: _isSaving
                      ? null
                      : (val) {
                          setState(() {
                            _inheritFromParent = val;
                            if (val) {
                              _periodType = ancestorBudget.periodType;
                              _startDate = ancestorBudget.startDate;
                              _endDate = ancestorBudget.endDate;
                              _cycleDayController.text =
                                  '${ancestorBudget.cycleStartDay ?? 1}';
                            }
                          });
                        },
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              AppSegmentedSelector<BudgetPeriodType>(
                options: const [
                  AppSegmentOption(
                    value: BudgetPeriodType.monthly,
                    label: 'Monthly',
                  ),
                  AppSegmentOption(
                    value: BudgetPeriodType.yearly,
                    label: 'Yearly',
                  ),
                  AppSegmentOption(
                    value: BudgetPeriodType.custom,
                    label: 'One-Time',
                  ),
                ],
                selected: _periodType,
                onChanged: (next) {
                  setState(() {
                    _inheritFromParent = false;
                    _periodType = next;
                  });
                },
              ),
              if (_periodType == BudgetPeriodType.monthly) ...[
                const SizedBox(height: AppSpacing.md),
                AppTextField(
                  controller: _cycleDayController,
                  label: 'Cycle / Salary Start Day (1–31)',
                  helperText: 'Use 1 for standard calendar month.',
                  errorText: _cycleError,
                  enabled: !_isSaving && !_inheritFromParent,
                  keyboardType: TextInputType.number,
                ),
              ],
              if (_periodType == BudgetPeriodType.custom) ...[
                const SizedBox(height: AppSpacing.md),
                AppSelectorField(
                  label: 'Start Date',
                  valueText: DateFormat.yMMMd().format(_startDate.toLocal()),
                  leadingIcon: Icons.calendar_today_outlined,
                  enabled: !_isSaving && !_inheritFromParent,
                  onTap: () => _pickDate(isStart: true),
                ),
                const SizedBox(height: AppSpacing.md),
                AppSelectorField(
                  label: 'End Date',
                  valueText: DateFormat.yMMMd().format(_endDate.toLocal()),
                  leadingIcon: Icons.event_outlined,
                  enabled: !_isSaving && !_inheritFromParent,
                  onTap: () => _pickDate(isStart: false),
                ),
              ],
              const SizedBox(height: AppSpacing.xl),
              AppPrimaryButton(
                label: existing == null ? 'Save Budget' : 'Update Budget',
                isFullWidth: true,
                isLoading: _isSaving,
                onPressed: () => _submit(state, existing),
              ),
            ],
          ),
        );
      },
    );
  }
}
