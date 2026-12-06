import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/domain/value_objects/domain_validation.dart';

/// Immutable hierarchical ledger (category or sub-ledger).
class Ledger {
  Ledger({
    required String id,
    required String name,
    String? parentId,
    required this.type,
    required String icon,
    required this.color,
    this.allowChildren = true,
    this.sortOrder = 0,
    this.isArchived = false,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) : id = DomainValidators.requireUuid(id, 'id'),
       name = DomainValidators.requireNonEmpty(name, 'name'),
       parentId = DomainValidators.optionalUuid(parentId, 'parentId'),
       icon = DomainValidators.requireNonEmpty(icon, 'icon'),
       createdAt = createdAt.toUtc(),
       updatedAt = updatedAt.toUtc() {
    if (this.parentId == this.id) {
      throw const DomainValidationException(
        field: 'parentId',
        message: 'A ledger cannot be its own parent.',
      );
    }
    if (sortOrder < 0) {
      throw const DomainValidationException(
        field: 'sortOrder',
        message: 'sortOrder must be non-negative.',
      );
    }
    DomainValidators.requireDateOrder(
      this.createdAt,
      this.updatedAt,
      'createdAt',
      'updatedAt',
    );
  }

  final String id;
  final String name;
  final String? parentId;
  final LedgerType type;
  final String icon;
  final int color;
  final bool allowChildren;
  final int sortOrder;
  final bool isArchived;
  final DateTime createdAt;
  final DateTime updatedAt;

  Ledger copyWith({
    String? id,
    String? name,
    String? parentId,
    bool clearParentId = false,
    LedgerType? type,
    String? icon,
    int? color,
    bool? allowChildren,
    int? sortOrder,
    bool? isArchived,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Ledger(
      id: id ?? this.id,
      name: name ?? this.name,
      parentId: clearParentId ? null : (parentId ?? this.parentId),
      type: type ?? this.type,
      icon: icon ?? this.icon,
      color: color ?? this.color,
      allowChildren: allowChildren ?? this.allowChildren,
      sortOrder: sortOrder ?? this.sortOrder,
      isArchived: isArchived ?? this.isArchived,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'parentId': parentId,
      'type': type.name,
      'icon': icon,
      'color': color,
      'allowChildren': allowChildren,
      'sortOrder': sortOrder,
      'isArchived': isArchived,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory Ledger.fromJson(Map<String, dynamic> json) {
    return Ledger(
      id: DomainValidators.requireStringJson(json, 'id'),
      name: DomainValidators.requireStringJson(json, 'name'),
      parentId: DomainValidators.optionalStringJson(json, 'parentId'),
      type: DomainValidators.requireEnumJson(LedgerType.values, json, 'type'),
      icon: DomainValidators.requireStringJson(json, 'icon'),
      color: DomainValidators.requireIntJson(json, 'color'),
      allowChildren: DomainValidators.requireBoolJson(
        json,
        'allowChildren',
        defaultValue: true,
      ),
      sortOrder: DomainValidators.optionalIntJson(json, 'sortOrder') ?? 0,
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
      other is Ledger &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          parentId == other.parentId &&
          type == other.type &&
          icon == other.icon &&
          color == other.color &&
          allowChildren == other.allowChildren &&
          sortOrder == other.sortOrder &&
          isArchived == other.isArchived &&
          createdAt == other.createdAt &&
          updatedAt == other.updatedAt;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    parentId,
    type,
    icon,
    color,
    allowChildren,
    sortOrder,
    isArchived,
    createdAt,
    updatedAt,
  );
}
