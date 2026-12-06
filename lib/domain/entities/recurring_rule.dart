import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/domain/value_objects/domain_validation.dart';

/// Immutable recurring transaction template.
class RecurringRule {
  RecurringRule({
    required String id,
    required String name,
    required this.transactionType,
    required int amountMinor,
    required String currencyCode,
    String? ledgerId,
    required String accountId,
    String? destinationAccountId,
    String? contactId,
    required this.frequency,
    this.interval = 1,
    required DateTime startDate,
    DateTime? endDate,
    required DateTime nextRunDate,
    this.isActive = true,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) : id = DomainValidators.requireUuid(id, 'id'),
       name = DomainValidators.requireNonEmpty(name, 'name'),
       amountMinor = DomainValidators.requirePositiveMinor(
         amountMinor,
         'amountMinor',
       ),
       currencyCode = DomainValidators.requireCurrencyCode(
         currencyCode,
         'currencyCode',
       ),
       ledgerId = DomainValidators.optionalUuid(ledgerId, 'ledgerId'),
       accountId = DomainValidators.requireUuid(accountId, 'accountId'),
       destinationAccountId = DomainValidators.optionalUuid(
         destinationAccountId,
         'destinationAccountId',
       ),
       contactId = DomainValidators.optionalUuid(contactId, 'contactId'),
       startDate = startDate.toUtc(),
       endDate = endDate?.toUtc(),
       nextRunDate = nextRunDate.toUtc(),
       createdAt = createdAt.toUtc(),
       updatedAt = updatedAt.toUtc() {
    if (interval < 1) {
      throw const DomainValidationException(
        field: 'interval',
        message: 'interval must be at least 1.',
      );
    }

    if (transactionType == TransactionType.transfer) {
      if (this.destinationAccountId == null) {
        throw const DomainValidationException(
          field: 'destinationAccountId',
          message: 'Recurring transfer requires a destinationAccountId.',
        );
      }
      if (this.destinationAccountId == this.accountId) {
        throw const DomainValidationException(
          field: 'destinationAccountId',
          message: 'Self-transfers are not allowed.',
        );
      }
    } else {
      if (this.destinationAccountId != null) {
        throw const DomainValidationException(
          field: 'destinationAccountId',
          message:
              'destinationAccountId is only valid for transfer recurring rules.',
        );
      }
      if (this.ledgerId == null) {
        throw DomainValidationException(
          field: 'ledgerId',
          message:
              '${transactionType.name} recurring rule requires a ledgerId.',
        );
      }
    }

    if (this.endDate != null) {
      DomainValidators.requireDateOrder(
        this.startDate,
        this.endDate!,
        'startDate',
        'endDate',
      );
    }
    DomainValidators.requireDateOrder(
      this.startDate,
      this.nextRunDate,
      'startDate',
      'nextRunDate',
    );
    DomainValidators.requireDateOrder(
      this.createdAt,
      this.updatedAt,
      'createdAt',
      'updatedAt',
    );
  }

  final String id;
  final String name;
  final TransactionType transactionType;
  final int amountMinor;
  final String currencyCode;
  final String? ledgerId;
  final String accountId;
  final String? destinationAccountId;
  final String? contactId;
  final RecurringFrequency frequency;
  final int interval;
  final DateTime startDate;
  final DateTime? endDate;
  final DateTime nextRunDate;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  RecurringRule copyWith({
    String? id,
    String? name,
    TransactionType? transactionType,
    int? amountMinor,
    String? currencyCode,
    String? ledgerId,
    bool clearLedgerId = false,
    String? accountId,
    String? destinationAccountId,
    bool clearDestinationAccountId = false,
    String? contactId,
    bool clearContactId = false,
    RecurringFrequency? frequency,
    int? interval,
    DateTime? startDate,
    DateTime? endDate,
    bool clearEndDate = false,
    DateTime? nextRunDate,
    bool? isActive,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return RecurringRule(
      id: id ?? this.id,
      name: name ?? this.name,
      transactionType: transactionType ?? this.transactionType,
      amountMinor: amountMinor ?? this.amountMinor,
      currencyCode: currencyCode ?? this.currencyCode,
      ledgerId: clearLedgerId ? null : (ledgerId ?? this.ledgerId),
      accountId: accountId ?? this.accountId,
      destinationAccountId: clearDestinationAccountId
          ? null
          : (destinationAccountId ?? this.destinationAccountId),
      contactId: clearContactId ? null : (contactId ?? this.contactId),
      frequency: frequency ?? this.frequency,
      interval: interval ?? this.interval,
      startDate: startDate ?? this.startDate,
      endDate: clearEndDate ? null : (endDate ?? this.endDate),
      nextRunDate: nextRunDate ?? this.nextRunDate,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'transactionType': transactionType.name,
      'amountMinor': amountMinor,
      'currencyCode': currencyCode,
      'ledgerId': ledgerId,
      'accountId': accountId,
      'destinationAccountId': destinationAccountId,
      'contactId': contactId,
      'frequency': frequency.name,
      'interval': interval,
      'startDate': startDate.toIso8601String(),
      'endDate': endDate?.toIso8601String(),
      'nextRunDate': nextRunDate.toIso8601String(),
      'isActive': isActive,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory RecurringRule.fromJson(Map<String, dynamic> json) {
    return RecurringRule(
      id: DomainValidators.requireStringJson(json, 'id'),
      name: DomainValidators.requireStringJson(json, 'name'),
      transactionType: DomainValidators.requireEnumJson(
        TransactionType.values,
        json,
        'transactionType',
      ),
      amountMinor: DomainValidators.requireIntJson(json, 'amountMinor'),
      currencyCode: DomainValidators.requireStringJson(json, 'currencyCode'),
      ledgerId: DomainValidators.optionalStringJson(json, 'ledgerId'),
      accountId: DomainValidators.requireStringJson(json, 'accountId'),
      destinationAccountId: DomainValidators.optionalStringJson(
        json,
        'destinationAccountId',
      ),
      contactId: DomainValidators.optionalStringJson(json, 'contactId'),
      frequency: DomainValidators.requireEnumJson(
        RecurringFrequency.values,
        json,
        'frequency',
      ),
      interval: DomainValidators.optionalIntJson(json, 'interval') ?? 1,
      startDate: DomainValidators.requireDateTimeJson(json, 'startDate'),
      endDate: DomainValidators.optionalDateTimeJson(json, 'endDate'),
      nextRunDate: DomainValidators.requireDateTimeJson(json, 'nextRunDate'),
      isActive: DomainValidators.requireBoolJson(
        json,
        'isActive',
        defaultValue: true,
      ),
      createdAt: DomainValidators.requireDateTimeJson(json, 'createdAt'),
      updatedAt: DomainValidators.requireDateTimeJson(json, 'updatedAt'),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RecurringRule &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          transactionType == other.transactionType &&
          amountMinor == other.amountMinor &&
          currencyCode == other.currencyCode &&
          ledgerId == other.ledgerId &&
          accountId == other.accountId &&
          destinationAccountId == other.destinationAccountId &&
          contactId == other.contactId &&
          frequency == other.frequency &&
          interval == other.interval &&
          startDate == other.startDate &&
          endDate == other.endDate &&
          nextRunDate == other.nextRunDate &&
          isActive == other.isActive &&
          createdAt == other.createdAt &&
          updatedAt == other.updatedAt;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    transactionType,
    amountMinor,
    currencyCode,
    ledgerId,
    accountId,
    destinationAccountId,
    contactId,
    frequency,
    interval,
    startDate,
    endDate,
    nextRunDate,
    isActive,
    createdAt,
    updatedAt,
  );
}
