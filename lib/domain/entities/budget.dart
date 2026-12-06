import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/domain/value_objects/domain_validation.dart';

/// Immutable budget allocation for a ledger over a period.
///
/// Budget allocations are planning targets, not financial transactions.
class Budget {
  Budget({
    required String id,
    required String ledgerId,
    required int amountMinor,
    required this.periodType,
    required DateTime startDate,
    required DateTime endDate,
    int? cycleStartDay,
    this.isActive = true,
  }) : id = DomainValidators.requireUuid(id, 'id'),
       ledgerId = DomainValidators.requireUuid(ledgerId, 'ledgerId'),
       amountMinor = DomainValidators.requirePositiveMinor(
         amountMinor,
         'amountMinor',
       ),
       startDate = startDate.toUtc(),
       endDate = endDate.toUtc(),
       cycleStartDay = cycleStartDay == null
           ? null
           : DomainValidators.requireIntInRange(
               cycleStartDay,
               1,
               31,
               'cycleStartDay',
             ) {
    DomainValidators.requireDateOrder(
      this.startDate,
      this.endDate,
      'startDate',
      'endDate',
    );
  }

  final String id;
  final String ledgerId;
  final int amountMinor;
  final BudgetPeriodType periodType;
  final DateTime startDate;
  final DateTime endDate;
  final int? cycleStartDay;
  final bool isActive;

  Budget copyWith({
    String? id,
    String? ledgerId,
    int? amountMinor,
    BudgetPeriodType? periodType,
    DateTime? startDate,
    DateTime? endDate,
    int? cycleStartDay,
    bool clearCycleStartDay = false,
    bool? isActive,
  }) {
    return Budget(
      id: id ?? this.id,
      ledgerId: ledgerId ?? this.ledgerId,
      amountMinor: amountMinor ?? this.amountMinor,
      periodType: periodType ?? this.periodType,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      cycleStartDay: clearCycleStartDay
          ? null
          : (cycleStartDay ?? this.cycleStartDay),
      isActive: isActive ?? this.isActive,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'ledgerId': ledgerId,
      'amountMinor': amountMinor,
      'periodType': periodType.name,
      'startDate': startDate.toIso8601String(),
      'endDate': endDate.toIso8601String(),
      'cycleStartDay': cycleStartDay,
      'isActive': isActive,
    };
  }

  factory Budget.fromJson(Map<String, dynamic> json) {
    return Budget(
      id: DomainValidators.requireStringJson(json, 'id'),
      ledgerId: DomainValidators.requireStringJson(json, 'ledgerId'),
      amountMinor: DomainValidators.requireIntJson(json, 'amountMinor'),
      periodType: DomainValidators.requireEnumJson(
        BudgetPeriodType.values,
        json,
        'periodType',
      ),
      startDate: DomainValidators.requireDateTimeJson(json, 'startDate'),
      endDate: DomainValidators.requireDateTimeJson(json, 'endDate'),
      cycleStartDay: DomainValidators.optionalIntJson(json, 'cycleStartDay'),
      isActive: DomainValidators.requireBoolJson(
        json,
        'isActive',
        defaultValue: true,
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Budget &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          ledgerId == other.ledgerId &&
          amountMinor == other.amountMinor &&
          periodType == other.periodType &&
          startDate == other.startDate &&
          endDate == other.endDate &&
          cycleStartDay == other.cycleStartDay &&
          isActive == other.isActive;

  @override
  int get hashCode => Object.hash(
    id,
    ledgerId,
    amountMinor,
    periodType,
    startDate,
    endDate,
    cycleStartDay,
    isActive,
  );
}
