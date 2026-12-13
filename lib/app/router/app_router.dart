import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:my_expense_book/app/state/auth_provider.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/state/first_launch_bootstrapper.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/accounts/presentation/account_detail_screen.dart';
import 'package:my_expense_book/features/accounts/presentation/accounts_screen.dart';
import 'package:my_expense_book/features/activity/presentation/activity_screen.dart';
import 'package:my_expense_book/features/activity/presentation/transaction_detail_screen.dart';
import 'package:my_expense_book/features/backup/presentation/backup_screen.dart';
import 'package:my_expense_book/features/backup/presentation/csv_export_screen.dart';
import 'package:my_expense_book/features/budgets/presentation/budget_detail_screen.dart';
import 'package:my_expense_book/features/budgets/presentation/budget_form_screen.dart';
import 'package:my_expense_book/features/budgets/presentation/budgets_screen.dart';
import 'package:my_expense_book/features/contacts/presentation/contact_detail_screen.dart';
import 'package:my_expense_book/features/contacts/presentation/contacts_screen.dart';
import 'package:my_expense_book/features/home/presentation/home_screen.dart';
import 'package:my_expense_book/features/home/presentation/splash_screen.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_detail_screen.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_form_screen.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledgers_screen.dart';
import 'package:my_expense_book/features/quick_add/presentation/quick_entry_sheet.dart';
import 'package:my_expense_book/features/quick_add/presentation/transfer_screen.dart';
import 'package:my_expense_book/features/recurring/presentation/recurring_form_screen.dart';
import 'package:my_expense_book/features/recurring/presentation/recurring_screen.dart';
import 'package:my_expense_book/features/reports/presentation/report_detail_screen.dart';
import 'package:my_expense_book/features/reports/presentation/reports_screen.dart';
import 'package:my_expense_book/features/search/presentation/global_search_screen.dart';
import 'package:my_expense_book/features/settings/presentation/cloud_sync_screen.dart';
import 'package:my_expense_book/features/settings/presentation/settings_screen.dart';

class _RouterRefreshNotifier extends ChangeNotifier {
  _RouterRefreshNotifier(Ref ref) {
    ref.listen<AsyncValue<FinanceState>>(
      financeStateProvider,
      (_, _) => notifyListeners(),
    );
  }
}

/// Provides the application's [GoRouter] instance.
final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final financeAsync = ref.read(financeStateProvider);
      final location = state.matchedLocation;

      if (financeAsync.isLoading || financeAsync.hasError) {
        return location == '/splash' ? null : '/splash';
      }

      final financeState = financeAsync.asData?.value;
      if (financeState == null) return null;

      final isFirstLaunch = financeState.books.isEmpty;
      final authSnapshot = ref.read(authStateProvider).asData?.value;

      if (isFirstLaunch) {
        final currency = authSnapshot?.profile?.primaryCurrency ?? 'INR';
        Future.microtask(
          () => ref
              .read(firstLaunchBootstrapperProvider)
              .ensureInitialized(currencyCode: currency),
        );
        return location == '/splash' ? null : '/splash';
      }

      if (location == '/splash' || location == '/setup') {
        return '/home';
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/cloud-sync',
        builder: (context, state) => const CloudSyncScreen(),
      ),
      GoRoute(
        path: '/accounts',
        builder: (context, state) => const AccountsScreen(),
      ),
      GoRoute(
        path: '/accounts/:id',
        builder: (context, state) =>
            AccountDetailScreen(accountId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/ledgers/new',
        builder: (context, state) {
          final typeParam = state.uri.queryParameters['type'];
          final type = LedgerType.values.firstWhere(
            (t) => t.name == typeParam,
            orElse: () => LedgerType.expense,
          );
          return LedgerFormScreen(initialType: type);
        },
      ),
      GoRoute(
        path: '/ledgers/new-sub/:parentId',
        builder: (context, state) =>
            LedgerFormScreen(initialParentId: state.pathParameters['parentId']),
      ),
      GoRoute(
        path: '/ledgers/edit/:id',
        builder: (context, state) =>
            LedgerFormScreen(ledgerId: state.pathParameters['id']),
      ),
      GoRoute(
        path: '/ledgers/:id',
        builder: (context, state) =>
            LedgerDetailScreen(ledgerId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/activity/:id',
        builder: (context, state) =>
            TransactionDetailScreen(transactionId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/transfer',
        builder: (context, state) => const TransferScreen(),
      ),
      GoRoute(
        path: '/quick-add',
        pageBuilder: (context, state) {
          final typeParam = state.uri.queryParameters['type']?.toLowerCase();
          final initialType = typeParam == 'income'
              ? TransactionType.income
              : TransactionType.expense;
          final ledgerId = state.uri.queryParameters['ledgerId'];
          return CustomTransitionPage<void>(
            key: state.pageKey,
            fullscreenDialog: true,
            transitionDuration: const Duration(milliseconds: 300),
            reverseTransitionDuration: const Duration(milliseconds: 260),
            child: Scaffold(
              body: SafeArea(
                child: QuickEntrySheet(
                  initialType: initialType,
                  initialLedgerId: ledgerId,
                ),
              ),
            ),
            transitionsBuilder: (_, animation, _, child) {
              final slide =
                  Tween<Offset>(
                    begin: const Offset(0, 1),
                    end: Offset.zero,
                  ).animate(
                    CurvedAnimation(
                      parent: animation,
                      curve: Curves.easeOutCubic,
                      reverseCurve: Curves.easeInCubic,
                    ),
                  );
              return SlideTransition(position: slide, child: child);
            },
          );
        },
      ),
      GoRoute(
        path: '/budgets',
        builder: (context, state) => const BudgetsScreen(),
      ),
      GoRoute(
        path: '/budgets/new',
        builder: (context, state) => BudgetFormScreen(
          initialLedgerId: state.uri.queryParameters['ledgerId'],
        ),
      ),
      GoRoute(
        path: '/budgets/edit/:id',
        builder: (context, state) =>
            BudgetFormScreen(budgetId: state.pathParameters['id']),
      ),
      GoRoute(
        path: '/budgets/:id',
        builder: (context, state) =>
            BudgetDetailScreen(budgetId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/contacts',
        builder: (context, state) => const ContactsScreen(),
      ),
      GoRoute(
        path: '/contacts/:id',
        builder: (context, state) =>
            ContactDetailScreen(contactId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/recurring',
        builder: (context, state) => const RecurringScreen(),
      ),
      GoRoute(
        path: '/recurring/new',
        builder: (context, state) => const RecurringFormScreen(),
      ),
      GoRoute(
        path: '/recurring/edit/:id',
        builder: (context, state) =>
            RecurringFormScreen(ruleId: state.pathParameters['id']),
      ),
      GoRoute(
        path: '/search',
        builder: (context, state) => const GlobalSearchScreen(),
      ),
      GoRoute(
        path: '/reports/:slug',
        builder: (context, state) =>
            ReportDetailScreen(reportSlug: state.pathParameters['slug']!),
      ),
      GoRoute(
        path: '/backup',
        builder: (context, state) => const BackupScreen(),
      ),
      GoRoute(
        path: '/export-csv',
        builder: (context, state) => const CsvExportScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShellScaffold(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/activity',
                builder: (context, state) => const ActivityScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/ledgers',
                builder: (context, state) => const LedgersScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/reports',
                builder: (context, state) => const ReportsScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});

/// Persistent 5-destination bottom navigation shell preserving tab state.
///
/// Tapping `Add` opens [QuickEntrySheet] modally without replacing the current
/// navigation stack.
class AppShellScaffold extends StatelessWidget {
  const AppShellScaffold({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  int _branchToNavIndex(int branchIndex) {
    return switch (branchIndex) {
      0 => 0, // Home
      1 => 1, // Activity
      2 => 3, // Ledgers (skips Add at 2)
      3 => 4, // Reports
      _ => 0,
    };
  }

  void _onDestinationSelected(BuildContext context, int navIndex) {
    if (navIndex == 2) {
      QuickEntrySheet.show(context);
      return;
    }

    final branchIndex = switch (navIndex) {
      0 => 0,
      1 => 1,
      3 => 2,
      4 => 3,
      _ => 0,
    };

    navigationShell.goBranch(
      branchIndex,
      initialLocation: branchIndex == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final selectedNavIndex = _branchToNavIndex(navigationShell.currentIndex);

    return BackButtonListener(
      onBackButtonPressed: () async {
        if (navigationShell.currentIndex != 0) {
          navigationShell.goBranch(0);
          return true;
        }
        return false;
      },
      child: PopScope(
        canPop: navigationShell.currentIndex == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && navigationShell.currentIndex != 0) {
            navigationShell.goBranch(0);
          }
        },
        child: Scaffold(
          body: navigationShell,
          bottomNavigationBar: NavigationBar(
            height: 74,
            selectedIndex: selectedNavIndex,
            onDestinationSelected: (index) =>
                _onDestinationSelected(context, index),
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded),
                label: 'Home',
              ),
              const NavigationDestination(
                icon: Icon(Icons.receipt_long_outlined),
                selectedIcon: Icon(Icons.receipt_long_rounded),
                label: 'Activity',
              ),
              NavigationDestination(
                icon: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Theme.of(context).colorScheme.primary,
                        Theme.of(context).colorScheme.tertiary,
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Theme.of(
                          context,
                        ).colorScheme.primary.withValues(alpha: 0.4),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.add_rounded,
                    size: 28,
                    color: Theme.of(context).colorScheme.onPrimary,
                  ),
                ),
                selectedIcon: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  child: Icon(
                    Icons.add_rounded,
                    size: 28,
                    color: Theme.of(context).colorScheme.onPrimary,
                  ),
                ),
                label: 'Add',
              ),
              const NavigationDestination(
                icon: Icon(Icons.account_tree_outlined),
                selectedIcon: Icon(Icons.account_tree_rounded),
                label: 'Ledgers',
              ),
              const NavigationDestination(
                icon: Icon(Icons.bar_chart_outlined),
                selectedIcon: Icon(Icons.bar_chart_rounded),
                label: 'Reports',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
