import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/domain/value_objects/domain_validation.dart';

/// Immutable financial transaction supporting income, expense, transfer, and
/// explicit accounting adjustments.
class Transaction {
  Transaction({
    required String id,
    required this.type,
    required this.amountMinor,
    required String currencyCode,
    String? ledgerId,
    required String accountId,
    String? destinationAccountId,
    String? contactId,
    required DateTime transactionDate,
    String? note,
    String? referenceNumber,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) : id = DomainValidators.requireUuid(id, 'id'),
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
       transactionDate = transactionDate.toUtc(),
       note = DomainValidators.optionalTrimmed(note),
       referenceNumber = DomainValidators.optionalTrimmed(referenceNumber),
       createdAt = createdAt.toUtc(),
       updatedAt = updatedAt.toUtc() {
    if (type == TransactionType.adjustment) {
      DomainValidators.requireNonZeroMinor(amountMinor, 'amountMinor');
    } else {
      DomainValidators.requirePositiveMinor(amountMinor, 'amountMinor');
    }

    if (type == TransactionType.transfer) {
      if (this.destinationAccountId == null) {
        throw const DomainValidationException(
          field: 'destinationAccountId',
          message: 'Transfer transactions require a destinationAccountId.',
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
              'destinationAccountId is only valid for transfer transactions.',
        );
      }
      if (this.ledgerId == null) {
        throw DomainValidationException(
          field: 'ledgerId',
          message: '${type.name} transactions require a ledgerId.',
        );
      }
    }

    DomainValidators.requireDateOrder(
      this.createdAt,
      this.updatedAt,
      'createdAt',
      'updatedAt',
    );
  }

  final String id;
  final TransactionType type;
  final int amountMinor;
  final String currencyCode;
  final String? ledgerId;
  final String accountId;
  final String? destinationAccountId;
  final String? contactId;
  final DateTime transactionDate;
  final String? note;
  final String? referenceNumber;
  final DateTime createdAt;
  final DateTime updatedAt;

  Transaction copyWith({
    String? id,
    TransactionType? type,
    int? amountMinor,
    String? currencyCode,
    String? ledgerId,
    bool clearLedgerId = false,
    String? accountId,
    String? destinationAccountId,
    bool clearDestinationAccountId = false,
    String? contactId,
    bool clearContactId = false,
    DateTime? transactionDate,
    String? note,
    bool clearNote = false,
    String? referenceNumber,
    bool clearReferenceNumber = false,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Transaction(
      id: id ?? this.id,
      type: type ?? this.type,
      amountMinor: amountMinor ?? this.amountMinor,
      currencyCode: currencyCode ?? this.currencyCode,
      ledgerId: clearLedgerId ? null : (ledgerId ?? this.ledgerId),
      accountId: accountId ?? this.accountId,
      destinationAccountId: clearDestinationAccountId
          ? null
          : (destinationAccountId ?? this.destinationAccountId),
      contactId: clearContactId ? null : (contactId ?? this.contactId),
      transactionDate: transactionDate ?? this.transactionDate,
      note: clearNote ? null : (note ?? this.note),
      referenceNumber: clearReferenceNumber
          ? null
          : (referenceNumber ?? this.referenceNumber),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'type': type.name,
      'amountMinor': amountMinor,
      'currencyCode': currencyCode,
      'ledgerId': ledgerId,
      'accountId': accountId,
      'destinationAccountId': destinationAccountId,
      'contactId': contactId,
      'transactionDate': transactionDate.toIso8601String(),
      'note': note,
      'referenceNumber': referenceNumber,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory Transaction.fromJson(Map<String, dynamic> json) {
    return Transaction(
      id: DomainValidators.requireStringJson(json, 'id'),
      type: DomainValidators.requireEnumJson(
        TransactionType.values,
        json,
        'type',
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
      transactionDate: DomainValidators.requireDateTimeJson(
        json,
        'transactionDate',
      ),
      note: DomainValidators.optionalStringJson(json, 'note'),
      referenceNumber: DomainValidators.optionalStringJson(
        json,
        'referenceNumber',
      ),
      createdAt: DomainValidators.requireDateTimeJson(json, 'createdAt'),
      updatedAt: DomainValidators.requireDateTimeJson(json, 'updatedAt'),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Transaction &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          type == other.type &&
          amountMinor == other.amountMinor &&
          currencyCode == other.currencyCode &&
          ledgerId == other.ledgerId &&
          accountId == other.accountId &&
          destinationAccountId == other.destinationAccountId &&
          contactId == other.contactId &&
          transactionDate == other.transactionDate &&
          note == other.note &&
          referenceNumber == other.referenceNumber &&
          createdAt == other.createdAt &&
          updatedAt == other.updatedAt;

  @override
  int get hashCode => Object.hash(
    id,
    type,
    amountMinor,
    currencyCode,
    ledgerId,
    accountId,
    destinationAccountId,
    contactId,
    transactionDate,
    note,
    referenceNumber,
    createdAt,
    updatedAt,
  );
}
