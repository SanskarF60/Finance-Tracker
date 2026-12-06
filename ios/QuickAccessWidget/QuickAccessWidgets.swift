import SwiftUI
import WidgetKit

extension View {
  @ViewBuilder
  func widgetBackgroundCompatible(clear: Bool = false) -> some View {
    if #available(iOS 17.0, *) {
      if clear {
        containerBackground(.clear, for: .widget)
      } else {
        containerBackground(.fill.tertiary, for: .widget)
      }
    } else {
      self
    }
  }
}

struct QuickAccessTimelineEntry: TimelineEntry {
  let date: Date
  let snapshot: QuickAccessSnapshot
}

struct QuickAccessProvider: TimelineProvider {
  func placeholder(in context: Context) -> QuickAccessTimelineEntry {
    QuickAccessTimelineEntry(date: Date(), snapshot: .empty)
  }

  func getSnapshot(
    in context: Context,
    completion: @escaping (QuickAccessTimelineEntry) -> Void
  ) {
    completion(
      QuickAccessTimelineEntry(
        date: Date(),
        snapshot: QuickAccessSharedStore.shared.readSnapshot()
      )
    )
  }

  func getTimeline(
    in context: Context,
    completion: @escaping (Timeline<QuickAccessTimelineEntry>) -> Void
  ) {
    let entry = QuickAccessTimelineEntry(
      date: Date(),
      snapshot: QuickAccessSharedStore.shared.readSnapshot()
    )
    let nextUpdate = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date()
    completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
  }
}

struct QuickExpenseWidgetView: View {
  let entry: QuickAccessTimelineEntry

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Image(systemName: "minus.circle.fill")
        .font(.title2)
        .foregroundStyle(.red)
      Spacer()
      Text("Add Expense")
        .font(.headline)
      Text("Quick Entry")
        .font(.caption)
        .foregroundStyle(.secondary)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    .padding()
    .widgetURL(URL(string: "myexpensebook://quick-add?type=expense"))
  }
}

struct QuickExpenseWidget: Widget {
  let kind = "QuickExpenseWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: QuickAccessProvider()) { entry in
      QuickExpenseWidgetView(entry: entry)
        .widgetBackgroundCompatible()
    }
    .configurationDisplayName("Quick Expense")
    .description("Tap to log an expense immediately.")
    .supportedFamilies([.systemSmall])
  }
}

struct QuickIncomeWidgetView: View {
  let entry: QuickAccessTimelineEntry

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Image(systemName: "plus.circle.fill")
        .font(.title2)
        .foregroundStyle(.green)
      Spacer()
      Text("Add Income")
        .font(.headline)
      Text("Quick Entry")
        .font(.caption)
        .foregroundStyle(.secondary)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    .padding()
    .widgetURL(URL(string: "myexpensebook://quick-add?type=income"))
  }
}

struct QuickIncomeWidget: Widget {
  let kind = "QuickIncomeWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: QuickAccessProvider()) { entry in
      QuickIncomeWidgetView(entry: entry)
        .widgetBackgroundCompatible()
    }
    .configurationDisplayName("Quick Income")
    .description("Tap to record income immediately.")
    .supportedFamilies([.systemSmall])
  }
}

struct LockScreenQuickAddWidgetView: View {
  @Environment(\.widgetFamily) private var family

  var body: some View {
    Group {
      switch family {
      case .accessoryCircular:
        ZStack {
          AccessoryWidgetBackground()
          Image(systemName: "plus.forwardslash.minus")
            .font(.title3)
        }
      case .accessoryInline:
        Label("Add Expense", systemImage: "minus.circle")
      default:
        HStack(spacing: 6) {
          Image(systemName: "minus.circle.fill")
          VStack(alignment: .leading) {
            Text("Quick Expense")
              .font(.headline)
            Text("Tap to log")
              .font(.caption)
          }
        }
      }
    }
    .widgetURL(URL(string: "myexpensebook://quick-add?type=expense"))
  }
}

struct LockScreenQuickAddWidget: Widget {
  let kind = "LockScreenQuickAddWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: QuickAccessProvider()) { _ in
      LockScreenQuickAddWidgetView()
        .widgetBackgroundCompatible(clear: true)
    }
    .configurationDisplayName("Lock Screen Quick Add")
    .description("Open quick expense entry right from the Lock Screen.")
    .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
  }
}

struct BudgetSummaryWidgetView: View {
  let entry: QuickAccessTimelineEntry

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      if let summary = entry.snapshot.budgetSummary {
        Text(summary.ledgerName)
          .font(.headline)
          .lineLimit(1)

        if summary.isHidden || entry.snapshot.appLockEnabled {
          Spacer()
          Label("Amounts hidden", systemImage: "lock.fill")
            .font(.caption)
            .foregroundStyle(.secondary)
        } else {
          let pct = summary.utilizationPercent ?? 0
          let remaining = Double(summary.remainingMinor ?? 0) / 100.0
          ProgressView(value: min(Double(pct) / 100.0, 1.0))
          Spacer()
          Text("\(pct)% used")
            .font(.caption)
            .foregroundStyle(.secondary)
          Text(
            "\(entry.snapshot.currencyCode) \(String(format: "%.2f", remaining)) left"
          )
          .font(.subheadline.bold())
        }
      } else {
        Text("Budget Summary")
          .font(.headline)
        Spacer()
        Text("No active budget")
          .font(.caption)
          .foregroundStyle(.secondary)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    .padding()
    .widgetURL(URL(string: "myexpensebook://budgets"))
  }
}

struct BudgetSummaryWidget: Widget {
  let kind = "BudgetSummaryWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: QuickAccessProvider()) { entry in
      BudgetSummaryWidgetView(entry: entry)
        .widgetBackgroundCompatible()
    }
    .configurationDisplayName("Budget Summary")
    .description("Shows active budget progress while respecting privacy lock.")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}

@main
struct QuickAccessWidgetBundle: WidgetBundle {
  var body: some Widget {
    QuickExpenseWidget()
    QuickIncomeWidget()
    LockScreenQuickAddWidget()
    BudgetSummaryWidget()
  }
}
