import 'package:my_expense_book/domain/entities/ledger.dart';
import 'package:my_expense_book/domain/entities/transaction.dart';
import 'package:my_expense_book/domain/services/ledger_tree_index.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';

enum ActivityTypeFilter { all, income, expense, transfer }

class ActivityFilterState {
  const ActivityFilterState({
    this.typeFilter = ActivityTypeFilter.all,
    this.startDate,
    this.endDate,
    this.ledgerId,
    this.accountId,
    this.query = '',
  });

  final ActivityTypeFilter typeFilter;
  final DateTime? startDate;
  final DateTime? endDate;
  final String? ledgerId;
  final String? accountId;
  final String query;

  bool get hasActiveFilters =>
      typeFilter != ActivityTypeFilter.all ||
      startDate != null ||
      endDate != null ||
      ledgerId != null ||
      accountId != null ||
      query.trim().isNotEmpty;

  ActivityFilterState copyWith({
    ActivityTypeFilter? typeFilter,
    DateTime? startDate,
    DateTime? endDate,
    bool clearDateRange = false,
    String? ledgerId,
    bool clearLedger = false,
    String? accountId,
    bool clearAccount = false,
    String? query,
  }) {
    return ActivityFilterState(
      typeFilter: typeFilter ?? this.typeFilter,
      startDate: clearDateRange ? null : (startDate ?? this.startDate),
      endDate: clearDateRange ? null : (endDate ?? this.endDate),
      ledgerId: clearLedger ? null : (ledgerId ?? this.ledgerId),
      accountId: clearAccount ? null : (accountId ?? this.accountId),
      query: query ?? this.query,
    );
  }
}

/// Sealed item for lazy date-grouped `ListView.builder` rendering.
sealed class ActivityListItem {
  const ActivityListItem();
}

class ActivityDateHeader extends ActivityListItem {
  const ActivityDateHeader(this.dayUtc);
  final DateTime dayUtc;
}

class ActivityTransactionItem extends ActivityListItem {
  const ActivityTransactionItem(this.transaction);
  final Transaction transaction;
}

abstract final class ActivityFilterViewModel {
  static List<Transaction> filter({
    required List<Transaction> transactionsDesc,
    required LedgerTreeIndex ledgerTree,
    required ActivityFilterState filters,
  }) {
    final normalizedQuery = filters.query.trim().toLowerCase();
    final ledgerSubtree = filters.ledgerId != null
        ? ledgerTree.subtreeIds(filters.ledgerId!)
        : null;

    final startDay = filters.startDate != null
        ? DateTime.utc(
            filters.startDate!.year,
            filters.startDate!.month,
            filters.startDate!.day,
          )
        : null;
    final endDayExclusive = filters.endDate != null
        ? DateTime.utc(
            filters.endDate!.year,
            filters.endDate!.month,
            filters.endDate!.day,
          ).add(const Duration(days: 1))
        : null;

    return transactionsDesc
        .where((tx) {
          switch (filters.typeFilter) {
            case ActivityTypeFilter.all:
              break;
            case ActivityTypeFilter.income:
              if (tx.type != TransactionType.income) return false;
            case ActivityTypeFilter.expense:
              if (tx.type != TransactionType.expense) return false;
            case ActivityTypeFilter.transfer:
              if (tx.type != TransactionType.transfer) return false;
          }

          if (startDay != null && tx.transactionDate.isBefore(startDay)) {
            return false;
          }
          if (endDayExclusive != null &&
              !tx.transactionDate.isBefore(endDayExclusive)) {
            return false;
          }

          if (ledgerSubtree != null) {
            if (tx.ledgerId == null || !ledgerSubtree.contains(tx.ledgerId)) {
              return false;
            }
          }

          if (filters.accountId != null) {
            if (tx.accountId != filters.accountId &&
                tx.destinationAccountId != filters.accountId) {
              return false;
            }
          }

          if (normalizedQuery.isNotEmpty) {
            final noteMatch =
                tx.note?.toLowerCase().contains(normalizedQuery) ?? false;
            final refMatch =
                tx.referenceNumber?.toLowerCase().contains(normalizedQuery) ??
                false;
            final Ledger? ledger = tx.ledgerId != null
                ? ledgerTree.byId(tx.ledgerId!)
                : null;
            final ledgerMatch =
                ledger?.name.toLowerCase().contains(normalizedQuery) ?? false;

            if (!noteMatch && !refMatch && !ledgerMatch) {
              return false;
            }
          }

          return true;
        })
        .toList(growable: false);
  }

  /// Groups pre-sorted (newest-first) [transactions] by calendar day for lazy
  /// `ListView.builder` rendering.
  static List<ActivityListItem> groupByDate(List<Transaction> transactions) {
    final items = <ActivityListItem>[];
    DateTime? currentDay;

    for (final tx in transactions) {
      final local = tx.transactionDate.toLocal();
      final day = DateTime.utc(local.year, local.month, local.day);
      if (currentDay == null || currentDay != day) {
        currentDay = day;
        items.add(ActivityDateHeader(day));
      }
      items.add(ActivityTransactionItem(tx));
    }

    return items;
  }
}
