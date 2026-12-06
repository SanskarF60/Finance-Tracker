import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/utils/money_input_parser.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/domain/entities/account.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/accounts/presentation/account_form_sheet.dart';

/// Displays all asset, liability, and optional archived accounts with derived balances.
class AccountsScreen extends ConsumerStatefulWidget {
  const AccountsScreen({super.key});

  @override
  ConsumerState<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends ConsumerState<AccountsScreen> {
  bool _showArchived = false;

  IconData _iconForType(AccountType type) {
    return switch (type) {
      AccountType.cash => Icons.payments_outlined,
      AccountType.bank => Icons.account_balance_outlined,
      AccountType.wallet => Icons.account_balance_wallet_outlined,
      AccountType.card => Icons.credit_card_outlined,
      AccountType.loan => Icons.request_quote_outlined,
      AccountType.other => Icons.category_outlined,
    };
  }

  @override
  Widget build(BuildContext context) {
    final financeAsync = ref.watch(financeStateProvider);
    final balances = ref.watch(accountBalancesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Accounts'),
        actions: [
          IconButton(
            tooltip: 'Add Account',
            onPressed: () => AccountFormSheet.show(context),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: financeAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => AppErrorState(
          title: 'Could Not Load Accounts',
          message: error.toString(),
          onRetry: () => ref.read(financeStateProvider.notifier).retry(),
        ),
        data: (state) {
          final activeAccounts = state.accounts
              .where((a) => !a.isArchived)
              .toList();
          final archivedAccounts = state.accounts
              .where((a) => a.isArchived)
              .toList();

          if (state.accounts.isEmpty) {
            return AppEmptyState(
              icon: Icons.account_balance_wallet_outlined,
              title: 'No Accounts Yet',
              description:
                  'Add a Cash, Bank, Wallet, or Credit Card account to start tracking balances.',
              actionLabel: 'Add Account',
              onAction: () => AccountFormSheet.show(context),
            );
          }

          final assetAccounts = activeAccounts
              .where((a) => a.type.isAsset)
              .toList();
          final liabilityAccounts = activeAccounts
              .where((a) => a.type.isLiability)
              .toList();

          var assetsTotal = 0;
          for (final a in assetAccounts) {
            assetsTotal += balances[a.id] ?? a.openingBalanceMinor;
          }

          var liabilitiesTotal = 0;
          for (final a in liabilityAccounts) {
            liabilitiesTotal += balances[a.id] ?? a.openingBalanceMinor;
          }

          final currencyCode =
              state.activeBook?.currencyCode ??
              state.settings.defaultCurrencyCode;

          return ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              Row(
                children: [
                  Expanded(
                    child: FinancialSummaryCard(
                      title: 'Assets',
                      minorUnits: assetsTotal,
                      currencyCode: currencyCode,
                      tone: AmountTone.income,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: FinancialSummaryCard(
                      title: 'Liabilities',
                      minorUnits: liabilitiesTotal,
                      currencyCode: currencyCode,
                      tone: liabilitiesTotal < 0
                          ? AmountTone.expense
                          : AmountTone.neutral,
                    ),
                  ),
                ],
              ),
              if (assetAccounts.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xl),
                Text(
                  'Asset Accounts',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.sm),
                _AccountGroupCard(
                  accounts: assetAccounts,
                  balances: balances,
                  iconForType: _iconForType,
                  onTapAccount: (a) => context.push('/accounts/${a.id}'),
                ),
              ],
              if (liabilityAccounts.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xl),
                Text(
                  'Liability Accounts',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.sm),
                _AccountGroupCard(
                  accounts: liabilityAccounts,
                  balances: balances,
                  iconForType: _iconForType,
                  onTapAccount: (a) => context.push('/accounts/${a.id}'),
                ),
              ],
              if (archivedAccounts.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xl),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Show Archived (${archivedAccounts.length})'),
                  value: _showArchived,
                  onChanged: (val) => setState(() => _showArchived = val),
                ),
                if (_showArchived) ...[
                  const SizedBox(height: AppSpacing.sm),
                  _AccountGroupCard(
                    accounts: archivedAccounts,
                    balances: balances,
                    iconForType: _iconForType,
                    onTapAccount: (a) => context.push('/accounts/${a.id}'),
                  ),
                ],
              ],
            ],
          );
        },
      ),
    );
  }
}

class _AccountGroupCard extends StatelessWidget {
  const _AccountGroupCard({
    required this.accounts,
    required this.balances,
    required this.iconForType,
    required this.onTapAccount,
  });

  final List<Account> accounts;
  final Map<String, int> balances;
  final IconData Function(AccountType) iconForType;
  final ValueChanged<Account> onTapAccount;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < accounts.length; i++) ...[
            if (i > 0) const Divider(),
            _AccountRow(
              account: accounts[i],
              balanceMinor:
                  balances[accounts[i].id] ?? accounts[i].openingBalanceMinor,
              icon: iconForType(accounts[i].type),
              onTap: () => onTapAccount(accounts[i]),
            ),
          ],
        ],
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({
    required this.account,
    required this.balanceMinor,
    required this.icon,
    required this.onTap,
  });

  final Account account;
  final int balanceMinor;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tone = balanceMinor < 0 ? AmountTone.expense : AmountTone.neutral;

    return ListTile(
      leading: Icon(icon),
      title: Text(account.name),
      subtitle: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(account.type.displayLabel),
          if (account.isArchived) ...[
            const SizedBox(width: AppSpacing.xs),
            const AppStatusBadge(label: 'Archived', tone: StatusTone.neutral),
          ],
        ],
      ),
      trailing: AmountDisplay(
        minorUnits: balanceMinor,
        currencyCode: account.currencyCode,
        tone: tone,
      ),
      onTap: onTap,
    );
  }
}
