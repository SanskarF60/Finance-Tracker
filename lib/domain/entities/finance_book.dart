import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/domain/value_objects/domain_validation.dart';

/// Immutable root finance book representing a personal or business ledger set.
class FinanceBook {
  FinanceBook({
    required String id,
    required String name,
    required this.type,
    required String currencyCode,
    this.isArchived = false,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) : id = DomainValidators.requireUuid(id, 'id'),
       name = DomainValidators.requireNonEmpty(name, 'name'),
       currencyCode = DomainValidators.requireCurrencyCode(
         currencyCode,
         'currencyCode',
       ),
       createdAt = createdAt.toUtc(),
       updatedAt = updatedAt.toUtc() {
    DomainValidators.requireDateOrder(
      this.createdAt,
      this.updatedAt,
      'createdAt',
      'updatedAt',
    );
  }

  final String id;
  final String name;
  final BookType type;
  final String currencyCode;
  final bool isArchived;
  final DateTime createdAt;
  final DateTime updatedAt;

  FinanceBook copyWith({
    String? id,
    String? name,
    BookType? type,
    String? currencyCode,
    bool? isArchived,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return FinanceBook(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      currencyCode: currencyCode ?? this.currencyCode,
      isArchived: isArchived ?? this.isArchived,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'type': type.name,
      'currencyCode': currencyCode,
      'isArchived': isArchived,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory FinanceBook.fromJson(Map<String, dynamic> json) {
    return FinanceBook(
      id: DomainValidators.requireStringJson(json, 'id'),
      name: DomainValidators.requireStringJson(json, 'name'),
      type: DomainValidators.requireEnumJson(BookType.values, json, 'type'),
      currencyCode: DomainValidators.requireStringJson(json, 'currencyCode'),
      isArchived: DomainValidators.requireBoolJson(
        json,
        'isArchived',
        defaultValue: false,
      ),
      createdAt: DomainValidators.requireDateTimeJson(json, 'createdAt'),
      updatedAt: DomainValidators.requireDateTimeJson(json, 'updatedAt'),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FinanceBook &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          type == other.type &&
          currencyCode == other.currencyCode &&
          isArchived == other.isArchived &&
          createdAt == other.createdAt &&
          updatedAt == other.updatedAt;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    type,
    currencyCode,
    isArchived,
    createdAt,
    updatedAt,
  );
}
