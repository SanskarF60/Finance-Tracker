import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:uuid/uuid.dart';

/// Pure domain calculator for recurring transaction schedules, month-end/leap-year
/// clamping, timezone-safe calendar dates, and idempotent occurrence IDs.
class RecurringCalculator {
  const RecurringCalculator._();

  static const _uuid = Uuid();

  /// Normalizes any [DateTime] to a UTC midnight calendar date `(y, m, d)` so
  /// timezone or DST transitions never shift a recurring due date by a day.
  static DateTime normalizeCalendarDate(DateTime date) {
    return DateTime.utc(date.year, date.month, date.day);
  }

  /// Returns the number of days in [month] of [year] (handles leap years).
  static int daysInMonth(int year, int month) {
    return DateTime.utc(year, month + 1, 0).day;
  }

  /// Advances [current] by [interval] steps of [frequency], preserving
  /// [anchorDay] (from `rule.startDate.day`) clamped to the target month's length.
  static DateTime addInterval(
    DateTime current,
    RecurringFrequency frequency,
    int interval, {
    required int anchorDay,
  }) {
    final base = normalizeCalendarDate(current);
    switch (frequency) {
      case RecurringFrequency.daily:
        return DateTime.utc(base.year, base.month, base.day + interval);
      case RecurringFrequency.weekly:
        return DateTime.utc(base.year, base.month, base.day + (7 * interval));
      case RecurringFrequency.monthly:
        final totalMonths = (base.year * 12 + (base.month - 1)) + interval;
        final targetYear = totalMonths ~/ 12;
        final targetMonth = (totalMonths % 12) + 1;
        final maxDay = daysInMonth(targetYear, targetMonth);
        final targetDay = anchorDay.clamp(1, maxDay);
        return DateTime.utc(targetYear, targetMonth, targetDay);
      case RecurringFrequency.yearly:
        final targetYear = base.year + interval;
        final maxDay = daysInMonth(targetYear, base.month);
        final targetDay = anchorDay.clamp(1, maxDay);
        return DateTime.utc(targetYear, base.month, targetDay);
    }
  }

  /// Generates a deterministic UUID v5 for a specific `(ruleId, dueDate)` pair
  /// so duplicate recordings of the same occurrence are impossible.
  static String stableOccurrenceId(String ruleId, DateTime dueDate) {
    final d = normalizeCalendarDate(dueDate);
    final ymd =
        '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
    return _uuid.v5(Namespace.url.value, 'recurring:$ruleId:$ymd');
  }

  /// Lists all due (including missed) occurrence calendar dates for [rule]
  /// up to and including [asOf]'s calendar date.
  ///
  /// Returns an empty list if [rule.isActive] is false.
  static List<DateTime> dueOccurrencesAsOf(
    RecurringRule rule, {
    required DateTime asOf,
    int maxOccurrences = 366,
  }) {
    if (!rule.isActive) return const [];

    final cutoff = normalizeCalendarDate(asOf);
    final endCap = rule.endDate != null
        ? normalizeCalendarDate(rule.endDate!)
        : null;
    final effectiveCutoff = (endCap != null && endCap.isBefore(cutoff))
        ? endCap
        : cutoff;

    final results = <DateTime>[];
    var cursor = normalizeCalendarDate(rule.nextRunDate);
    final anchorDay = rule.startDate.day;

    while (!cursor.isAfter(effectiveCutoff) &&
        results.length < maxOccurrences) {
      results.add(cursor);
      cursor = addInterval(
        cursor,
        rule.frequency,
        rule.interval,
        anchorDay: anchorDay,
      );
    }
    return List.unmodifiable(results);
  }

  /// Lists up to [count] upcoming scheduled dates starting from `rule.nextRunDate`.
  static List<DateTime> upcomingOccurrences(
    RecurringRule rule, {
    int count = 5,
  }) {
    if (!rule.isActive || count <= 0) return const [];

    final endCap = rule.endDate != null
        ? normalizeCalendarDate(rule.endDate!)
        : null;
    final results = <DateTime>[];
    var cursor = normalizeCalendarDate(rule.nextRunDate);
    final anchorDay = rule.startDate.day;

    while (results.length < count) {
      if (endCap != null && cursor.isAfter(endCap)) break;
      results.add(cursor);
      cursor = addInterval(
        cursor,
        rule.frequency,
        rule.interval,
        anchorDay: anchorDay,
      );
    }
    return List.unmodifiable(results);
  }

  /// Builds the [Transaction] for [dueDate] using [stableOccurrenceId].
  static Transaction buildTransactionForOccurrence(
    RecurringRule rule,
    DateTime dueDate, {
    DateTime? nowUtc,
  }) {
    final now = (nowUtc ?? DateTime.now()).toUtc();
    final occurrenceDate = normalizeCalendarDate(dueDate);
    final ymd =
        '${occurrenceDate.year.toString().padLeft(4, '0')}'
        '${occurrenceDate.month.toString().padLeft(2, '0')}'
        '${occurrenceDate.day.toString().padLeft(2, '0')}';

    return Transaction(
      id: stableOccurrenceId(rule.id, occurrenceDate),
      type: rule.transactionType,
      amountMinor: rule.amountMinor,
      currencyCode: rule.currencyCode,
      ledgerId: rule.ledgerId,
      accountId: rule.accountId,
      destinationAccountId: rule.destinationAccountId,
      contactId: rule.contactId,
      transactionDate: occurrenceDate,
      note: rule.name,
      referenceNumber: 'REC-$ymd',
      createdAt: now,
      updatedAt: now,
    );
  }

  /// Advances [rule.nextRunDate] past [processedDate], or deactivates the rule
  /// if the next occurrence would exceed [rule.endDate].
  static RecurringRule advanceRuleAfterDate(
    RecurringRule rule,
    DateTime processedDate, {
    DateTime? nowUtc,
  }) {
    final now = (nowUtc ?? DateTime.now()).toUtc();
    final nextDate = addInterval(
      normalizeCalendarDate(processedDate),
      rule.frequency,
      rule.interval,
      anchorDay: rule.startDate.day,
    );
    final endCap = rule.endDate != null
        ? normalizeCalendarDate(rule.endDate!)
        : null;

    if (endCap != null && nextDate.isAfter(endCap)) {
      return rule.copyWith(
        nextRunDate: normalizeCalendarDate(processedDate),
        isActive: false,
        updatedAt: now,
      );
    }

    return rule.copyWith(nextRunDate: nextDate, updatedAt: now);
  }
}
