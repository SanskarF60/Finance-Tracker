import 'dart:async';

import 'package:flutter/services.dart';

import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/services/budget_calculator.dart';
import 'package:my_expense_book/domain/services/ledger_tree_index.dart';
import 'package:my_expense_book/domain/services/recurring_calculator.dart';

class LocalNotificationMessage {
  const LocalNotificationMessage({
    required this.id,
    required this.title,
    required this.body,
    required this.routePayload,
    this.scheduledLocalTime,
    this.repeatDaily = false,
    this.repeatWeekly = false,
    this.timeZoneOffsetMinutes,
  });

  final int id;
  final String title;
  final String body;
  final String routePayload;
  final DateTime? scheduledLocalTime;
  final bool repeatDaily;
  final bool repeatWeekly;
  final int? timeZoneOffsetMinutes;
}

/// Platform adapter for device-local notifications (no remote push).
abstract interface class LocalNotificationAdapter {
  Future<bool> requestPermission();
  Future<void> show(LocalNotificationMessage message);
  Future<void> schedule(LocalNotificationMessage message);
  Future<void> cancel(int id);
  Future<void> cancelAll();
}

class PlatformLocalNotificationAdapter implements LocalNotificationAdapter {
  const PlatformLocalNotificationAdapter();

  static const _channel = MethodChannel('my_expense_book/local_notifications');

  @override
  Future<bool> requestPermission() async {
    try {
      final granted = await _channel.invokeMethod<bool>('requestPermission');
      return granted ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> show(LocalNotificationMessage message) async {
    try {
      await _channel.invokeMethod<void>('show', {
        'id': message.id,
        'title': message.title,
        'body': message.body,
        'routePayload': message.routePayload,
      });
    } on MissingPluginException {
      // No native handler attached on headless/desktop test runners.
    } on PlatformException {
      // Ignore platform scheduling errors gracefully.
    }
  }

  @override
  Future<void> schedule(LocalNotificationMessage message) async {
    try {
      await _channel.invokeMethod<void>('schedule', {
        'id': message.id,
        'title': message.title,
        'body': message.body,
        'routePayload': message.routePayload,
        'scheduledEpochMs': message.scheduledLocalTime?.millisecondsSinceEpoch,
        'repeatDaily': message.repeatDaily,
        'repeatWeekly': message.repeatWeekly,
        'timeZoneOffsetMinutes': message.timeZoneOffsetMinutes,
      });
    } on MissingPluginException {
      // No native handler attached on headless/desktop test runners.
    } on PlatformException {
      // Ignore platform scheduling limits gracefully.
    }
  }

  @override
  Future<void> cancel(int id) async {
    try {
      await _channel.invokeMethod<void>('cancel', {'id': id});
    } on MissingPluginException {
      // No-op
    }
  }

  @override
  Future<void> cancelAll() async {
    try {
      await _channel.invokeMethod<void>('cancelAll');
    } on MissingPluginException {
      // No-op
    }
  }
}

/// Manages device-local reminders, budget threshold alerts, duplicate
/// prevention, privacy-preserving generic content, and tap navigation.
class LocalNotificationService {
  LocalNotificationService({
    LocalNotificationAdapter adapter = const PlatformLocalNotificationAdapter(),
  }) : _adapter = adapter {
    if (_adapter is PlatformLocalNotificationAdapter) {
      PlatformLocalNotificationAdapter._channel.setMethodCallHandler((
        call,
      ) async {
        if (call.method == 'onNotificationTap') {
          final route = call.arguments as String?;
          if (route != null && route.isNotEmpty) {
            handleNotificationTap(route);
          }
        }
      });
    }
  }

  final LocalNotificationAdapter _adapter;
  final _tapController = StreamController<String>.broadcast();

  static const int dailyReminderId = 1001;
  static const int backupReminderId = 2001;
  static const int recurringIdBase = 3000;

  /// Respects OS pending notification limits (e.g. iOS 64-notification cap).
  static const int maxScheduledRecurring = 32;

  Stream<String> get tapRoutes => _tapController.stream;

  void handleNotificationTap(String routePayload) {
    if (routePayload.isNotEmpty) {
      _tapController.add(routePayload);
    }
  }

  Future<bool> requestPermission() => _adapter.requestPermission();

  /// Syncs scheduled reminders (daily, recurring, backup) with [settings],
  /// cancelling disabled schedules and honoring local timezone offsets.
  Future<void> syncSchedules({
    required AppSettings settings,
    required List<RecurringRule> recurringRules,
    DateTime? nowLocal,
  }) async {
    final now = (nowLocal ?? DateTime.now()).toLocal();
    final tzOffset = now.timeZoneOffset.inMinutes;

    if (settings.dailyReminderEnabled) {
      var scheduled = DateTime(
        now.year,
        now.month,
        now.day,
        settings.dailyReminderHour,
        settings.dailyReminderMinute,
      );
      if (!scheduled.isAfter(now)) {
        scheduled = scheduled.add(const Duration(days: 1));
      }
      await _adapter.schedule(
        LocalNotificationMessage(
          id: dailyReminderId,
          title: 'Daily Check-In',
          body: 'Take a moment to record today\'s expenses.',
          routePayload: '/home',
          scheduledLocalTime: scheduled,
          repeatDaily: true,
          timeZoneOffsetMinutes: tzOffset,
        ),
      );
    } else {
      await _adapter.cancel(dailyReminderId);
    }

    if (settings.backupReminderEnabled) {
      final scheduled = DateTime(now.year, now.month, now.day + 7, 10, 0);
      await _adapter.schedule(
        LocalNotificationMessage(
          id: backupReminderId,
          title: 'Backup Reminder',
          body: 'Consider creating a local backup of your financial data.',
          routePayload: '/backup',
          scheduledLocalTime: scheduled,
          repeatWeekly: true,
          timeZoneOffsetMinutes: tzOffset,
        ),
      );
    } else {
      await _adapter.cancel(backupReminderId);
    }

    // Cancel existing recurring slots before rescheduling up to maxScheduledRecurring
    for (var i = 0; i < maxScheduledRecurring; i++) {
      await _adapter.cancel(recurringIdBase + i);
    }

    if (settings.recurringReminderEnabled) {
      final upcoming = <(RecurringRule, DateTime)>[];
      for (final rule in recurringRules) {
        if (!rule.isActive) continue;
        for (final date in RecurringCalculator.upcomingOccurrences(
          rule,
          count: 2,
        )) {
          final localFire = DateTime(date.year, date.month, date.day, 9, 0);
          if (localFire.isAfter(now)) {
            upcoming.add((rule, localFire));
          }
        }
      }
      upcoming.sort((a, b) => a.$2.compareTo(b.$2));

      final limit = upcoming.length > maxScheduledRecurring
          ? maxScheduledRecurring
          : upcoming.length;
      for (var i = 0; i < limit; i++) {
        final (rule, fireAt) = upcoming[i];
        await _adapter.schedule(
          LocalNotificationMessage(
            id: recurringIdBase + i,
            title: settings.genericNotificationContent
                ? 'Upcoming Payment Reminder'
                : 'Upcoming: ${rule.name}',
            body: settings.genericNotificationContent
                ? 'You have a scheduled payment coming up.'
                : 'Scheduled ${rule.transactionType.name} is due soon.',
            routePayload: '/recurring',
            scheduledLocalTime: fireAt,
            timeZoneOffsetMinutes: tzOffset,
          ),
        );
      }
    }
  }

  /// Evaluates budgets and fires threshold (`>= 80%`) or exceeded (`>= 100%`)
  /// alerts only when newly crossed, returning updated deduplication keys.
  Future<List<String>> evaluateBudgetAlerts({
    required AppSettings settings,
    required List<Budget> budgets,
    required LedgerTreeIndex tree,
    required List<Transaction> transactions,
    DateTime? referenceDate,
  }) async {
    if (!settings.budgetAlertsEnabled) return settings.notifiedAlertKeys;

    final seenKeys = settings.notifiedAlertKeys.toSet();
    final updatedKeys = [...settings.notifiedAlertKeys];
    final refDate = referenceDate ?? DateTime.now().toUtc();

    for (final budget in budgets) {
      final status = BudgetCalculator.evaluate(
        budget: budget,
        tree: tree,
        transactions: transactions,
        referenceDate: refDate,
      );
      if (status.healthState == BudgetHealthState.onTrack) continue;

      final level = status.healthState == BudgetHealthState.overspent
          ? 'overspent'
          : 'warning';
      final periodIso = status.periodRange.startUtc.toIso8601String().substring(
        0,
        10,
      );
      final alertKey = 'budget:${budget.id}:$periodIso:$level';
      if (!seenKeys.add(alertKey)) continue;

      final ledgerName = tree.byId(budget.ledgerId)?.name ?? 'Budget';
      final isExceeded = status.healthState == BudgetHealthState.overspent;
      final generic = settings.genericNotificationContent;

      await _adapter.show(
        LocalNotificationMessage(
          id: alertKey.hashCode & 0x7fffffff,
          title: generic
              ? (isExceeded ? 'Budget Limit Reached' : 'Budget Alert')
              : (isExceeded
                    ? '$ledgerName Budget Exceeded'
                    : '$ledgerName Near Limit'),
          body: generic
              ? (isExceeded
                    ? 'One of your budgets has exceeded its planned limit.'
                    : 'One of your budgets is approaching its limit.')
              : '$ledgerName is at ${status.utilizationPercent}% utilization.',
          routePayload: '/budgets/${budget.id}',
        ),
      );
      updatedKeys.add(alertKey);
    }

    return updatedKeys;
  }

  Future<void> cancelAll() => _adapter.cancelAll();

  void dispose() {
    _tapController.close();
  }
}
