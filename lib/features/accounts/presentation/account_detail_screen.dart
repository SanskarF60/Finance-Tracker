import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/utils/money_input_parser.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/domain/entities/account.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/domain/value_objects/domain_validation.dart';
import 'package:my_expense_book/features/accounts/presentation/account_form_sheet.dart';

/// Displays account details, derived balance, archive/delete actions, and
/// transaction history for [accountId].
class AccountDetailScreen extends ConsumerWidget {
  const AccountDetailScreen({required this.accountId, super.key});

  final String accountId;

  Future<void> _toggleArchive(
    BuildContext context,
    WidgetRef ref,
    Account account,
  ) async {
    final nextArchived = !account.isArchived;
    final confirmed = await AppConfirmationDialog.show(
      context,
      title: nextArchived ? 'Archive Account?' : 'Unarchive Account?',
      message: nextArchived
          ? 'Archived accounts are hidden from active lists and new entries.'
          : 'This account will appear in active account lists again.',
      confirmLabel: nextArchived ? 'Archive' : 'Unarchive',
    );
    if (!confirmed) return;

    await ref
        .read(financeStateProvider.notifier)
        .saveAccount(account.copyWith(isArchived: nextArchived));
  }

  Future<void> _deleteAccount(
    BuildContext context,
    WidgetRef ref,
    Account account,
    bool hasTransactions,
  ) async {
    if (hasTransactions) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Cannot Delete Account'),
          content: const Text(
            'This account is referenced by existing transactions. Archive it instead to preserve your financial history.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    final confirmed = await AppConfirmationDialog.show(
      context,
      title: 'Delete Account?',
      message: 'Are you sure you want to permanently delete "${account.name}"?',
      confirmLabel: 'Delete',
      isDestructive: true,
    );
    if (!confirmed || !context.mounted) return;

    final router = GoRouter.of(context);
    try {
      await ref.read(financeStateProvider.notifier).deleteAccount(account.id);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (router.canPop()) {
          router.pop();
        }
      });
    } on DomainValidationException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final financeAsync = ref.watch(financeStateProvider);
    final balances = ref.watch(accountBalancesProvider);

    return financeAsync.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (error, _) => Scaffold(
        appBar: AppBar(title: const Text('Account')),
        body: AppErrorState(
          title: 'Error Loading Account',
          message: error.toString(),
          onRetry: () => ref.read(financeStateProvider.notifier).retry(),
        ),
      ),
      data: (state) {
        final account = state.accounts.cast<Account?>().firstWhere(
          (a) => a?.id == accountId,
          orElse: () => null,
        );

        if (account == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Account')),
            body: const AppEmptyState(
              title: 'Account Not Found',
              description: 'This account may have been deleted.',
            ),
          );
        }

        final currentBalance =
            balances[account.id] ?? account.openingBalanceMinor;
        final accountTransactions = state.transactionIndex.byAccount(
          account.id,
        );
        final ledgerMap = {for (final l in state.ledgers) l.id: l};

        return Scaffold(
          appBar: AppBar(
            title: Text(account.name),
            actions: [
              IconButton(
                tooltip: 'Edit Account',
                onPressed: () =>
                    AccountFormSheet.show(context, initialAccount: account),
                icon: const Icon(Icons.edit_outlined),
              ),
              IconButton(
                tooltip: account.isArchived
                    ? 'Unarchive Account'
                    : 'Archive Account',
                onPressed: () => _toggleArchive(context, ref, account),
                icon: Icon(
                  account.isArchived
                      ? Icons.unarchive_outlined
                      : Icons.archive_outlined,
                ),
              ),
              IconButton(
                tooltip: 'Delete Account',
                onPressed: () => _deleteAccount(
                  context,
                  ref,
                  account,
                  accountTransactions.isNotEmpty,
                ),
                icon: const Icon(Icons.delete_outline_rounded),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              FinancialSummaryCard(
                title: 'Current Balance',
                minorUnits: currentBalance,
                currencyCode: account.currencyCode,
                tone: currentBalance < 0
                    ? AmountTone.expense
                    : AmountTone.neutral,
                trailing: AppStatusBadge(
                  label: account.type.isLiability ? 'Liability' : 'Asset',
                  tone: account.type.isLiability
                      ? StatusTone.warning
                      : StatusTone.primary,
                ),
                subtitle:
                    '${account.type.displayLabel} • '
                    'Opening balance: ${MoneyInputParser.formatEditable(account.openingBalanceMinor)} '
                    'on ${DateFormat.yMMMd().format(account.openingDate.toLocal())}',
              ),
              if (account.isArchived) ...[
                const SizedBox(height: AppSpacing.md),
                const AppStatusBadge(
                  label: 'Archived Account',
                  tone: StatusTone.neutral,
                  icon: Icons.archive_outlined,
                ),
              ],
              const SizedBox(height: AppSpacing.xl),
              Text(
                'Transaction History',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.sm),
              if (accountTransactions.isEmpty)
                const Card(
                  child: AppEmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: 'No Transactions Yet',
                    description:
                        'Transactions recorded for this account will appear here.',
                  ),
                )
              else
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (var i = 0; i < accountTransactions.length; i++) ...[
                        if (i > 0) const Divider(),
                        Builder(
                          builder: (context) {
                            final tx = accountTransactions[i];
                            final ledger = tx.ledgerId != null
                                ? ledgerMap[tx.ledgerId!]
                                : null;
                            final kind = switch (tx.type) {
                              TransactionType.income => TransactionKind.income,
                              TransactionType.expense =>
                                TransactionKind.expense,
                              TransactionType.transfer =>
                                TransactionKind.transfer,
                              TransactionType.adjustment =>
                                tx.amountMinor >= 0
                                    ? TransactionKind.income
                                    : TransactionKind.expense,
                            };

                            return TransactionListTile(
                              title:
                                  tx.note ??
                                  ledger?.name ??
                                  (tx.type == TransactionType.transfer
                                      ? 'Transfer'
                                      : 'Adjustment'),
                              subtitle: DateFormat.yMMMd().format(
                                tx.transactionDate.toLocal(),
                              ),
                              minorUnits: tx.amountMinor,
                              currencyCode: tx.currencyCode,
                              kind: kind,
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
