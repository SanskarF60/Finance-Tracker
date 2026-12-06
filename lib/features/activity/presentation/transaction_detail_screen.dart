import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/activity/presentation/transaction_edit_sheet.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_breadcrumbs.dart';

/// Displays full details of a [Transaction] with Edit, Duplicate, and Delete
/// (with Undo) actions.
class TransactionDetailScreen extends ConsumerWidget {
  const TransactionDetailScreen({required this.transactionId, super.key});

  final String transactionId;

  Future<void> _deleteWithUndo(
    BuildContext context,
    WidgetRef ref,
    Transaction tx,
  ) async {
    final confirmed = await AppConfirmationDialog.show(
      context,
      title: 'Delete Transaction?',
      message: 'This will remove the transaction and update all balances.',
      confirmLabel: 'Delete',
      isDestructive: true,
    );
    if (!confirmed || !context.mounted) return;

    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final notifier = ref.read(financeStateProvider.notifier);

    await notifier.deleteTransaction(tx.id);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (router.canPop()) {
        router.pop();
      }
      messenger?.clearSnackBars();
      messenger?.showSnackBar(
        SnackBar(
          content: const Text('Transaction deleted'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () {
              notifier.saveTransaction(tx);
            },
          ),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final financeAsync = ref.watch(financeStateProvider);

    return financeAsync.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (error, _) => Scaffold(
        appBar: AppBar(title: const Text('Transaction')),
        body: AppErrorState(
          title: 'Error Loading Transaction',
          message: error.toString(),
          onRetry: () => ref.read(financeStateProvider.notifier).retry(),
        ),
      ),
      data: (state) {
        final tx = state.transactions.cast<Transaction?>().firstWhere(
          (t) => t?.id == transactionId,
          orElse: () => null,
        );

        if (tx == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Transaction')),
            body: const AppEmptyState(
              title: 'Transaction Not Found',
              description: 'This transaction may have been deleted.',
            ),
          );
        }

        final accountMap = {for (final a in state.accounts) a.id: a};
        final sourceAccount = accountMap[tx.accountId];
        final destAccount = tx.destinationAccountId != null
            ? accountMap[tx.destinationAccountId!]
            : null;
        final ledger = tx.ledgerId != null
            ? state.ledgerTree.byId(tx.ledgerId!)
            : null;
        final contact = tx.contactId != null
            ? state.contacts.cast<Contact?>().firstWhere(
                (c) => c?.id == tx.contactId,
                orElse: () => null,
              )
            : null;
        final ledgerChain = ledger == null
            ? const <Ledger>[]
            : [...state.ledgerTree.ancestorsOf(ledger.id).reversed, ledger];

        final (
          AmountTone tone,
          StatusTone badgeTone,
          String typeLabel,
        ) = switch (tx.type) {
          TransactionType.income => (
            AmountTone.income,
            StatusTone.income,
            'Income',
          ),
          TransactionType.expense => (
            AmountTone.expense,
            StatusTone.expense,
            'Expense',
          ),
          TransactionType.transfer => (
            AmountTone.transfer,
            StatusTone.neutral,
            'Transfer',
          ),
          TransactionType.adjustment => (
            tx.amountMinor >= 0 ? AmountTone.income : AmountTone.expense,
            StatusTone.warning,
            'Adjustment',
          ),
        };

        return Scaffold(
          appBar: AppBar(
            title: const Text('Transaction Details'),
            actions: [
              IconButton(
                tooltip: 'Duplicate Transaction',
                onPressed: () async {
                  final created = await TransactionEditSheet.show(
                    context,
                    initialTransaction: tx,
                    isDuplicate: true,
                  );
                  if (created != null && context.mounted) {
                    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                      const SnackBar(content: Text('Transaction duplicated')),
                    );
                  }
                },
                icon: const Icon(Icons.copy_rounded),
              ),
              IconButton(
                tooltip: 'Edit Transaction',
                onPressed: () =>
                    TransactionEditSheet.show(context, initialTransaction: tx),
                icon: const Icon(Icons.edit_outlined),
              ),
              IconButton(
                tooltip: 'Delete Transaction',
                onPressed: () => _deleteWithUndo(context, ref, tx),
                icon: const Icon(Icons.delete_outline_rounded),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              FinancialSummaryCard(
                title: typeLabel,
                minorUnits: tx.amountMinor,
                currencyCode: tx.currencyCode,
                tone: tone,
                trailing: AppStatusBadge(label: typeLabel, tone: badgeTone),
                subtitle: DateFormat.yMMMEd().format(
                  tx.transactionDate.toLocal(),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(
                        Icons.account_balance_wallet_outlined,
                      ),
                      title: Text(
                        tx.type == TransactionType.transfer
                            ? 'From Account'
                            : 'Account',
                      ),
                      subtitle: Text(sourceAccount?.name ?? tx.accountId),
                    ),
                    if (destAccount != null) ...[
                      const Divider(),
                      ListTile(
                        leading: const Icon(Icons.swap_horiz_rounded),
                        title: const Text('To Account'),
                        subtitle: Text(destAccount.name),
                      ),
                    ],
                    if (ledgerChain.isNotEmpty) ...[
                      const Divider(),
                      ListTile(
                        leading: const Icon(Icons.account_tree_outlined),
                        title: const Text('Ledger'),
                        subtitle: LedgerBreadcrumbs(chain: ledgerChain),
                      ),
                    ],
                    if (tx.contactId != null) ...[
                      const Divider(),
                      ListTile(
                        leading: const Icon(Icons.person_outline_rounded),
                        title: const Text('Contact'),
                        subtitle: Text(
                          contact != null
                              ? (contact.isArchived
                                    ? '${contact.name} (Archived)'
                                    : contact.name)
                              : 'Unknown or deleted contact',
                        ),
                        trailing: contact != null
                            ? const Icon(Icons.chevron_right_rounded)
                            : null,
                        onTap: contact != null
                            ? () => context.push('/contacts/${contact.id}')
                            : null,
                      ),
                    ],
                    if (tx.note != null) ...[
                      const Divider(),
                      ListTile(
                        leading: const Icon(Icons.notes_rounded),
                        title: const Text('Note'),
                        subtitle: Text(tx.note!),
                      ),
                    ],
                    if (tx.referenceNumber != null) ...[
                      const Divider(),
                      ListTile(
                        leading: const Icon(Icons.tag_rounded),
                        title: const Text('Reference Number'),
                        subtitle: Text(tx.referenceNumber!),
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
