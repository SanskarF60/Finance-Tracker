import AppIntents
import Foundation
import WidgetKit

@available(iOS 16.0, *)
struct AddExpenseIntent: AppIntent {
  static var title: LocalizedStringResource = "Add Expense"
  static var description = IntentDescription(
    "Record an expense into My Expense Book using the coordinated offline queue."
  )
  static var openAppWhenRun: Bool = false

  @Parameter(title: "Amount")
  var amount: Double

  @Parameter(title: "Category / Ledger")
  var category: String?

  @Parameter(title: "Note")
  var note: String?

  func perform() async throws -> some IntentResult & ProvidesDialog {
    let minor = Int((amount * 100.0).rounded())
    let record = try QuickAccessSharedStore.shared.enqueueOperation(
      type: "expense",
      amountMinor: minor,
      ledgerName: category,
      note: note,
      source: "app_intent"
    )
    WidgetCenter.shared.reloadAllTimelines()
    return .result(
      dialog: "Queued expense of \(record.currencyCode) \(String(format: "%.2f", amount))."
    )
  }
}

@available(iOS 16.0, *)
struct AddIncomeIntent: AppIntent {
  static var title: LocalizedStringResource = "Add Income"
  static var description = IntentDescription(
    "Record an income entry into My Expense Book using the coordinated offline queue."
  )
  static var openAppWhenRun: Bool = false

  @Parameter(title: "Amount")
  var amount: Double

  @Parameter(title: "Category / Ledger")
  var category: String?

  @Parameter(title: "Note")
  var note: String?

  func perform() async throws -> some IntentResult & ProvidesDialog {
    let minor = Int((amount * 100.0).rounded())
    let record = try QuickAccessSharedStore.shared.enqueueOperation(
      type: "income",
      amountMinor: minor,
      ledgerName: category,
      note: note,
      source: "app_intent"
    )
    WidgetCenter.shared.reloadAllTimelines()
    return .result(
      dialog: "Queued income of \(record.currencyCode) \(String(format: "%.2f", amount))."
    )
  }
}

@available(iOS 16.0, *)
struct OpenQuickExpenseIntent: AppIntent {
  static var title: LocalizedStringResource = "Open Quick Expense"
  static var description = IntentDescription(
    "Opens My Expense Book directly to the Quick Expense entry sheet."
  )
  static var openAppWhenRun: Bool = true

  func perform() async throws -> some IntentResult {
    return .result()
  }
}

@available(iOS 16.0, *)
struct MyExpenseBookShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: AddExpenseIntent(),
      phrases: [
        "Add expense in \(.applicationName)",
        "Log expense in \(.applicationName)",
        "Quick expense in \(.applicationName)"
      ],
      shortTitle: "Add Expense",
      systemImageName: "minus.circle.fill"
    )
    AppShortcut(
      intent: AddIncomeIntent(),
      phrases: [
        "Add income in \(.applicationName)",
        "Log income in \(.applicationName)"
      ],
      shortTitle: "Add Income",
      systemImageName: "plus.circle.fill"
    )
  }
}
