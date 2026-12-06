import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/domain/value_objects/domain_validation.dart';

/// Immutable financial account (cash, bank, card, wallet, loan, etc.).
///
/// [openingBalanceMinor] is not income; it represents the initial balance at
/// [openingDate].
class Account {
  Account({
    required String id,
    required String name,
    required this.type,
    required this.openingBalanceMinor,
    required String currencyCode,
    required DateTime openingDate,
    this.isArchived = false,
  }) : id = DomainValidators.requireUuid(id, 'id'),
       name = DomainValidators.requireNonEmpty(name, 'name'),
       currencyCode = DomainValidators.requireCurrencyCode(
         currencyCode,
         'currencyCode',
       ),
       openingDate = openingDate.toUtc();

  final String id;
  final String name;
  final AccountType type;
  final int openingBalanceMinor;
  final String currencyCode;
  final DateTime openingDate;
  final bool isArchived;

  Account copyWith({
    String? id,
    String? name,
    AccountType? type,
    int? openingBalanceMinor,
    String? currencyCode,
    DateTime? openingDate,
    bool? isArchived,
  }) {
    return Account(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      openingBalanceMinor: openingBalanceMinor ?? this.openingBalanceMinor,
      currencyCode: currencyCode ?? this.currencyCode,
      openingDate: openingDate ?? this.openingDate,
      isArchived: isArchived ?? this.isArchived,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'type': type.name,
      'openingBalanceMinor': openingBalanceMinor,
      'currencyCode': currencyCode,
      'openingDate': openingDate.toIso8601String(),
      'isArchived': isArchived,
    };
  }

  factory Account.fromJson(Map<String, dynamic> json) {
    return Account(
      id: DomainValidators.requireStringJson(json, 'id'),
      name: DomainValidators.requireStringJson(json, 'name'),
      type: DomainValidators.requireEnumJson(AccountType.values, json, 'type'),
      openingBalanceMinor: DomainValidators.requireIntJson(
        json,
        'openingBalanceMinor',
      ),
      currencyCode: DomainValidators.requireStringJson(json, 'currencyCode'),
      openingDate: DomainValidators.requireDateTimeJson(json, 'openingDate'),
      isArchived: DomainValidators.requireBoolJson(
        json,
        'isArchived',
        defaultValue: false,
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Account &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          type == other.type &&
          openingBalanceMinor == other.openingBalanceMinor &&
          currencyCode == other.currencyCode &&
          openingDate == other.openingDate &&
          isArchived == other.isArchived;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    type,
    openingBalanceMinor,
    currencyCode,
    openingDate,
    isArchived,
  );
}
