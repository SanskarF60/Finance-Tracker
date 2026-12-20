import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:uuid/uuid.dart';

/// Idempotent first-launch bootstrapper creating the initial finance book,
/// default Cash account, and default expense/income ledgers.
class FirstLaunchBootstrapper {
  FirstLaunchBootstrapper(this._ref, {Uuid uuid = const Uuid()}) : _uuid = uuid;

  final Ref _ref;
  final Uuid _uuid;

  static const String defaultCurrencyCode = 'INR';

  static const List<({String name, String icon, int color})>
  _defaultExpenseLedgers = [
    (name: 'Food & Dining', icon: 'restaurant', color: 0xFFDC2626),
    (name: 'Groceries', icon: 'shopping_cart', color: 0xFFEA580C),
    (name: 'Transport', icon: 'directions_car', color: 0xFFD97706),
    (name: 'Utilities', icon: 'bolt', color: 0xFF2563EB),
    (name: 'Shopping', icon: 'shopping_bag', color: 0xFF9333EA),
    (name: 'Health', icon: 'medical_services', color: 0xFF0D9488),
    (name: 'Other Expense', icon: 'category', color: 0xFF64748B),
  ];

  static const List<({String name, String icon, int color})>
  _defaultIncomeLedgers = [
    (name: 'Salary', icon: 'work', color: 0xFF15803D),
    (name: 'Business', icon: 'storefront', color: 0xFF059669),
    (name: 'Other Income', icon: 'add_circle_outline', color: 0xFF16A34A),
  ];

  /// Initializes default data if no finance book exists yet.
  ///
  /// Safe to call repeatedly: if at least one [FinanceBook] already exists,
  /// this method returns immediately without creating duplicates.
  Future<void>? _inFlight;

  Future<void> ensureInitialized({String currencyCode = defaultCurrencyCode}) {
    return _inFlight ??= _runInitialize(currencyCode).whenComplete(() {
      _inFlight = null;
    });
  }

  Future<void> _runInitialize(String currencyCode) async {
    final notifier = _ref.read(financeStateProvider.notifier);
    final current = await _ref.read(financeStateProvider.future);

    if (current.books.isNotEmpty) {
      return;
    }

    final now = DateTime.now().toUtc();
    final book = FinanceBook(
      id: _uuid.v4(),
      name: 'Personal Book',
      type: BookType.personal,
      currencyCode: currencyCode,
      createdAt: now,
      updatedAt: now,
    );
    await notifier.saveBook(book);

    var sortOrder = 0;
    for (final spec in _defaultExpenseLedgers) {
      await notifier.saveLedger(
        Ledger(
          id: _uuid.v4(),
          name: spec.name,
          type: LedgerType.expense,
          icon: spec.icon,
          color: spec.color,
          sortOrder: sortOrder++,
          createdAt: now,
          updatedAt: now,
        ),
      );
    }

    sortOrder = 0;
    for (final spec in _defaultIncomeLedgers) {
      await notifier.saveLedger(
        Ledger(
          id: _uuid.v4(),
          name: spec.name,
          type: LedgerType.income,
          icon: spec.icon,
          color: spec.color,
          sortOrder: sortOrder++,
          createdAt: now,
          updatedAt: now,
        ),
      );
    }

    final granted = await _ref
        .read(localNotificationServiceProvider)
        .requestPermission();

    await notifier.saveSettings(
      current.settings.copyWith(
        activeBookId: book.id,
        defaultCurrencyCode: book.currencyCode,
        dailyReminderEnabled: granted,
        recurringReminderEnabled: granted,
        budgetAlertsEnabled: granted,
        backupReminderEnabled: granted,
        updatedAt: now,
      ),
    );
  }
}

final firstLaunchBootstrapperProvider = Provider<FirstLaunchBootstrapper>((
  ref,
) {
  return FirstLaunchBootstrapper(ref);
});
