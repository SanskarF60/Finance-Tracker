/// Scope of a finance book.
enum BookType { personal, business }

/// Accounting classification of a ledger.
enum LedgerType { income, expense, asset, liability, equity }

/// Kind of recorded financial transaction.
enum TransactionType { income, expense, transfer, adjustment }

/// Account classification.
enum AccountType { cash, bank, card, wallet, loan, other }

/// Budget recurrence interval.
enum BudgetPeriodType { weekly, monthly, quarterly, yearly, custom }

/// Contact classification.
enum ContactType { merchant, customer, vendor, person, other }

/// Recurrence cadence for scheduled rules.
enum RecurringFrequency { daily, weekly, monthly, yearly }

/// Double-entry accounting direction.
enum AccountingEntryDirection { debit, credit }

/// Theme preference persisted in [AppSettings].
enum AppThemePreference { system, light, dark }
