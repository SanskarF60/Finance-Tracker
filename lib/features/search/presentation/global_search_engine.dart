import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/core/utils/money_input_parser.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/services/ledger_tree_index.dart';
import 'package:my_expense_book/domain/services/transaction_index.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';

enum GlobalSearchSort {
  dateDesc('Date: Newest'),
  dateAsc('Date: Oldest'),
  amountDesc('Amount: High → Low'),
  amountAsc('Amount: Low → High');

  const GlobalSearchSort(this.label);
  final String label;
}

class GlobalSearchFilter {
  const GlobalSearchFilter({
    this.query = '',
    this.startDate,
    this.endDate,
    this.minAmountMinor,
    this.maxAmountMinor,
    this.transactionType,
    this.accountId,
    this.ledgerId,
    this.sort = GlobalSearchSort.dateDesc,
  });

  final String query;
  final DateTime? startDate;
  final DateTime? endDate;
  final int? minAmountMinor;
  final int? maxAmountMinor;
  final TransactionType? transactionType;
  final String? accountId;
  final String? ledgerId;
  final GlobalSearchSort sort;

  bool get hasAnyFilter =>
      startDate != null ||
      endDate != null ||
      minAmountMinor != null ||
      maxAmountMinor != null ||
      transactionType != null ||
      accountId != null ||
      ledgerId != null;

  bool get hasTransactionOnlyFilter =>
      startDate != null ||
      endDate != null ||
      minAmountMinor != null ||
      maxAmountMinor != null ||
      transactionType != null;

  bool get isBlank => query.trim().isEmpty && !hasAnyFilter;

  GlobalSearchFilter copyWith({
    String? query,
    DateTime? startDate,
    bool clearStartDate = false,
    DateTime? endDate,
    bool clearEndDate = false,
    int? minAmountMinor,
    bool clearMinAmount = false,
    int? maxAmountMinor,
    bool clearMaxAmount = false,
    TransactionType? transactionType,
    bool clearTransactionType = false,
    String? accountId,
    bool clearAccountId = false,
    String? ledgerId,
    bool clearLedgerId = false,
    GlobalSearchSort? sort,
  }) {
    return GlobalSearchFilter(
      query: query ?? this.query,
      startDate: clearStartDate ? null : (startDate ?? this.startDate),
      endDate: clearEndDate ? null : (endDate ?? this.endDate),
      minAmountMinor: clearMinAmount
          ? null
          : (minAmountMinor ?? this.minAmountMinor),
      maxAmountMinor: clearMaxAmount
          ? null
          : (maxAmountMinor ?? this.maxAmountMinor),
      transactionType: clearTransactionType
          ? null
          : (transactionType ?? this.transactionType),
      accountId: clearAccountId ? null : (accountId ?? this.accountId),
      ledgerId: clearLedgerId ? null : (ledgerId ?? this.ledgerId),
      sort: sort ?? this.sort,
    );
  }
}

class GlobalSearchResults {
  const GlobalSearchResults({
    required this.transactions,
    required this.ledgers,
    required this.accounts,
    required this.contacts,
    required this.budgets,
  });

  static const empty = GlobalSearchResults(
    transactions: [],
    ledgers: [],
    accounts: [],
    contacts: [],
    budgets: [],
  );

  final List<Transaction> transactions;
  final List<Ledger> ledgers;
  final List<Account> accounts;
  final List<Contact> contacts;
  final List<Budget> budgets;

  bool get isEmpty =>
      transactions.isEmpty &&
      ledgers.isEmpty &&
      accounts.isEmpty &&
      contacts.isEmpty &&
      budgets.isEmpty;

  int get totalCount =>
      transactions.length +
      ledgers.length +
      accounts.length +
      contacts.length +
      budgets.length;
}

/// Pre-indexed local search engine over [FinanceState].
///
/// Builds lookup maps and normalized lowercase strings once per [FinanceState]
/// snapshot so debounced queries and large datasets execute without network I/O
/// or regex compilation.
class GlobalSearchIndex {
  GlobalSearchIndex(this.state)
    : accountMap = {for (final a in state.accounts) a.id: a},
      contactMap = {for (final c in state.contacts) c.id: c},
      ledgerTree = state.ledgerTree,
      txIndex = state.transactionIndex {
    final ledgerPathCache = <String, String>{};
    for (final ledger in state.ledgers) {
      final chain = [...ledgerTree.ancestorsOf(ledger.id).reversed, ledger];
      ledgerPathCache[ledger.id] = chain.map((l) => l.name).join(' > ');
    }
    ledgerPaths = Map.unmodifiable(ledgerPathCache);
  }

  final FinanceState state;
  final Map<String, Account> accountMap;
  final Map<String, Contact> contactMap;
  final LedgerTreeIndex ledgerTree;
  final TransactionIndex txIndex;
  late final Map<String, String> ledgerPaths;

  GlobalSearchResults search(GlobalSearchFilter filter) {
    if (filter.isBlank) return GlobalSearchResults.empty;

    final normalizedQuery = filter.query.trim().toLowerCase();
    final hasQuery = normalizedQuery.isNotEmpty;

    // 1. Transactions (using TransactionIndex for fast pre-narrowing)
    final Iterable<Transaction> txCandidates;
    if (filter.accountId != null) {
      txCandidates = txIndex.byAccount(filter.accountId!);
    } else if (filter.ledgerId != null) {
      txCandidates = txIndex.byLedgerSubtree(filter.ledgerId!, ledgerTree);
    } else if (filter.startDate != null && filter.endDate != null) {
      final startUtc = DateTime.utc(
        filter.startDate!.year,
        filter.startDate!.month,
        filter.startDate!.day,
      );
      final endUtc = DateTime.utc(
        filter.endDate!.year,
        filter.endDate!.month,
        filter.endDate!.day,
        23,
        59,
        59,
        999,
      );
      txCandidates = txIndex.inDateRange(startUtc, endUtc);
    } else {
      txCandidates = txIndex.byDateDesc;
    }

    final startCutoff = filter.startDate != null
        ? DateTime.utc(
            filter.startDate!.year,
            filter.startDate!.month,
            filter.startDate!.day,
          )
        : null;
    final endCutoff = filter.endDate != null
        ? DateTime.utc(
            filter.endDate!.year,
            filter.endDate!.month,
            filter.endDate!.day,
            23,
            59,
            59,
            999,
          )
        : null;
    final ledgerSubtree = filter.ledgerId != null
        ? ledgerTree.subtreeIds(filter.ledgerId!)
        : null;

    final matchedTxs = <Transaction>[];
    for (final tx in txCandidates) {
      if (filter.transactionType != null && tx.type != filter.transactionType) {
        continue;
      }
      if (filter.accountId != null &&
          tx.accountId != filter.accountId &&
          tx.destinationAccountId != filter.accountId) {
        continue;
      }
      if (ledgerSubtree != null &&
          (tx.ledgerId == null || !ledgerSubtree.contains(tx.ledgerId))) {
        continue;
      }
      if (startCutoff != null && tx.transactionDate.isBefore(startCutoff)) {
        continue;
      }
      if (endCutoff != null && tx.transactionDate.isAfter(endCutoff)) {
        continue;
      }
      final absAmount = tx.amountMinor.abs();
      if (filter.minAmountMinor != null && absAmount < filter.minAmountMinor!) {
        continue;
      }
      if (filter.maxAmountMinor != null && absAmount > filter.maxAmountMinor!) {
        continue;
      }
      if (hasQuery && !_matchesTransaction(tx, normalizedQuery)) {
        continue;
      }
      matchedTxs.add(tx);
    }

    _sortTransactions(matchedTxs, filter.sort);

    // Non-transaction categories are omitted when transaction-only filters
    // (date range, amount range, or transaction type) are active.
    if (filter.hasTransactionOnlyFilter) {
      return GlobalSearchResults(
        transactions: List.unmodifiable(matchedTxs),
        ledgers: const [],
        accounts: const [],
        contacts: const [],
        budgets: const [],
      );
    }

    // 2. Ledgers
    final matchedLedgers = <Ledger>[];
    if (filter.accountId == null) {
      for (final ledger in state.ledgers) {
        if (ledgerSubtree != null && !ledgerSubtree.contains(ledger.id)) {
          continue;
        }
        if (hasQuery) {
          final path = ledgerPaths[ledger.id] ?? ledger.name;
          if (!path.toLowerCase().contains(normalizedQuery) &&
              !ledger.type.name.toLowerCase().contains(normalizedQuery)) {
            continue;
          }
        }
        matchedLedgers.add(ledger);
      }
    }

    // 3. Accounts
    final matchedAccounts = <Account>[];
    if (filter.ledgerId == null) {
      for (final account in state.accounts) {
        if (filter.accountId != null && account.id != filter.accountId) {
          continue;
        }
        if (hasQuery) {
          if (!account.name.toLowerCase().contains(normalizedQuery) &&
              !account.type.name.toLowerCase().contains(normalizedQuery)) {
            continue;
          }
        }
        matchedAccounts.add(account);
      }
    }

    // 4. Contacts
    final matchedContacts = <Contact>[];
    if (filter.accountId == null && filter.ledgerId == null) {
      for (final contact in state.contacts) {
        if (hasQuery) {
          final inName = contact.name.toLowerCase().contains(normalizedQuery);
          final inPhone = (contact.phone ?? '').toLowerCase().contains(
            normalizedQuery,
          );
          final inEmail = (contact.email ?? '').toLowerCase().contains(
            normalizedQuery,
          );
          final inNotes = (contact.notes ?? '').toLowerCase().contains(
            normalizedQuery,
          );
          final inType = contact.type.name.toLowerCase().contains(
            normalizedQuery,
          );
          if (!inName && !inPhone && !inEmail && !inNotes && !inType) {
            continue;
          }
        }
        matchedContacts.add(contact);
      }
    }

    // 5. Budgets
    final matchedBudgets = <Budget>[];
    if (filter.accountId == null) {
      for (final budget in state.budgets) {
        if (ledgerSubtree != null && !ledgerSubtree.contains(budget.ledgerId)) {
          continue;
        }
        if (hasQuery) {
          final ledgerName = ledgerPaths[budget.ledgerId] ?? '';
          final period = budget.periodType.name;
          final amountStr = MoneyInputParser.formatEditable(budget.amountMinor);
          if (!ledgerName.toLowerCase().contains(normalizedQuery) &&
              !period.toLowerCase().contains(normalizedQuery) &&
              !amountStr.toLowerCase().contains(normalizedQuery)) {
            continue;
          }
        }
        matchedBudgets.add(budget);
      }
    }

    return GlobalSearchResults(
      transactions: List.unmodifiable(matchedTxs),
      ledgers: List.unmodifiable(matchedLedgers),
      accounts: List.unmodifiable(matchedAccounts),
      contacts: List.unmodifiable(matchedContacts),
      budgets: List.unmodifiable(matchedBudgets),
    );
  }

  bool _matchesTransaction(Transaction tx, String q) {
    if ((tx.note ?? '').toLowerCase().contains(q)) return true;
    if ((tx.referenceNumber ?? '').toLowerCase().contains(q)) return true;
    if (tx.type.name.toLowerCase().contains(q)) return true;

    final amountStr = MoneyInputParser.formatEditable(tx.amountMinor.abs());
    if (amountStr.toLowerCase().contains(q)) return true;

    final acc = accountMap[tx.accountId];
    if (acc != null && acc.name.toLowerCase().contains(q)) return true;

    if (tx.destinationAccountId != null) {
      final dest = accountMap[tx.destinationAccountId!];
      if (dest != null && dest.name.toLowerCase().contains(q)) return true;
    }

    if (tx.ledgerId != null) {
      final path = ledgerPaths[tx.ledgerId!];
      if (path != null && path.toLowerCase().contains(q)) return true;
    }

    if (tx.contactId != null) {
      final contact = contactMap[tx.contactId!];
      if (contact != null && contact.name.toLowerCase().contains(q)) {
        return true;
      }
    }

    return false;
  }

  void _sortTransactions(List<Transaction> list, GlobalSearchSort sort) {
    switch (sort) {
      case GlobalSearchSort.dateDesc:
        list.sort((a, b) {
          final cmp = b.transactionDate.compareTo(a.transactionDate);
          return cmp != 0 ? cmp : b.createdAt.compareTo(a.createdAt);
        });
      case GlobalSearchSort.dateAsc:
        list.sort((a, b) {
          final cmp = a.transactionDate.compareTo(b.transactionDate);
          return cmp != 0 ? cmp : a.createdAt.compareTo(b.createdAt);
        });
      case GlobalSearchSort.amountDesc:
        list.sort((a, b) {
          final cmp = b.amountMinor.abs().compareTo(a.amountMinor.abs());
          return cmp != 0
              ? cmp
              : b.transactionDate.compareTo(a.transactionDate);
        });
      case GlobalSearchSort.amountAsc:
        list.sort((a, b) {
          final cmp = a.amountMinor.abs().compareTo(b.amountMinor.abs());
          return cmp != 0
              ? cmp
              : b.transactionDate.compareTo(a.transactionDate);
        });
    }
  }
}
