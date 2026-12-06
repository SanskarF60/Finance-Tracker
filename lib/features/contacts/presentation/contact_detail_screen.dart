import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/contacts/presentation/contact_form_sheet.dart';
import 'package:my_expense_book/features/contacts/presentation/contact_view_model.dart';

class ContactDetailScreen extends ConsumerWidget {
  const ContactDetailScreen({required this.contactId, super.key});

  final String contactId;

  Future<void> _toggleArchive(
    BuildContext context,
    WidgetRef ref,
    Contact contact,
  ) async {
    final updated = contact.copyWith(
      isArchived: !contact.isArchived,
      updatedAt: DateTime.now(),
    );
    await ref.read(financeStateProvider.notifier).saveContact(updated);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          updated.isArchived ? 'Contact archived.' : 'Contact restored.',
        ),
      ),
    );
  }

  Future<void> _deleteContact(
    BuildContext context,
    WidgetRef ref,
    Contact contact,
    int linkedCount,
  ) async {
    if (linkedCount > 0) {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Cannot Delete Contact'),
          content: Text(
            '${contact.name} is linked to $linkedCount '
            'transaction${linkedCount == 1 ? '' : 's'}. '
            'Archive this contact instead to keep transaction history intact.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Close'),
            ),
            if (!contact.isArchived)
              FilledButton(
                onPressed: () {
                  Navigator.of(dialogContext).pop();
                  _toggleArchive(context, ref, contact);
                },
                child: const Text('Archive Contact'),
              ),
          ],
        ),
      );
      return;
    }

    final confirmed = await AppConfirmationDialog.show(
      context,
      title: 'Delete Contact?',
      message: 'Delete "${contact.name}" permanently?',
      confirmLabel: 'Delete',
      isDestructive: true,
    );
    if (!confirmed || !context.mounted) return;

    final router = GoRouter.of(context);
    await ref.read(financeStateProvider.notifier).deleteContact(contact.id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (router.canPop()) {
        router.pop();
      }
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final financeAsync = ref.watch(financeStateProvider);
    final theme = Theme.of(context);

    return financeAsync.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Contact')),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (err, _) => Scaffold(
        appBar: AppBar(title: const Text('Contact')),
        body: AppErrorState(
          title: 'Failed to load contact',
          message: '$err',
          onRetry: () => ref.read(financeStateProvider.notifier).retry(),
        ),
      ),
      data: (state) {
        final contact = state.contacts.cast<Contact?>().firstWhere(
          (c) => c?.id == contactId,
          orElse: () => null,
        );

        if (contact == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Contact')),
            body: AppEmptyState(
              icon: Icons.person_off_outlined,
              title: 'Contact not found',
              description:
                  'This contact may have been removed. Linked transactions keep their own records.',
              actionLabel: 'Back to Contacts',
              onAction: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/contacts');
                }
              },
            ),
          );
        }

        final totals = ContactTotals.compute(
          contactId: contact.id,
          transactionsDesc: state.transactions,
        );
        final currencyCode = state.settings.defaultCurrencyCode;
        final accountMap = {for (final a in state.accounts) a.id: a};
        final ledgerMap = {for (final l in state.ledgers) l.id: l};
        final dateFmt = DateFormat.yMMMd();

        return Scaffold(
          appBar: AppBar(
            title: Text(contact.name),
            actions: [
              IconButton(
                tooltip: 'Edit contact',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () =>
                    ContactFormSheet.show(context, initialContact: contact),
              ),
              PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'archive') {
                    _toggleArchive(context, ref, contact);
                  } else if (value == 'delete') {
                    _deleteContact(
                      context,
                      ref,
                      contact,
                      totals.linkedTransactions.length,
                    );
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'archive',
                    child: Text(
                      contact.isArchived
                          ? 'Restore contact'
                          : 'Archive contact',
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Text('Delete contact'),
                  ),
                ],
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          AppStatusBadge(label: contact.type.displayLabel),
                          if (contact.isArchived) ...[
                            const SizedBox(width: AppSpacing.xs),
                            const AppStatusBadge(
                              label: 'Archived',
                              tone: StatusTone.warning,
                            ),
                          ],
                        ],
                      ),
                      if (contact.phone != null &&
                          contact.phone!.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.md),
                        _DetailRow(
                          icon: Icons.phone_outlined,
                          label: 'Phone',
                          value: contact.phone!,
                        ),
                      ],
                      if (contact.email != null &&
                          contact.email!.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.sm),
                        _DetailRow(
                          icon: Icons.email_outlined,
                          label: 'Email',
                          value: contact.email!,
                        ),
                      ],
                      if (contact.notes != null &&
                          contact.notes!.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.sm),
                        _DetailRow(
                          icon: Icons.notes_rounded,
                          label: 'Notes',
                          value: contact.notes!,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: _TotalSummaryCard(
                      title: 'Total Paid',
                      minorUnits: totals.totalPaidMinor,
                      currencyCode: currencyCode,
                      tone: AmountTone.expense,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: _TotalSummaryCard(
                      title: 'Total Received',
                      minorUnits: totals.totalReceivedMinor,
                      currencyCode: currencyCode,
                      tone: AmountTone.income,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xl),
              Text(
                'Linked Transactions (${totals.linkedTransactions.length})',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              if (totals.linkedTransactions.isEmpty)
                const Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: EdgeInsets.all(AppSpacing.lg),
                    child: AppEmptyState(
                      icon: Icons.receipt_long_outlined,
                      title: 'No linked transactions',
                      description:
                          'Select this contact in Quick Add or Edit Transaction to track payments and receipts.',
                    ),
                  ),
                )
              else
                Card(
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (
                        var i = 0;
                        i < totals.linkedTransactions.length;
                        i++
                      ) ...[
                        if (i > 0) const Divider(height: 1),
                        Builder(
                          builder: (context) {
                            final tx = totals.linkedTransactions[i];
                            final account = accountMap[tx.accountId];
                            final ledger = tx.ledgerId != null
                                ? ledgerMap[tx.ledgerId!]
                                : null;
                            final kind = switch (tx.type) {
                              TransactionType.income => TransactionKind.income,
                              TransactionType.expense =>
                                TransactionKind.expense,
                              TransactionType.transfer ||
                              TransactionType.adjustment =>
                                TransactionKind.transfer,
                            };
                            final title =
                                (tx.note != null && tx.note!.trim().isNotEmpty)
                                ? tx.note!.trim()
                                : (ledger?.name ??
                                      (tx.type == TransactionType.income
                                          ? 'Income'
                                          : 'Expense'));
                            final subtitle = [
                              dateFmt.format(tx.transactionDate.toLocal()),
                              if (ledger != null) ledger.name,
                              if (account != null) account.name,
                            ].join(' • ');

                            return TransactionListTile(
                              title: title,
                              subtitle: subtitle,
                              minorUnits: tx.amountMinor,
                              kind: kind,
                              currencyCode:
                                  account?.currencyCode ?? currencyCode,
                              onTap: () => context.push('/activity/${tx.id}'),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Text(value, style: theme.textTheme.bodyMedium),
            ],
          ),
        ),
      ],
    );
  }
}

class _TotalSummaryCard extends StatelessWidget {
  const _TotalSummaryCard({
    required this.title,
    required this.minorUnits,
    required this.currencyCode,
    required this.tone,
  });

  final String title;
  final int minorUnits;
  final String currencyCode;
  final AmountTone tone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            AmountDisplay(
              minorUnits: minorUnits,
              currencyCode: currencyCode,
              tone: minorUnits == 0 ? AmountTone.neutral : tone,
              size: AmountSize.large,
            ),
          ],
        ),
      ),
    );
  }
}
