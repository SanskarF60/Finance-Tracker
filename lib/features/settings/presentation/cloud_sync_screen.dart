import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:my_expense_book/app/state/auth_provider.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';

/// Dedicated screen to manage all cloud backup & sync operations for the
/// signed-in account.
class CloudSyncScreen extends ConsumerStatefulWidget {
  const CloudSyncScreen({super.key});

  @override
  ConsumerState<CloudSyncScreen> createState() => _CloudSyncScreenState();
}

class _CloudSyncScreenState extends ConsumerState<CloudSyncScreen> {
  bool _isBusy = false;

  Future<String?> _ensureCloudToken() async {
    final security = ref.read(securityServiceProvider);
    final existing = await security.getAuthToken();
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }

    if (!mounted) return null;
    final profile = ref.read(authStateProvider).asData?.value.profile;
    final passwordController = TextEditingController();
    String? errorText;
    bool isDialogBusy = false;

    final token = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Connect Account to Cloud'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                profile != null
                    ? 'Enter your password for ${profile.email} to sync with MongoDB.'
                    : 'Enter your account password to connect to MongoDB.',
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: passwordController,
                obscureText: true,
                enabled: !isDialogBusy,
                decoration: InputDecoration(
                  labelText: 'Password',
                  errorText: errorText,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: isDialogBusy
                  ? null
                  : () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: isDialogBusy
                  ? null
                  : () async {
                      setDialogState(() {
                        isDialogBusy = true;
                        errorText = null;
                      });
                      try {
                        final newToken = await security
                            .connectCloudWithPassword(passwordController.text);
                        await ref.read(authStateProvider.notifier).refresh();
                        if (dialogContext.mounted) {
                          Navigator.of(dialogContext).pop(newToken);
                        }
                      } catch (e) {
                        setDialogState(() {
                          isDialogBusy = false;
                          errorText = e.toString();
                        });
                      }
                    },
              child: isDialogBusy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Connect'),
            ),
          ],
        ),
      ),
    );
    passwordController.dispose();
    return token;
  }

  Future<void> _uploadAll(FinanceState? financeState) async {
    if (_isBusy || financeState == null) return;
    final token = await _ensureCloudToken();
    if (token == null || token.isEmpty || !mounted) return;

    setState(() => _isBusy = true);
    try {
      final security = ref.read(securityServiceProvider);
      final payload = <String, dynamic>{
        'exportedAt': DateTime.now().toUtc().toIso8601String(),
        'books': financeState.books.map((e) => e.toJson()).toList(),
        'ledgers': financeState.ledgers.map((e) => e.toJson()).toList(),
        'accounts': financeState.accounts.map((e) => e.toJson()).toList(),
        'transactions': financeState.transactions
            .map((e) => e.toJson())
            .toList(),
        'budgets': financeState.budgets.map((e) => e.toJson()).toList(),
        'contacts': financeState.contacts.map((e) => e.toJson()).toList(),
        'recurringRules': financeState.recurringRules
            .map((e) => e.toJson())
            .toList(),
        'accountingEntries': financeState.accountingEntries
            .map((e) => e.toJson())
            .toList(),
        'settings': financeState.settings.toJson(),
      };
      final summary = <String, dynamic>{
        'booksCount': financeState.books.length,
        'accountsCount': financeState.accounts.length,
        'ledgersCount': financeState.ledgers.length,
        'transactionsCount': financeState.transactions.length,
        'budgetsCount': financeState.budgets.length,
        'contactsCount': financeState.contacts.length,
        'recurringRulesCount': financeState.recurringRules.length,
        'accountingEntriesCount': financeState.accountingEntries.length,
      };

      final result = await ref
          .read(cloudApiServiceProvider)
          .uploadBackup(token: token, payload: payload, summary: summary);
      final syncedAt = result.lastCloudSyncAt ?? DateTime.now().toUtc();
      await security.saveLastCloudSyncAt(syncedAt);
      await ref.read(authStateProvider.notifier).refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Uploaded all data to cloud (${financeState.transactions.length} transactions).',
            ),
          ),
        );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text('Cloud upload failed: $e')));
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _pullFromCloud() async {
    if (_isBusy) return;
    final token = await _ensureCloudToken();
    if (token == null || token.isEmpty || !mounted) return;

    setState(() => _isBusy = true);
    try {
      final security = ref.read(securityServiceProvider);
      final download = await ref
          .read(cloudApiServiceProvider)
          .downloadBackup(token: token);

      if (!mounted) return;
      setState(() => _isBusy = false);
      final summary = download.summary ?? const {};
      final txCount =
          summary['transactionsCount'] ??
          (download.payload['transactions'] as List?)?.length ??
          0;
      final accCount =
          summary['accountsCount'] ??
          (download.payload['accounts'] as List?)?.length ??
          0;
      final syncLabel = download.lastCloudSyncAt != null
          ? DateFormat.yMMMd().add_jm().format(
              download.lastCloudSyncAt!.toLocal(),
            )
          : 'Unknown date';

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Pull Data from Cloud?'),
          content: Text(
            'Cloud backup from $syncLabel\n'
            '• $txCount transactions\n'
            '• $accCount accounts\n\n'
            'This will replace your local data with the cloud snapshot (a local recovery snapshot is created first).',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Pull & Restore'),
            ),
          ],
        ),
      );

      if (confirmed != true || !mounted) return;
      setState(() => _isBusy = true);
      await ref
          .read(financeStateProvider.notifier)
          .restoreFromCloudPayload(download.payload);
      if (download.lastCloudSyncAt != null) {
        await security.saveLastCloudSyncAt(download.lastCloudSyncAt!);
        await ref.read(authStateProvider.notifier).refresh();
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Pulled and restored $txCount transactions from cloud.',
            ),
          ),
        );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text('Cloud pull failed: $e')));
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final authProfile = ref.watch(authStateProvider).asData?.value.profile;
    final financeState = ref.watch(financeStateProvider).asData?.value;
    final lastSync = authProfile?.lastCloudSyncAt;

    return Scaffold(
      appBar: AppBar(title: const Text('Cloud Backup & Sync')),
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
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: colorScheme.primaryContainer,
                          borderRadius: AppRadius.mdAll,
                        ),
                        child: Icon(
                          lastSync != null
                              ? Icons.cloud_done_outlined
                              : Icons.cloud_outlined,
                          color: colorScheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              authProfile?.email ?? 'Cloud Account',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              lastSync != null
                                  ? 'Uploaded up to ${DateFormat.yMMMd().add_jm().format(lastSync.toLocal())}'
                                  : 'Not uploaded to cloud yet',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (financeState != null) ...[
                    const SizedBox(height: AppSpacing.md),
                    const Divider(height: 1),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Local Data Ready to Sync: '
                      '${financeState.transactions.length} transactions, '
                      '${financeState.accounts.length} accounts, '
                      '${financeState.ledgers.length} ledgers',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          AppPrimaryButton(
            label: 'Upload All Data to Cloud',
            icon: Icons.cloud_upload_outlined,
            isLoading: _isBusy,
            onPressed: _isBusy ? null : () => _uploadAll(financeState),
          ),
          const SizedBox(height: AppSpacing.md),
          AppSecondaryButton(
            label: 'Pull Data from Cloud',
            icon: Icons.cloud_download_outlined,
            onPressed: _isBusy ? null : _pullFromCloud,
          ),
        ],
      ),
    );
  }
}
