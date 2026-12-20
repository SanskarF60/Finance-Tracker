import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:my_expense_book/app/router/app_router.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_theme.dart';
import 'package:my_expense_book/app/theme/theme_provider.dart';
import 'package:my_expense_book/features/security/presentation/app_lock_gate.dart';

/// Root widget for My Expense Book.
class MyExpenseBookApp extends ConsumerStatefulWidget {
  const MyExpenseBookApp({super.key});

  @override
  ConsumerState<MyExpenseBookApp> createState() => _MyExpenseBookAppState();
}

class _MyExpenseBookAppState extends ConsumerState<MyExpenseBookApp>
    with WidgetsBindingObserver {
  StreamSubscription<String>? _notificationTapSub;
  StreamSubscription<String>? _deepLinkSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _notificationTapSub = ref
        .read(localNotificationServiceProvider)
        .tapRoutes
        .listen((route) {
          if (!mounted || route.isEmpty) return;
          ref.read(appRouterProvider).go(route);
        });
    _deepLinkSub = ref
        .read(iosQuickAccessServiceProvider)
        .deepLinkRoutes
        .listen((route) {
          if (!mounted || route.isEmpty) return;
          ref.read(appRouterProvider).go(route);
        });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await ref
          .read(financeStateProvider.notifier)
          .syncIosQuickAccessOperations();
      final initialRoute = await ref
          .read(iosQuickAccessServiceProvider)
          .consumeInitialDeepLinkRoute();
      if (mounted && initialRoute != null && initialRoute.isNotEmpty) {
        ref.read(appRouterProvider).go(initialRoute);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(financeStateProvider.notifier).syncIosQuickAccessOperations();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _notificationTapSub?.cancel();
    _deepLinkSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final router = ref.watch(appRouterProvider);

    return MaterialApp.router(
      title: 'My Expen\$e Book',
      debugShowCheckedModeBanner: false,
      themeMode: themeMode,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      routerConfig: router,
      builder: (context, child) =>
          AppLockGate(child: child ?? const SizedBox.shrink()),
    );
  }
}
