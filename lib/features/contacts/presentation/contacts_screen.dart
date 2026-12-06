import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/contacts/presentation/contact_form_sheet.dart';
import 'package:my_expense_book/features/contacts/presentation/contact_view_model.dart';

class ContactsScreen extends ConsumerStatefulWidget {
  const ContactsScreen({super.key});

  @override
  ConsumerState<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends ConsumerState<ContactsScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  ContactType? _selectedType;
  bool _showArchived = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Contact> _filterContacts(List<Contact> contacts) {
    final normalized = _query.trim().toLowerCase();
    final filtered = contacts.where((contact) {
      if (!_showArchived && contact.isArchived) return false;
      if (_selectedType != null && contact.type != _selectedType) return false;
      if (normalized.isEmpty) return true;

      final inName = contact.name.toLowerCase().contains(normalized);
      final inPhone = (contact.phone ?? '').toLowerCase().contains(normalized);
      final inEmail = (contact.email ?? '').toLowerCase().contains(normalized);
      return inName || inPhone || inEmail;
    }).toList();

    filtered.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    final financeAsync = ref.watch(financeStateProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Contacts'),
        actions: [
          FilterChip(
            label: const Text('Archived'),
            selected: _showArchived,
            onSelected: (value) => setState(() => _showArchived = value),
          ),
          const SizedBox(width: AppSpacing.md),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => ContactFormSheet.show(context),
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Add Contact'),
      ),
      body: financeAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => AppErrorState(
          title: 'Failed to load contacts',
          message: '$err',
          onRetry: () => ref.read(financeStateProvider.notifier).retry(),
        ),
        data: (state) {
          if (state.contacts.isEmpty) {
            return AppEmptyState(
              icon: Icons.people_outline_rounded,
              title: 'No contacts yet',
              description:
                  'Add people, vendors, or customers you transact with. Contacts stay local on your device.',
              actionLabel: 'Add Contact',
              onAction: () => ContactFormSheet.show(context),
            );
          }

          final filtered = _filterContacts(state.contacts);
          final currencyCode = state.settings.defaultCurrencyCode;
          final hasActiveFilters =
              _query.trim().isNotEmpty ||
              _selectedType != null ||
              _showArchived;

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  AppSpacing.sm,
                ),
                child: Column(
                  children: [
                    TextField(
                      controller: _searchController,
                      onChanged: (value) => setState(() => _query = value),
                      decoration: InputDecoration(
                        hintText: 'Search name, phone, or email',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _query.isNotEmpty
                            ? IconButton(
                                tooltip: 'Clear search',
                                icon: const Icon(Icons.close_rounded),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _query = '');
                                },
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    SizedBox(
                      height: 36,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          ChoiceChip(
                            label: const Text('All'),
                            selected: _selectedType == null,
                            onSelected: (_) =>
                                setState(() => _selectedType = null),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          for (final type in ContactType.values) ...[
                            ChoiceChip(
                              label: Text(type.displayLabel),
                              selected: _selectedType == type,
                              onSelected: (_) => setState(
                                () => _selectedType = _selectedType == type
                                    ? null
                                    : type,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.xs),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? AppEmptyState(
                        icon: Icons.search_off_rounded,
                        title: 'No matching contacts',
                        description:
                            'Try adjusting your search or filter settings.',
                        actionLabel: hasActiveFilters ? 'Clear Filters' : null,
                        onAction: hasActiveFilters
                            ? () {
                                _searchController.clear();
                                setState(() {
                                  _query = '';
                                  _selectedType = null;
                                  _showArchived = false;
                                });
                              }
                            : null,
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.lg,
                          AppSpacing.xs,
                          AppSpacing.lg,
                          AppSpacing.xxxl + AppSpacing.xl,
                        ),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: AppSpacing.sm),
                        itemBuilder: (context, index) {
                          final contact = filtered[index];
                          final totals = ContactTotals.compute(
                            contactId: contact.id,
                            transactionsDesc: state.transactions,
                          );

                          final subtitleParts = <String>[
                            if (contact.phone != null &&
                                contact.phone!.isNotEmpty)
                              contact.phone!,
                            if (contact.email != null &&
                                contact.email!.isNotEmpty)
                              contact.email!,
                          ];

                          return Card(
                            margin: EdgeInsets.zero,
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () =>
                                  context.push('/contacts/${contact.id}'),
                              child: Padding(
                                padding: const EdgeInsets.all(AppSpacing.md),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        CircleAvatar(
                                          radius: 20,
                                          backgroundColor:
                                              colorScheme.primaryContainer,
                                          foregroundColor:
                                              colorScheme.onPrimaryContainer,
                                          child: Text(
                                            contact.name.isNotEmpty
                                                ? contact.name[0].toUpperCase()
                                                : '?',
                                            style: theme.textTheme.titleMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                        ),
                                        const SizedBox(width: AppSpacing.md),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Flexible(
                                                    child: Text(
                                                      contact.name,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: theme
                                                          .textTheme
                                                          .titleSmall
                                                          ?.copyWith(
                                                            fontWeight:
                                                                FontWeight.w600,
                                                          ),
                                                    ),
                                                  ),
                                                  const SizedBox(
                                                    width: AppSpacing.xs,
                                                  ),
                                                  AppStatusBadge(
                                                    label: contact
                                                        .type
                                                        .displayLabel,
                                                  ),
                                                  if (contact.isArchived) ...[
                                                    const SizedBox(
                                                      width: AppSpacing.xs,
                                                    ),
                                                    const AppStatusBadge(
                                                      label: 'Archived',
                                                      tone: StatusTone.warning,
                                                    ),
                                                  ],
                                                ],
                                              ),
                                              if (subtitleParts.isNotEmpty) ...[
                                                const SizedBox(height: 2),
                                                Text(
                                                  subtitleParts.join(' • '),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: theme
                                                      .textTheme
                                                      .bodySmall
                                                      ?.copyWith(
                                                        color: colorScheme
                                                            .onSurfaceVariant,
                                                      ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        Icon(
                                          Icons.chevron_right_rounded,
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: AppSpacing.sm),
                                    const Divider(height: 1),
                                    const SizedBox(height: AppSpacing.sm),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: _MiniAmountStat(
                                            label: 'Paid',
                                            minorUnits: totals.totalPaidMinor,
                                            currencyCode: currencyCode,
                                            tone: AmountTone.expense,
                                          ),
                                        ),
                                        const SizedBox(width: AppSpacing.md),
                                        Expanded(
                                          child: _MiniAmountStat(
                                            label: 'Received',
                                            minorUnits:
                                                totals.totalReceivedMinor,
                                            currencyCode: currencyCode,
                                            tone: AmountTone.income,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _MiniAmountStat extends StatelessWidget {
  const _MiniAmountStat({
    required this.label,
    required this.minorUnits,
    required this.currencyCode,
    required this.tone,
  });

  final String label;
  final int minorUnits;
  final String currencyCode;
  final AmountTone tone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Text(
          '$label: ',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        Flexible(
          child: AmountDisplay(
            minorUnits: minorUnits,
            currencyCode: currencyCode,
            tone: minorUnits == 0 ? AmountTone.neutral : tone,
            size: AmountSize.small,
          ),
        ),
      ],
    );
  }
}
