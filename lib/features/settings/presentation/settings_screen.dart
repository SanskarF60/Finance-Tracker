import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:my_expense_book/app/state/auth_provider.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/app/theme/theme_provider.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/data/local/ios_quick_access_service.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/accounting/presentation/advanced_accounting_sheet.dart';
import 'package:my_expense_book/features/home/presentation/home_dashboard_view_model.dart';

/// Settings screen covering Appearance, Currency & Periods, Default Account,
/// Default Transaction Preferences, Security, Backup & Restore, Export,
/// About & Privacy, and Delete All Data.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _pickCurrency(
    BuildContext context,
    WidgetRef ref,
    FinanceState state,
  ) async {
    final hasRecords =
        state.accounts.isNotEmpty || state.transactions.isNotEmpty;
    if (hasRecords) {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Currency Locked'),
          content: const Text(
            'Currency changes are restricted when financial records exist so '
            'existing monetary amounts are never silently relabeled without an '
            'explicit conversion workflow.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    const currencies = ['INR', 'USD', 'EUR', 'GBP', 'AED', 'SGD', 'JPY'];
    final chosen = await AppBottomSheet.show<String>(
      context,
      title: 'Default Currency',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: currencies
            .map(
              (code) => ListTile(
                title: Text(code),
                trailing: code == state.settings.defaultCurrencyCode
                    ? Icon(
                        Icons.check_rounded,
                        color: Theme.of(context).colorScheme.primary,
                      )
                    : null,
                onTap: () => Navigator.of(context).pop(code),
              ),
            )
            .toList(),
      ),
    );
    if (chosen != null) {
      await ref
          .read(financeStateProvider.notifier)
          .saveSettings(
            state.settings.copyWith(
              defaultCurrencyCode: chosen,
              updatedAt: DateTime.now().toUtc(),
            ),
          );
    }
  }

  Future<void> _pickCycleDay(
    BuildContext context,
    WidgetRef ref,
    AppSettings settings,
  ) async {
    final chosen = await AppBottomSheet.show<int>(
      context,
      title: 'Financial Cycle Start Day',
      child: SizedBox(
        height: 280,
        child: ListView.builder(
          itemCount: 28,
          itemBuilder: (context, index) {
            final day = index + 1;
            return ListTile(
              title: Text('Day $day of month'),
              trailing: day == settings.budgetCycleStartDay
                  ? Icon(
                      Icons.check_rounded,
                      color: Theme.of(context).colorScheme.primary,
                    )
                  : null,
              onTap: () => Navigator.of(context).pop(day),
            );
          },
        ),
      ),
    );
    if (chosen != null) {
      await ref
          .read(financeStateProvider.notifier)
          .saveSettings(
            settings.copyWith(
              budgetCycleStartDay: chosen,
              updatedAt: DateTime.now().toUtc(),
            ),
          );
    }
  }

  Future<void> _pickDefaultAccount(
    BuildContext context,
    WidgetRef ref,
    FinanceState state,
  ) async {
    final activeAccounts = state.accounts.where((a) => !a.isArchived).toList();
    final chosen = await AppBottomSheet.show<String>(
      context,
      title: 'Default Account',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: const Text('None (choose per transaction)'),
            onTap: () => Navigator.of(context).pop(''),
          ),
          ...activeAccounts.map(
            (acc) => ListTile(
              title: Text(acc.name),
              trailing: acc.id == state.settings.defaultAccountId
                  ? Icon(
                      Icons.check_rounded,
                      color: Theme.of(context).colorScheme.primary,
                    )
                  : null,
              onTap: () => Navigator.of(context).pop(acc.id),
            ),
          ),
        ],
      ),
    );
    if (chosen == null) return;
    await ref
        .read(financeStateProvider.notifier)
        .saveSettings(
          chosen.isEmpty
              ? state.settings.copyWith(
                  clearDefaultAccountId: true,
                  updatedAt: DateTime.now().toUtc(),
                )
              : state.settings.copyWith(
                  defaultAccountId: chosen,
                  updatedAt: DateTime.now().toUtc(),
                ),
        );
  }

  Future<void> _toggleAppLock(
    BuildContext context,
    WidgetRef ref,
    AppSettings settings,
    bool enable,
  ) async {
    final security = ref.read(securityServiceProvider);
    if (!enable) {
      await security.clearPin();
      await ref
          .read(financeStateProvider.notifier)
          .saveSettings(
            settings.copyWith(
              appLockEnabled: false,
              biometricLockEnabled: false,
              updatedAt: DateTime.now().toUtc(),
            ),
          );
      return;
    }

    final pinController = TextEditingController();
    String? errorText;
    final savedPin = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Set App Lock PIN'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Your PIN is hashed and stored in platform-backed secure storage, never in JSON files.',
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: pinController,
                obscureText: true,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'PIN (4+ digits)',
                  errorText: errorText,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final val = pinController.text.trim();
                if (val.length < 4) {
                  setDialogState(() => errorText = 'Enter at least 4 digits.');
                  return;
                }
                Navigator.of(dialogContext).pop(val);
              },
              child: const Text('Save PIN'),
            ),
          ],
        ),
      ),
    );
    pinController.dispose();

    if (savedPin == null) return;
    await security.setPin(savedPin);
    await ref
        .read(financeStateProvider.notifier)
        .saveSettings(
          settings.copyWith(
            appLockEnabled: true,
            updatedAt: DateTime.now().toUtc(),
          ),
        );
  }

  Future<void> _pickLockTimeout(
    BuildContext context,
    WidgetRef ref,
    AppSettings settings,
  ) async {
    const options = <(int, String)>[
      (0, 'Immediately'),
      (30, '30 seconds'),
      (60, '1 minute'),
      (300, '5 minutes'),
    ];
    final chosen = await AppBottomSheet.show<int>(
      context,
      title: 'Lock Timeout',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: options
            .map(
              (opt) => ListTile(
                title: Text(opt.$2),
                trailing: opt.$1 == settings.lockTimeoutSeconds
                    ? Icon(
                        Icons.check_rounded,
                        color: Theme.of(context).colorScheme.primary,
                      )
                    : null,
                onTap: () => Navigator.of(context).pop(opt.$1),
              ),
            )
            .toList(),
      ),
    );
    if (chosen != null) {
      await ref
          .read(financeStateProvider.notifier)
          .saveSettings(
            settings.copyWith(
              lockTimeoutSeconds: chosen,
              updatedAt: DateTime.now().toUtc(),
            ),
          );
    }
  }

  Future<void> _confirmDeleteAllData(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final confirmed = await AppConfirmationDialog.show(
      context,
      title: 'Delete All Data?',
      message:
          'This permanently deletes all books, accounts, ledgers, transactions, '
          'budgets, contacts, recurring rules, internal recovery copies, and your App Lock PIN.\n\n'
          'Note: Exported backup or CSV files saved outside app storage cannot be automatically deleted.',
      confirmLabel: 'Delete Everything',
      isDestructive: true,
    );
    if (!confirmed || !context.mounted) return;
    await ref.read(financeStateProvider.notifier).deleteAllData();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('All local app data deleted.')),
    );
  }

  Future<void> _confirmDeleteAccount(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final confirmed = await AppConfirmationDialog.show(
      context,
      title: 'Delete Account?',
      message:
          'This permanently deletes your user account and all local & cloud data '
          '(transactions, categories, budgets, and PIN). This cannot be undone.',
      confirmLabel: 'Delete Account',
      isDestructive: true,
    );
    if (!confirmed || !context.mounted) return;
    try {
      await ref.read(financeStateProvider.notifier).deleteAllData();
      await ref.read(authStateProvider.notifier).deleteAccount();
      if (!context.mounted) return;
      context.go('/auth');
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not delete account: $e')),
      );
    }
  }

  String _timeoutLabel(int seconds) => switch (seconds) {
    0 => 'Immediately',
    30 => '30 seconds',
    60 => '1 minute',
    300 => '5 minutes',
    _ => '$seconds seconds',
  };

  Future<void> _toggleBiometricLock(
    BuildContext context,
    WidgetRef ref,
    AppSettings settings,
    bool enable,
  ) async {
    final security = ref.read(securityServiceProvider);
    if (!enable) {
      final hasPin = await security.hasPin();
      await ref
          .read(financeStateProvider.notifier)
          .saveSettings(
            settings.copyWith(
              biometricLockEnabled: false,
              appLockEnabled: hasPin ? settings.appLockEnabled : false,
              updatedAt: DateTime.now().toUtc(),
            ),
          );
      return;
    }

    final available = await security.isBiometricAvailable();
    if (!available) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Fingerprint or Face Lock is not set up on this device.',
          ),
        ),
      );
      return;
    }

    final verified = await security.authenticateBiometric(
      reason: 'Verify Fingerprint or Face Lock to enable app lock',
    );
    if (!verified) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Biometric verification cancelled or failed.'),
        ),
      );
      return;
    }

    await ref
        .read(financeStateProvider.notifier)
        .saveSettings(
          settings.copyWith(
            appLockEnabled: true,
            biometricLockEnabled: true,
            updatedAt: DateTime.now().toUtc(),
          ),
        );
  }

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Log Out?'),
        content: const Text(
          'Your expense books and transactions stay safely on this device. You can log back in anytime with your email, password, or Fingerprint / Face Lock.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Log Out'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      if (context.mounted) {
        context.go('/home');
      }
      await ref.read(authStateProvider.notifier).logout();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final hideDashboardAmounts = ref.watch(hideAmountsProvider);
    final financeState = ref.watch(financeStateProvider).asData?.value;
    final authProfile = ref.watch(authStateProvider).asData?.value.profile;
    final settings = financeState?.settings;

    final defaultAccountName =
        (financeState != null && settings?.defaultAccountId != null)
        ? financeState.accounts
              .cast<Account?>()
              .firstWhere(
                (a) => a?.id == settings!.defaultAccountId,
                orElse: () => null,
              )
              ?.name
        : null;

    final hasRecords =
        financeState != null &&
        (financeState.accounts.isNotEmpty ||
            financeState.transactions.isNotEmpty);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          if (authProfile != null) ...[
            Text('Account', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.person_outline_rounded),
                    title: Text(authProfile.name),
                    subtitle: Text(authProfile.email),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: Icon(
                      Icons.logout_rounded,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    title: Text(
                      'Log Out',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: const Text(
                      'Session never expires automatically until you log out',
                    ),
                    onTap: () => _confirmLogout(context, ref),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
          ],
          // 1. Appearance
          Text('Appearance', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          AppSegmentedSelector<ThemeMode>(
            options: const [
              AppSegmentOption(value: ThemeMode.system, label: 'System'),
              AppSegmentOption(value: ThemeMode.light, label: 'Light'),
              AppSegmentOption(value: ThemeMode.dark, label: 'Dark'),
            ],
            selected: themeMode,
            onChanged: (mode) async {
              ref.read(themeModeProvider.notifier).setThemeMode(mode);
              if (settings != null) {
                final pref = switch (mode) {
                  ThemeMode.system => AppThemePreference.system,
                  ThemeMode.light => AppThemePreference.light,
                  ThemeMode.dark => AppThemePreference.dark,
                };
                await ref
                    .read(financeStateProvider.notifier)
                    .saveSettings(
                      settings.copyWith(
                        themePreference: pref,
                        updatedAt: DateTime.now().toUtc(),
                      ),
                    );
              }
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          Card(
            margin: EdgeInsets.zero,
            child: SwitchListTile(
              title: const Text('Hide dashboard amounts'),
              subtitle: const Text('Mask monetary figures on the Home screen'),
              value: hideDashboardAmounts,
              onChanged: (_) => ref.read(hideAmountsProvider.notifier).toggle(),
            ),
          ),

          // 2. Currency and financial periods
          const SizedBox(height: AppSpacing.xl),
          Text(
            'Currency & Financial Periods',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.currency_exchange_outlined),
                  title: const Text('Default Currency'),
                  subtitle: Text(
                    hasRecords
                        ? '${settings?.defaultCurrencyCode ?? 'USD'} • Locked while records exist'
                        : (settings?.defaultCurrencyCode ?? 'USD'),
                  ),
                  trailing: Icon(
                    hasRecords
                        ? Icons.lock_outline_rounded
                        : Icons.chevron_right_rounded,
                  ),
                  onTap: financeState == null
                      ? null
                      : () => _pickCurrency(context, ref, financeState),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.calendar_today_outlined),
                  title: const Text('Financial Cycle Start Day'),
                  subtitle: Text(
                    'Day ${settings?.budgetCycleStartDay ?? 1} of each month',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: settings == null
                      ? null
                      : () => _pickCycleDay(context, ref, settings),
                ),
              ],
            ),
          ),

          // 3. Default account
          const SizedBox(height: AppSpacing.xl),
          Text(
            'Default Account',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              leading: const Icon(Icons.account_balance_wallet_outlined),
              title: const Text('Primary Transaction Account'),
              subtitle: Text(defaultAccountName ?? 'None (choose manually)'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: financeState == null
                  ? null
                  : () => _pickDefaultAccount(context, ref, financeState),
            ),
          ),

          // 4. Default transaction preferences & Recurring
          const SizedBox(height: AppSpacing.xl),
          Text(
            'Default Transaction Preferences',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          if (settings != null)
            AppSegmentedSelector<TransactionType>(
              options: const [
                AppSegmentOption(
                  value: TransactionType.expense,
                  label: 'Expense',
                ),
                AppSegmentOption(
                  value: TransactionType.income,
                  label: 'Income',
                ),
              ],
              selected:
                  settings.defaultTransactionType == TransactionType.income
                  ? TransactionType.income
                  : TransactionType.expense,
              onChanged: (next) async {
                await ref
                    .read(financeStateProvider.notifier)
                    .saveSettings(
                      settings.copyWith(
                        defaultTransactionType: next,
                        updatedAt: DateTime.now().toUtc(),
                      ),
                    );
              },
            ),
          const SizedBox(height: AppSpacing.sm),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.event_repeat_rounded),
                  title: const Text('Manage Recurring Rules'),
                  subtitle: Text(
                    financeState == null
                        ? 'Salary, rent, subscriptions, and EMIs'
                        : '${financeState.recurringRules.where((r) => r.isActive).length} active rules',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/recurring'),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Auto-record on app launch'),
                  subtitle: const Text(
                    'Off by default (confirmation-based). Runs only when you open the app; background execution while closed is not guaranteed.',
                  ),
                  value: settings?.autoRecordRecurringOnLaunch ?? false,
                  onChanged: settings == null
                      ? null
                      : (enabled) async {
                          await ref
                              .read(financeStateProvider.notifier)
                              .saveSettings(
                                settings.copyWith(
                                  autoRecordRecurringOnLaunch: enabled,
                                  updatedAt: DateTime.now().toUtc(),
                                ),
                              );
                        },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.people_outline_rounded),
                  title: const Text('Contacts'),
                  subtitle: Text(
                    financeState == null
                        ? 'Manage people, vendors, and customers'
                        : '${financeState.contacts.where((c) => !c.isArchived).length} active contacts',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/contacts'),
                ),
              ],
            ),
          ),

          // 5. Security
          const SizedBox(height: AppSpacing.xl),
          Text('Security', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('App Lock (PIN)'),
                  subtitle: const Text(
                    'Stored in platform-backed secure storage, never in JSON',
                  ),
                  value: settings?.appLockEnabled ?? false,
                  onChanged: settings == null
                      ? null
                      : (val) => _toggleAppLock(context, ref, settings, val),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Fingerprint / Face Lock'),
                  subtitle: const Text(
                    'Use system biometrics to unlock and log in',
                  ),
                  value: settings?.biometricLockEnabled ?? false,
                  onChanged: settings == null
                      ? null
                      : (val) =>
                            _toggleBiometricLock(context, ref, settings, val),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.timer_outlined),
                  title: const Text('Lock Timeout'),
                  subtitle: Text(
                    _timeoutLabel(settings?.lockTimeoutSeconds ?? 0),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  enabled: settings?.appLockEnabled ?? false,
                  onTap: settings == null
                      ? null
                      : () => _pickLockTimeout(context, ref, settings),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Hide amounts in app switcher'),
                  subtitle: const Text(
                    'Covers screen with a privacy shield when backgrounded',
                  ),
                  value: settings?.hideAmountsInAppSwitcher ?? true,
                  onChanged: settings == null
                      ? null
                      : (val) async {
                          await ref
                              .read(financeStateProvider.notifier)
                              .saveSettings(
                                settings.copyWith(
                                  hideAmountsInAppSwitcher: val,
                                  updatedAt: DateTime.now().toUtc(),
                                ),
                              );
                        },
                ),
              ],
            ),
          ),

          // 5b. Notifications (Device-Local Only)
          const SizedBox(height: AppSpacing.xl),
          Text('Notifications', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Daily Expense Reminder'),
                  subtitle: Text(
                    settings == null
                        ? 'Daily reminder to log expenses'
                        : 'Daily at ${settings.dailyReminderHour.toString().padLeft(2, '0')}:${settings.dailyReminderMinute.toString().padLeft(2, '0')}',
                  ),
                  value: settings?.dailyReminderEnabled ?? false,
                  onChanged: settings == null
                      ? null
                      : (val) => _updateNotificationToggle(
                          context,
                          ref,
                          () => ref
                              .read(financeStateProvider.notifier)
                              .setNotificationPreference(
                                dailyReminderEnabled: val,
                              ),
                        ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Upcoming Recurring Reminders'),
                  subtitle: const Text(
                    'Device-local alerts for upcoming recurring payments',
                  ),
                  value: settings?.recurringReminderEnabled ?? false,
                  onChanged: settings == null
                      ? null
                      : (val) => _updateNotificationToggle(
                          context,
                          ref,
                          () => ref
                              .read(financeStateProvider.notifier)
                              .setNotificationPreference(
                                recurringReminderEnabled: val,
                              ),
                        ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Budget Threshold & Exceeded Alerts'),
                  subtitle: const Text(
                    'Alert once when spending reaches 80% or 100% of budget',
                  ),
                  value: settings?.budgetAlertsEnabled ?? false,
                  onChanged: settings == null
                      ? null
                      : (val) => _updateNotificationToggle(
                          context,
                          ref,
                          () => ref
                              .read(financeStateProvider.notifier)
                              .setNotificationPreference(
                                budgetAlertsEnabled: val,
                              ),
                        ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Weekly Backup Reminder'),
                  subtitle: const Text(
                    'Periodic reminder to export a local backup',
                  ),
                  value: settings?.backupReminderEnabled ?? false,
                  onChanged: settings == null
                      ? null
                      : (val) => _updateNotificationToggle(
                          context,
                          ref,
                          () => ref
                              .read(financeStateProvider.notifier)
                              .setNotificationPreference(
                                backupReminderEnabled: val,
                              ),
                        ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Hide Financial Details in Notifications'),
                  subtitle: const Text(
                    'Use generic lock-screen text without amounts or ledger names',
                  ),
                  value: settings?.genericNotificationContent ?? true,
                  onChanged: settings == null
                      ? null
                      : (val) async {
                          await ref
                              .read(financeStateProvider.notifier)
                              .setNotificationPreference(
                                genericNotificationContent: val,
                              );
                        },
                ),
              ],
            ),
          ),

          // 5c. iOS Quick Access & Shortcuts
          const SizedBox(height: AppSpacing.xl),
          Text(
            'Quick Access & Shortcuts',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.bolt_rounded),
                  title: const Text('Open iOS Shortcuts App'),
                  subtitle: const Text(
                    'Set up Add Expense & Add Income Siri or Back Tap shortcuts',
                  ),
                  trailing: const Icon(Icons.open_in_new_rounded),
                  onTap: () async {
                    final ok =
                        await PlatformQuickAccessAdapter.openShortcutsApp();
                    if (!ok && context.mounted) {
                      await _showBackTapInstructions(context);
                    }
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.touch_app_outlined),
                  title: const Text('iPhone Back Tap & Siri Shortcuts'),
                  subtitle: const Text(
                    'Assign Add Expense or Add Income to Back Tap in iOS Settings',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _showBackTapInstructions(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.add_to_home_screen_rounded),
                  title: const Text('Pin "Add Expense" Shortcut (Android)'),
                  subtitle: const Text(
                    'Add a one-tap Add Expense icon to your Home Screen',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () async {
                    final ok =
                        await PlatformQuickAccessAdapter.pinAndroidShortcut(
                          'expense',
                        );
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context)
                      ..clearSnackBars()
                      ..showSnackBar(
                        SnackBar(
                          content: Text(
                            ok
                                ? 'Add Expense shortcut requested.'
                                : 'Pinning shortcuts is supported on Android devices.',
                          ),
                        ),
                      );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.add_to_home_screen_rounded),
                  title: const Text('Pin "Add Income" Shortcut (Android)'),
                  subtitle: const Text(
                    'Add a one-tap Add Income icon to your Home Screen',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () async {
                    final ok =
                        await PlatformQuickAccessAdapter.pinAndroidShortcut(
                          'income',
                        );
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context)
                      ..clearSnackBars()
                      ..showSnackBar(
                        SnackBar(
                          content: Text(
                            ok
                                ? 'Add Income shortcut requested.'
                                : 'Pinning shortcuts is supported on Android devices.',
                          ),
                        ),
                      );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.widgets_outlined),
                  title: const Text('Pin Quick Expense Widget (Android)'),
                  subtitle: const Text(
                    'Place the Quick Expense widget on your Home Screen',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () async {
                    final ok =
                        await PlatformQuickAccessAdapter.pinAndroidWidget();
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context)
                      ..clearSnackBars()
                      ..showSnackBar(
                        SnackBar(
                          content: Text(
                            ok
                                ? 'Quick Expense widget pin requested.'
                                : 'Pinning widgets is supported on Android 8+ devices.',
                          ),
                        ),
                      );
                  },
                ),
              ],
            ),
          ),

          // 6. Backup and restore
          const SizedBox(height: AppSpacing.xl),
          Text(
            'Backup & Restore',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              leading: const Icon(Icons.backup_outlined),
              title: const Text('Backup & Restore'),
              subtitle: const Text(
                'Local backups, recovery snapshots, and encrypted export',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.push('/backup'),
            ),
          ),

          // 7. Export & Accounting
          const SizedBox(height: AppSpacing.xl),
          Text('Export', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.table_view_outlined),
                  title: const Text('Export CSV'),
                  subtitle: const Text(
                    'Transactions, ledgers, budgets, and reports',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/export-csv'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.post_add_rounded),
                  title: const Text('Advanced Accounting Entry'),
                  subtitle: const Text(
                    'Asset purchase, loan, equity, receivable, or payable',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => AdvancedAccountingSheet.show(context),
                ),
              ],
            ),
          ),

          // 8. About and privacy
          const SizedBox(height: AppSpacing.xl),
          Text(
            'About & Privacy',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          const Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: Icon(Icons.privacy_tip_outlined),
              title: Text('My Expen\$e Book v1.0.0'),
              subtitle: Text(
                '100% offline-first local storage. No telemetry, no cloud sync, '
                'and no automatic uploads.',
              ),
            ),
          ),

          // 9. Delete all data
          const SizedBox(height: AppSpacing.xl),
          Text(
            'Danger Zone',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: Theme.of(context).colorScheme.error,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              leading: Icon(
                Icons.delete_forever_outlined,
                color: Theme.of(context).colorScheme.error,
              ),
              title: Text(
                'Delete All Data',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: const Text(
                'Clears all local records, recovery copies, and PIN. '
                'Exported files outside app storage are not affected.',
              ),
              onTap: () => _confirmDeleteAllData(context, ref),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              leading: Icon(
                Icons.person_remove_outlined,
                color: Theme.of(context).colorScheme.error,
              ),
              title: Text(
                'Delete Account',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: const Text(
                'Permanently deletes your user account and all local & cloud data.',
              ),
              onTap: () => _confirmDeleteAccount(context, ref),
            ),
          ),
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }

  Future<void> _showBackTapInstructions(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Assign Add Expense to Back Tap'),
        content: const Text(
          'iOS manages Back Tap in system settings (apps cannot configure it automatically):\n\n'
          '1. Open the iPhone Settings app.\n'
          '2. Go to Accessibility > Touch > Back Tap.\n'
          '3. Choose Double Tap or Triple Tap.\n'
          '4. Scroll down to Shortcuts and select "Add Expense" (or "Add Income").',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  Future<void> _updateNotificationToggle(
    BuildContext context,
    WidgetRef ref,
    Future<bool> Function() updateFn,
  ) async {
    final ok = await updateFn();
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Notification permission was denied. Enable it in device settings to receive reminders.',
          ),
        ),
      );
    }
  }
}
