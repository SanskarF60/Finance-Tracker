import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/domain/entities/contact.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/contacts/presentation/contact_view_model.dart';
import 'package:uuid/uuid.dart';

/// Modal bottom sheet for creating or editing a [Contact] (Person / Vendor).
class ContactFormSheet extends ConsumerStatefulWidget {
  const ContactFormSheet({this.initialContact, super.key});

  final Contact? initialContact;

  static Future<Contact?> show(
    BuildContext context, {
    Contact? initialContact,
  }) {
    return AppBottomSheet.show<Contact>(
      context,
      title: initialContact == null ? 'Add Contact' : 'Edit Contact',
      child: ContactFormSheet(initialContact: initialContact),
    );
  }

  @override
  ConsumerState<ContactFormSheet> createState() => _ContactFormSheetState();
}

class _ContactFormSheetState extends ConsumerState<ContactFormSheet> {
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _emailController;
  late final TextEditingController _notesController;
  late ContactType _type;

  String? _nameError;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialContact;
    _nameController = TextEditingController(text: initial?.name ?? '');
    _phoneController = TextEditingController(text: initial?.phone ?? '');
    _emailController = TextEditingController(text: initial?.email ?? '');
    _notesController = TextEditingController(text: initial?.notes ?? '');
    _type = initial?.type ?? ContactType.person;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _pickType() async {
    final chosen = await AppBottomSheet.show<ContactType>(
      context,
      title: 'Contact Type',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: ContactType.values
            .map(
              (type) => ListTile(
                title: Text(type.displayLabel),
                trailing: type == _type
                    ? Icon(
                        Icons.check_rounded,
                        color: Theme.of(context).colorScheme.primary,
                      )
                    : null,
                onTap: () => Navigator.of(context).pop(type),
              ),
            )
            .toList(),
      ),
    );
    if (chosen != null && mounted) {
      setState(() => _type = chosen);
    }
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    setState(() {
      _nameError = name.isEmpty ? 'Contact name is required.' : null;
    });
    if (_nameError != null) return;

    setState(() => _isSaving = true);
    try {
      final now = DateTime.now().toUtc();
      final existing = widget.initialContact;
      final contact = Contact(
        id: existing?.id ?? const Uuid().v4(),
        name: name,
        type: _type,
        phone: _phoneController.text.trim().isEmpty
            ? null
            : _phoneController.text.trim(),
        email: _emailController.text.trim().isEmpty
            ? null
            : _emailController.text.trim(),
        notes: _notesController.text.trim().isEmpty
            ? null
            : _notesController.text.trim(),
        isArchived: existing?.isArchived ?? false,
        createdAt: existing?.createdAt ?? now,
        updatedAt: now,
      );

      await ref.read(financeStateProvider.notifier).saveContact(contact);
      if (mounted) {
        Navigator.of(context).pop(contact);
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _importFromPhone() async {
    final picked = await ref
        .read(phoneContactPickerServiceProvider)
        .pickContact();
    if (picked == null || !mounted) return;
    setState(() {
      _nameController.text = picked.name;
      if (picked.phone != null) _phoneController.text = picked.phone!;
      if (picked.email != null) _emailController.text = picked.email!;
      _type = ContactType.person;
      _nameError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.initialContact == null) ...[
          OutlinedButton.icon(
            onPressed: _isSaving ? null : _importFromPhone,
            icon: const Icon(Icons.contacts_outlined),
            label: const Text('Import from Phone Contacts'),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        AppTextField(
          controller: _nameController,
          label: 'Name',
          hint: 'e.g. Alex, Acme Supplies',
          errorText: _nameError,
          enabled: !_isSaving,
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: AppSpacing.md),
        AppSelectorField(
          label: 'Type',
          valueText: _type.displayLabel,
          leadingIcon: Icons.person_outline_rounded,
          enabled: !_isSaving,
          onTap: _pickType,
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          controller: _phoneController,
          label: 'Phone (optional)',
          keyboardType: TextInputType.phone,
          enabled: !_isSaving,
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          controller: _emailController,
          label: 'Email (optional)',
          keyboardType: TextInputType.emailAddress,
          enabled: !_isSaving,
        ),
        const SizedBox(height: AppSpacing.md),
        AppTextField(
          controller: _notesController,
          label: 'Notes (optional)',
          maxLines: 2,
          enabled: !_isSaving,
        ),
        const SizedBox(height: AppSpacing.xl),
        AppPrimaryButton(
          label: widget.initialContact == null
              ? 'Save Contact'
              : 'Update Contact',
          isFullWidth: true,
          isLoading: _isSaving,
          onPressed: _submit,
        ),
      ],
    );
  }
}
