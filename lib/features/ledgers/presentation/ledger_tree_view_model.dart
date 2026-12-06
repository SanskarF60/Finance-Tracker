import 'package:my_expense_book/domain/entities/ledger.dart';
import 'package:my_expense_book/domain/entities/transaction.dart';
import 'package:my_expense_book/domain/services/ledger_tree_index.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';

/// Flattened visible node for lazy `ListView.builder` rendering of arbitrary-depth
/// ledger hierarchies.
class LedgerTreeNode {
  const LedgerTreeNode({
    required this.ledger,
    required this.depth,
    required this.hasChildren,
    required this.breadcrumb,
  });

  final Ledger ledger;
  final int depth;
  final bool hasChildren;
  final String breadcrumb;
}

/// Iterative (non-recursive) tree traversal and search helpers for ledgers.
abstract final class LedgerTreeViewModel {
  /// Builds visible nodes in pre-order traversal using an explicit stack
  /// (safe for arbitrary nesting depth without stack overflow).
  static List<LedgerTreeNode> buildVisibleTree({
    required LedgerTreeIndex tree,
    required Set<String> expandedIds,
    required LedgerType? typeFilter,
    required bool showArchived,
  }) {
    final result = <LedgerTreeNode>[];

    bool isVisible(Ledger l) {
      if (!showArchived && l.isArchived) return false;
      if (typeFilter != null && l.type != typeFilter) return false;
      return true;
    }

    final roots = tree.childrenOf(null).where(isVisible).toList();
    // Stack holds (ledger, depth, breadcrumbPath)
    final stack = <({Ledger ledger, int depth, String path})>[
      for (var i = roots.length - 1; i >= 0; i--)
        (ledger: roots[i], depth: 0, path: roots[i].name),
    ];

    final visited = <String>{};
    while (stack.isNotEmpty) {
      final current = stack.removeLast();
      if (!visited.add(current.ledger.id)) continue;

      final children = tree
          .childrenOf(current.ledger.id)
          .where(isVisible)
          .toList();
      final hasChildren = children.isNotEmpty;

      result.add(
        LedgerTreeNode(
          ledger: current.ledger,
          depth: current.depth,
          hasChildren: hasChildren,
          breadcrumb: current.path,
        ),
      );

      if (hasChildren && expandedIds.contains(current.ledger.id)) {
        for (var i = children.length - 1; i >= 0; i--) {
          final child = children[i];
          stack.add((
            ledger: child,
            depth: current.depth + 1,
            path: '${current.path} > ${child.name}',
          ));
        }
      }
    }

    return result;
  }

  /// Builds a flat list of matching ledgers with full ancestor breadcrumbs.
  static List<LedgerTreeNode> buildFlatList({
    required List<Ledger> ledgers,
    required LedgerTreeIndex tree,
    LedgerType? typeFilter,
    bool showArchived = false,
    String query = '',
  }) {
    final normalizedQuery = query.trim().toLowerCase();
    final filtered =
        ledgers.where((l) {
          if (!showArchived && l.isArchived) return false;
          if (typeFilter != null && l.type != typeFilter) return false;
          if (normalizedQuery.isEmpty) return true;
          final path = breadcrumbFor(l.id, tree).toLowerCase();
          return l.name.toLowerCase().contains(normalizedQuery) ||
              path.contains(normalizedQuery);
        }).toList()..sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );

    return filtered.map((l) {
      return LedgerTreeNode(
        ledger: l,
        depth: 0,
        hasChildren: tree.childrenOf(l.id).isNotEmpty,
        breadcrumb: breadcrumbFor(l.id, tree),
      );
    }).toList();
  }

  /// Returns `Ancestor > ... > Ledger` breadcrumb string.
  static String breadcrumbFor(String ledgerId, LedgerTreeIndex tree) {
    final target = tree.byId(ledgerId);
    if (target == null) return '';
    final ancestors = tree.ancestorsOf(ledgerId).reversed.toList();
    return [for (final a in ancestors) a.name, target.name].join(' > ');
  }

  /// Extracts up to [limit] most recently used active ledger IDs from
  /// [transactionsDesc] (already sorted newest-first).
  static List<Ledger> recentLedgers({
    required List<Transaction> transactionsDesc,
    required LedgerTreeIndex tree,
    LedgerType? typeFilter,
    int limit = 5,
  }) {
    final seen = <String>{};
    final result = <Ledger>[];
    for (final tx in transactionsDesc) {
      final id = tx.ledgerId;
      if (id == null || !seen.add(id)) continue;
      final ledger = tree.byId(id);
      if (ledger == null || ledger.isArchived) continue;
      if (typeFilter != null && ledger.type != typeFilter) continue;
      result.add(ledger);
      if (result.length >= limit) break;
    }
    return result;
  }
}
