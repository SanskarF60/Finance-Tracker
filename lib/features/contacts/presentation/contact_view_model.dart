import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';

/// Derived paid/received totals and linked transactions for a [Contact].
///
/// Never labels the difference as outstanding debt, payable, or receivable.
class ContactTotals {
  const ContactTotals({
    required this.totalPaidMinor,
    required this.totalReceivedMinor,
    required this.linkedTransactions,
  });

  final int totalPaidMinor;
  final int totalReceivedMinor;
  final List<Transaction> linkedTransactions;

  static ContactTotals compute({
    required String contactId,
    required List<Transaction> transactionsDesc,
  }) {
    var paid = 0;
    var received = 0;
    final linked = <Transaction>[];

    for (final tx in transactionsDesc) {
      if (tx.contactId != contactId) continue;
      linked.add(tx);
      if (tx.type == TransactionType.expense) {
        paid += tx.amountMinor;
      } else if (tx.type == TransactionType.income) {
        received += tx.amountMinor;
      }
    }

    return ContactTotals(
      totalPaidMinor: paid,
      totalReceivedMinor: received,
      linkedTransactions: List.unmodifiable(linked),
    );
  }
}

extension ContactTypeDisplay on ContactType {
  String get displayLabel => switch (this) {
    ContactType.person => 'Person',
    ContactType.vendor => 'Vendor',
    ContactType.merchant => 'Merchant',
    ContactType.customer => 'Customer',
    ContactType.other => 'Other',
  };
}
