import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/domain/value_objects/domain_validation.dart';

/// Pure domain rules governing hierarchical ledgers.
abstract final class LedgerHierarchyRules {
  /// Returns `true` if setting [candidateParentId] on [ledgerId] would create
  /// a self-reference or multi-hop cycle in [ledgers].
  static bool wouldCreateCycle(
    Iterable<Ledger> ledgers, {
    required String ledgerId,
    required String? candidateParentId,
  }) {
    if (candidateParentId == null) return false;
    if (candidateParentId == ledgerId) return true;

    final byId = {for (final l in ledgers) l.id: l};
    final visited = <String>{ledgerId};
    String? current = candidateParentId;

    while (current != null) {
      if (!visited.add(current)) {
        return true;
      }
      current = byId[current]?.parentId;
    }
    return false;
  }

  /// Validates parent existence, `allowChildren`, matching [LedgerType],
  /// archiving consistency, and cycle-freedom for [ledger] within [allLedgers].
  static void validateParentAssignment(
    Ledger ledger,
    Iterable<Ledger> allLedgers,
  ) {
    final parentId = ledger.parentId;
    if (parentId == null) return;

    final byId = {for (final l in allLedgers) l.id: l};
    final parent = byId[parentId];
    if (parent == null) {
      throw const DomainValidationException(
        field: 'parentId',
        message: 'Parent ledger does not exist.',
      );
    }
    if (!parent.allowChildren) {
      throw const DomainValidationException(
        field: 'parentId',
        message: 'Target parent ledger does not allow child sub-ledgers.',
      );
    }
    if (parent.type != ledger.type) {
      throw const DomainValidationException(
        field: 'type',
        message: 'Child ledger type must match parent ledger type.',
      );
    }
    if (parent.isArchived && !ledger.isArchived) {
      throw const DomainValidationException(
        field: 'parentId',
        message: 'Cannot attach an active child ledger to an archived parent.',
      );
    }
    if (wouldCreateCycle(
      allLedgers,
      ledgerId: ledger.id,
      candidateParentId: parentId,
    )) {
      throw const DomainValidationException(
        field: 'parentId',
        message: 'Cyclic ledger hierarchy is not allowed.',
      );
    }
  }

  /// Validates the entire [ledgers] collection has no cycles or invalid links.
  static void validateAll(Iterable<Ledger> ledgers) {
    final list = ledgers.toList();
    for (final ledger in list) {
      validateParentAssignment(ledger, list);
    }
  }
}

/// Pure domain rules governing transaction relationships, currencies, and
/// archiving constraints.
abstract final class TransactionRules {
  /// Validates [transaction] against its [book], source [sourceAccount],
  /// optional [destinationAccount], and optional [ledger].
  static void validateRelationships({
    required Transaction transaction,
    required FinanceBook book,
    required Account sourceAccount,
    Account? destinationAccount,
    Ledger? ledger,
    bool requireActiveEntities = true,
  }) {
    if (transaction.currencyCode != book.currencyCode) {
      throw const DomainValidationException(
        field: 'currencyCode',
        message: 'Transaction currency must match the finance book currency.',
      );
    }
    if (sourceAccount.currencyCode != book.currencyCode) {
      throw const DomainValidationException(
        field: 'accountId',
        message:
            'Source account currency must match the finance book currency.',
      );
    }
    if (requireActiveEntities && sourceAccount.isArchived) {
      throw const DomainValidationException(
        field: 'accountId',
        message: 'Cannot record a transaction against an archived account.',
      );
    }

    if (transaction.type == TransactionType.transfer) {
      if (destinationAccount == null) {
        throw const DomainValidationException(
          field: 'destinationAccountId',
          message: 'Destination account is required for transfers.',
        );
      }
      if (destinationAccount.id != transaction.destinationAccountId) {
        throw const DomainValidationException(
          field: 'destinationAccountId',
          message: 'Destination account ID mismatch.',
        );
      }
      if (destinationAccount.currencyCode != book.currencyCode) {
        throw const DomainValidationException(
          field: 'destinationAccountId',
          message:
              'Destination account currency must match the finance book currency.',
        );
      }
      if (requireActiveEntities && destinationAccount.isArchived) {
        throw const DomainValidationException(
          field: 'destinationAccountId',
          message: 'Cannot transfer to an archived destination account.',
        );
      }
    } else {
      if (ledger == null) {
        throw const DomainValidationException(
          field: 'ledgerId',
          message: 'Ledger is required for non-transfer transactions.',
        );
      }
      if (requireActiveEntities && ledger.isArchived) {
        throw const DomainValidationException(
          field: 'ledgerId',
          message: 'Cannot record a transaction against an archived ledger.',
        );
      }
      if (transaction.type == TransactionType.income &&
          ledger.type != LedgerType.income) {
        throw const DomainValidationException(
          field: 'ledgerId',
          message: 'Income transactions require an income ledger.',
        );
      }
      if (transaction.type == TransactionType.expense &&
          ledger.type != LedgerType.expense) {
        throw const DomainValidationException(
          field: 'ledgerId',
          message: 'Expense transactions require an expense ledger.',
        );
      }
    }
  }
}
