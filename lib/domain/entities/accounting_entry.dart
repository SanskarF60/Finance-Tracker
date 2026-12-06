import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/domain/value_objects/domain_validation.dart';

/// Immutable explicit accounting entry used for balance sheet derivations and
/// explicit accounting adjustments.
class AccountingEntry {
  AccountingEntry({
    required String id,
    String? transactionId,
    required String accountId,
    required String ledgerId,
    String? contactId,
    required this.direction,
    required int amountMinor,
    required String currencyCode,
    required DateTime entryDate,
    String? memo,
    this.isAdjustment = false,
    required DateTime createdAt,
  }) : id = DomainValidators.requireUuid(id, 'id'),
       transactionId = DomainValidators.optionalUuid(
         transactionId,
         'transactionId',
       ),
       accountId = DomainValidators.requireUuid(accountId, 'accountId'),
       ledgerId = DomainValidators.requireUuid(ledgerId, 'ledgerId'),
       contactId = DomainValidators.optionalUuid(contactId, 'contactId'),
       amountMinor = DomainValidators.requirePositiveMinor(
         amountMinor,
         'amountMinor',
       ),
       currencyCode = DomainValidators.requireCurrencyCode(
         currencyCode,
         'currencyCode',
       ),
       entryDate = entryDate.toUtc(),
       memo = DomainValidators.optionalTrimmed(memo),
       createdAt = createdAt.toUtc();

  final String id;
  final String? transactionId;
  final String accountId;
  final String ledgerId;
  final String? contactId;
  final AccountingEntryDirection direction;
  final int amountMinor;
  final String currencyCode;
  final DateTime entryDate;
  final String? memo;
  final bool isAdjustment;
  final DateTime createdAt;

  AccountingEntry copyWith({
    String? id,
    String? transactionId,
    bool clearTransactionId = false,
    String? accountId,
    String? ledgerId,
    String? contactId,
    bool clearContactId = false,
    AccountingEntryDirection? direction,
    int? amountMinor,
    String? currencyCode,
    DateTime? entryDate,
    String? memo,
    bool clearMemo = false,
    bool? isAdjustment,
    DateTime? createdAt,
  }) {
    return AccountingEntry(
      id: id ?? this.id,
      transactionId: clearTransactionId
          ? null
          : (transactionId ?? this.transactionId),
      accountId: accountId ?? this.accountId,
      ledgerId: ledgerId ?? this.ledgerId,
      contactId: clearContactId ? null : (contactId ?? this.contactId),
      direction: direction ?? this.direction,
      amountMinor: amountMinor ?? this.amountMinor,
      currencyCode: currencyCode ?? this.currencyCode,
      entryDate: entryDate ?? this.entryDate,
      memo: clearMemo ? null : (memo ?? this.memo),
      isAdjustment: isAdjustment ?? this.isAdjustment,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'transactionId': transactionId,
      'accountId': accountId,
      'ledgerId': ledgerId,
      'contactId': contactId,
      'direction': direction.name,
      'amountMinor': amountMinor,
      'currencyCode': currencyCode,
      'entryDate': entryDate.toIso8601String(),
      'memo': memo,
      'isAdjustment': isAdjustment,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory AccountingEntry.fromJson(Map<String, dynamic> json) {
    return AccountingEntry(
      id: DomainValidators.requireStringJson(json, 'id'),
      transactionId: DomainValidators.optionalStringJson(json, 'transactionId'),
      accountId: DomainValidators.requireStringJson(json, 'accountId'),
      ledgerId: DomainValidators.requireStringJson(json, 'ledgerId'),
      contactId: DomainValidators.optionalStringJson(json, 'contactId'),
      direction: DomainValidators.requireEnumJson(
        AccountingEntryDirection.values,
        json,
        'direction',
      ),
      amountMinor: DomainValidators.requireIntJson(json, 'amountMinor'),
      currencyCode: DomainValidators.requireStringJson(json, 'currencyCode'),
      entryDate: DomainValidators.requireDateTimeJson(json, 'entryDate'),
      memo: DomainValidators.optionalStringJson(json, 'memo'),
      isAdjustment: DomainValidators.requireBoolJson(
        json,
        'isAdjustment',
        defaultValue: false,
      ),
      createdAt: DomainValidators.requireDateTimeJson(json, 'createdAt'),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AccountingEntry &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          transactionId == other.transactionId &&
          accountId == other.accountId &&
          ledgerId == other.ledgerId &&
          contactId == other.contactId &&
          direction == other.direction &&
          amountMinor == other.amountMinor &&
          currencyCode == other.currencyCode &&
          entryDate == other.entryDate &&
          memo == other.memo &&
          isAdjustment == other.isAdjustment &&
          createdAt == other.createdAt;

  @override
  int get hashCode => Object.hash(
    id,
    transactionId,
    accountId,
    ledgerId,
    contactId,
    direction,
    amountMinor,
    currencyCode,
    entryDate,
    memo,
    isAdjustment,
    createdAt,
  );
}
