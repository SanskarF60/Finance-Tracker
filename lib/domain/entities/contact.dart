import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/domain/value_objects/domain_validation.dart';

/// Immutable contact (merchant, customer, vendor, or person).
class Contact {
  Contact({
    required String id,
    required String name,
    required this.type,
    String? email,
    String? phone,
    String? notes,
    this.isArchived = false,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) : id = DomainValidators.requireUuid(id, 'id'),
       name = DomainValidators.requireNonEmpty(name, 'name'),
       email = DomainValidators.optionalTrimmed(email),
       phone = DomainValidators.optionalTrimmed(phone),
       notes = DomainValidators.optionalTrimmed(notes),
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
  final ContactType type;
  final String? email;
  final String? phone;
  final String? notes;
  final bool isArchived;
  final DateTime createdAt;
  final DateTime updatedAt;

  Contact copyWith({
    String? id,
    String? name,
    ContactType? type,
    String? email,
    bool clearEmail = false,
    String? phone,
    bool clearPhone = false,
    String? notes,
    bool clearNotes = false,
    bool? isArchived,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Contact(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      email: clearEmail ? null : (email ?? this.email),
      phone: clearPhone ? null : (phone ?? this.phone),
      notes: clearNotes ? null : (notes ?? this.notes),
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
      'email': email,
      'phone': phone,
      'notes': notes,
      'isArchived': isArchived,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory Contact.fromJson(Map<String, dynamic> json) {
    return Contact(
      id: DomainValidators.requireStringJson(json, 'id'),
      name: DomainValidators.requireStringJson(json, 'name'),
      type: DomainValidators.requireEnumJson(ContactType.values, json, 'type'),
      email: DomainValidators.optionalStringJson(json, 'email'),
      phone: DomainValidators.optionalStringJson(json, 'phone'),
      notes: DomainValidators.optionalStringJson(json, 'notes'),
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
      other is Contact &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          type == other.type &&
          email == other.email &&
          phone == other.phone &&
          notes == other.notes &&
          isArchived == other.isArchived &&
          createdAt == other.createdAt &&
          updatedAt == other.updatedAt;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    type,
    email,
    phone,
    notes,
    isArchived,
    createdAt,
    updatedAt,
  );
}
