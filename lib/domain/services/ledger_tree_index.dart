import 'package:my_expense_book/domain/entities/ledger.dart';

/// In-memory index for fast ancestor, descendant, and child ledger traversal.
class LedgerTreeIndex {
  LedgerTreeIndex(Iterable<Ledger> ledgers) {
    final map = <String, Ledger>{};
    final childrenMap = <String?, List<Ledger>>{};

    for (final ledger in ledgers) {
      map[ledger.id] = ledger;
      childrenMap.putIfAbsent(ledger.parentId, () => []).add(ledger);
    }

    for (final list in childrenMap.values) {
      list.sort((a, b) {
        final orderCmp = a.sortOrder.compareTo(b.sortOrder);
        if (orderCmp != 0) return orderCmp;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    }

    _byId = Map.unmodifiable(map);
    _childrenByParent = {
      for (final entry in childrenMap.entries)
        entry.key: List.unmodifiable(entry.value),
    };
  }

  late final Map<String, Ledger> _byId;
  late final Map<String?, List<Ledger>> _childrenByParent;

  Ledger? byId(String id) => _byId[id];

  /// Direct children of [parentId] (`null` for root ledgers), sorted by
  /// `sortOrder` then `name`.
  List<Ledger> childrenOf(String? parentId) =>
      _childrenByParent[parentId] ?? const [];

  /// Returns all ancestors of [ledgerId] from immediate parent up to root.
  List<Ledger> ancestorsOf(String ledgerId) {
    final result = <Ledger>[];
    final visited = <String>{ledgerId};
    var current = _byId[ledgerId]?.parentId;

    while (current != null && visited.add(current)) {
      final parent = _byId[current];
      if (parent == null) break;
      result.add(parent);
      current = parent.parentId;
    }
    return List.unmodifiable(result);
  }

  /// Returns all descendants of [ledgerId] in breadth-first order.
  List<Ledger> descendantsOf(String ledgerId) {
    final result = <Ledger>[];
    final visited = <String>{ledgerId};
    final queue = <String>[ledgerId];

    while (queue.isNotEmpty) {
      final currentId = queue.removeAt(0);
      for (final child in childrenOf(currentId)) {
        if (visited.add(child.id)) {
          result.add(child);
          queue.add(child.id);
        }
      }
    }
    return List.unmodifiable(result);
  }

  /// Returns the set containing [ledgerId] and all its descendant IDs.
  Set<String> subtreeIds(String ledgerId) {
    final ids = <String>{ledgerId};
    for (final desc in descendantsOf(ledgerId)) {
      ids.add(desc.id);
    }
    return ids;
  }

  int depthOf(String ledgerId) => ancestorsOf(ledgerId).length;
}
