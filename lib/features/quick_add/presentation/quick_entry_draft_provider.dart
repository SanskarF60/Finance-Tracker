import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/services/ledger_tree_index.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';

/// Preserved unsaved draft for [QuickEntrySheet].
class QuickEntryDraft {
  const QuickEntryDraft({
    this.type = TransactionType.expense,
    this.amountText = '0',
    this.ledgerId,
    this.accountId,
    this.transactionDate,
    this.note = '',
    this.referenceNumber = '',
    this.contactId,
  });

  final TransactionType type;
  final String amountText;
  final String? ledgerId;
  final String? accountId;
  final DateTime? transactionDate;
  final String note;
  final String referenceNumber;
  final String? contactId;

  bool get hasUnsavedChanges =>
      (amountText != '0' && amountText.isNotEmpty) ||
      note.trim().isNotEmpty ||
      referenceNumber.trim().isNotEmpty;

  QuickEntryDraft copyWith({
    TransactionType? type,
    String? amountText,
    String? ledgerId,
    bool clearLedgerId = false,
    String? accountId,
    bool clearAccountId = false,
    DateTime? transactionDate,
    String? note,
    String? referenceNumber,
    String? contactId,
    bool clearContactId = false,
  }) {
    return QuickEntryDraft(
      type: type ?? this.type,
      amountText: amountText ?? this.amountText,
      ledgerId: clearLedgerId ? null : (ledgerId ?? this.ledgerId),
      accountId: clearAccountId ? null : (accountId ?? this.accountId),
      transactionDate: transactionDate ?? this.transactionDate,
      note: note ?? this.note,
      referenceNumber: referenceNumber ?? this.referenceNumber,
      contactId: clearContactId ? null : (contactId ?? this.contactId),
    );
  }
}

class QuickEntryDraftNotifier extends Notifier<QuickEntryDraft?> {
  @override
  QuickEntryDraft? build() => null;

  void saveDraft(QuickEntryDraft draft) {
    state = draft;
  }

  void clearDraft() {
    state = null;
  }
}

final quickEntryDraftProvider =
    NotifierProvider<QuickEntryDraftNotifier, QuickEntryDraft?>(
      QuickEntryDraftNotifier.new,
    );

/// Pure helpers for fast category and account pre-selection.
abstract final class QuickEntryHelpers {
  static LedgerType compatibleLedgerType(TransactionType type) {
    return type == TransactionType.income
        ? LedgerType.income
        : LedgerType.expense;
  }

  /// Returns up to [limit] most recently used active ledgers for [type].
  static List<Ledger> recentlyUsedLedgers({
    required List<Transaction> transactionsDesc,
    required LedgerTreeIndex tree,
    required TransactionType type,
    int limit = 4,
  }) {
    final targetType = compatibleLedgerType(type);
    final seen = <String>{};
    final result = <Ledger>[];
    for (final tx in transactionsDesc) {
      final id = tx.ledgerId;
      if (id == null || !seen.add(id)) continue;
      final ledger = tree.byId(id);
      if (ledger == null || ledger.isArchived || ledger.type != targetType) {
        continue;
      }
      result.add(ledger);
      if (result.length >= limit) break;
    }
    return result;
  }

  /// Returns up to [limit] most frequently used active ledgers for [type].
  static List<Ledger> frequentlyUsedLedgers({
    required List<Transaction> transactionsDesc,
    required LedgerTreeIndex tree,
    required TransactionType type,
    int limit = 4,
  }) {
    final targetType = compatibleLedgerType(type);
    final counts = <String, int>{};
    for (final tx in transactionsDesc) {
      final id = tx.ledgerId;
      if (id == null) continue;
      final ledger = tree.byId(id);
      if (ledger == null || ledger.isArchived || ledger.type != targetType) {
        continue;
      }
      counts[id] = (counts[id] ?? 0) + 1;
    }

    final sortedIds = counts.keys.toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));

    return [for (final id in sortedIds.take(limit)) tree.byId(id)!];
  }

  /// Resolves the last-used active account ID, falling back to the first active
  /// account.
  static String? resolveDefaultAccountId({
    required List<Transaction> transactionsDesc,
    required List<Account> accounts,
  }) {
    final activeById = {
      for (final a in accounts)
        if (!a.isArchived) a.id: a,
    };
    if (activeById.isEmpty) return null;

    for (final tx in transactionsDesc) {
      if (activeById.containsKey(tx.accountId)) {
        return tx.accountId;
      }
    }
    return activeById.keys.first;
  }
}
