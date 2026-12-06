import Foundation

struct QuickAccessBudgetSummary: Codable {
  let budgetId: String?
  let ledgerName: String
  let allocatedMinor: Int?
  let spentMinor: Int?
  let remainingMinor: Int?
  let utilizationPercent: Int?
  let isHidden: Bool
}

struct QuickAccessLedgerItem: Codable {
  let id: String
  let name: String
  let type: String
}

struct QuickAccessSnapshot: Codable {
  let schemaVersion: Int
  let currencyCode: String
  let appLockEnabled: Bool
  let hideAmountsInAppSwitcher: Bool
  let defaultAccountId: String?
  let defaultAccountName: String?
  let ledgers: [QuickAccessLedgerItem]
  let budgetSummary: QuickAccessBudgetSummary?
  let updatedAt: String

  static let empty = QuickAccessSnapshot(
    schemaVersion: 1,
    currencyCode: "USD",
    appLockEnabled: false,
    hideAmountsInAppSwitcher: true,
    defaultAccountId: nil,
    defaultAccountName: nil,
    ledgers: [],
    budgetSummary: nil,
    updatedAt: ""
  )
}

struct QueuedQuickOperationRecord: Codable {
  let operationId: String
  let type: String
  let amountMinor: Int
  let currencyCode: String
  let ledgerId: String?
  let ledgerName: String?
  let accountId: String?
  let note: String?
  let createdAt: String
  let source: String
}

enum QuickAccessError: LocalizedError {
  case appLockEnabled
  case invalidAmount

  var errorDescription: String? {
    switch self {
    case .appLockEnabled:
      return "App Lock is enabled. Open My Expense Book and unlock it to record transactions."
    case .invalidAmount:
      return "Please provide an amount greater than zero."
    }
  }
}

/// Coordinated App Group storage for read-only WidgetKit snapshots and the
/// durable, idempotent native-to-Flutter operation queue.
///
/// Native extensions never modify Flutter's authoritative financial JSON files.
final class QuickAccessSharedStore {
  static let shared = QuickAccessSharedStore()
  static let appGroupIdentifier = "group.com.myexpensebook.app"

  private let snapshotFileName = "quick_access_snapshot.json"
  private let queueDirName = "pending_quick_ops"

  private init() {}

  private var containerURL: URL {
    if let groupURL = FileManager.default.containerURL(
      forSecurityApplicationGroupIdentifier: Self.appGroupIdentifier
    ) {
      return groupURL
    }
    let fallback = FileManager.default.urls(
      for: .applicationSupportDirectory,
      in: .userDomainMask
    ).first ?? FileManager.default.temporaryDirectory
    return fallback.appendingPathComponent("QuickAccessFallback", isDirectory: true)
  }

  private var snapshotURL: URL {
    containerURL.appendingPathComponent(snapshotFileName)
  }

  private var queueDirectoryURL: URL {
    containerURL.appendingPathComponent(queueDirName, isDirectory: true)
  }

  func readSnapshot() -> QuickAccessSnapshot {
    let url = snapshotURL
    var result = QuickAccessSnapshot.empty
    let coordinator = NSFileCoordinator()
    var coordError: NSError?
    coordinator.coordinate(readingItemAt: url, options: [], error: &coordError) { readURL in
      guard let data = try? Data(contentsOf: readURL),
            let decoded = try? JSONDecoder().decode(QuickAccessSnapshot.self, from: data) else {
        return
      }
      result = decoded
    }
    return result
  }

  func writeSnapshotJson(_ jsonString: String) throws {
    guard let data = jsonString.data(using: .utf8) else { return }
    try FileManager.default.createDirectory(
      at: containerURL,
      withIntermediateDirectories: true
    )
    let url = snapshotURL
    let coordinator = NSFileCoordinator()
    var coordError: NSError?
    var writeError: Error?
    coordinator.coordinate(writingItemAt: url, options: .forReplacing, error: &coordError) { writeURL in
      do {
        try data.write(to: writeURL, options: .atomic)
      } catch {
        writeError = error
      }
    }
    if let coordError { throw coordError }
    if let writeError { throw writeError }
  }

  func enqueueOperation(
    type: String,
    amountMinor: Int,
    ledgerName: String?,
    note: String?,
    source: String
  ) throws -> QueuedQuickOperationRecord {
    guard amountMinor > 0 else {
      throw QuickAccessError.invalidAmount
    }
    let snapshot = readSnapshot()
    if snapshot.appLockEnabled {
      throw QuickAccessError.appLockEnabled
    }

    let opId = UUID().uuidString.lowercased()
    let matchedLedger = ledgerName.flatMap { needle -> QuickAccessLedgerItem? in
      let normalized = needle.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
      guard !normalized.isEmpty else { return nil }
      return snapshot.ledgers.first {
        $0.type == type && $0.name.lowercased() == normalized
      }
    }

    let record = QueuedQuickOperationRecord(
      operationId: opId,
      type: type,
      amountMinor: amountMinor,
      currencyCode: snapshot.currencyCode,
      ledgerId: matchedLedger?.id,
      ledgerName: ledgerName,
      accountId: snapshot.defaultAccountId,
      note: note,
      createdAt: ISO8601DateFormatter().string(from: Date()),
      source: source
    )

    try FileManager.default.createDirectory(
      at: queueDirectoryURL,
      withIntermediateDirectories: true
    )
    let fileURL = queueDirectoryURL.appendingPathComponent("\(opId).json")
    let data = try JSONEncoder().encode(record)

    let coordinator = NSFileCoordinator()
    var coordError: NSError?
    var writeError: Error?
    coordinator.coordinate(writingItemAt: fileURL, options: .forReplacing, error: &coordError) { writeURL in
      do {
        try data.write(to: writeURL, options: .atomic)
      } catch {
        writeError = error
      }
    }
    if let coordError { throw coordError }
    if let writeError { throw writeError }
    return record
  }

  func readPendingOperationsJson() -> [String] {
    guard let files = try? FileManager.default.contentsOfDirectory(
      at: queueDirectoryURL,
      includingPropertiesForKeys: nil
    ) else {
      return []
    }
    var payloads: [String] = []
    let coordinator = NSFileCoordinator()
    for fileURL in files where fileURL.pathExtension == "json" {
      var coordError: NSError?
      coordinator.coordinate(readingItemAt: fileURL, options: [], error: &coordError) { readURL in
        if let data = try? Data(contentsOf: readURL),
           let str = String(data: data, encoding: .utf8) {
          payloads.append(str)
        }
      }
    }
    return payloads
  }

  func acknowledgeOperation(id: String) {
    let sanitized = id.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !sanitized.isEmpty else { return }
    let fileURL = queueDirectoryURL.appendingPathComponent("\(sanitized).json")
    guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
    let coordinator = NSFileCoordinator()
    var coordError: NSError?
    coordinator.coordinate(writingItemAt: fileURL, options: .forDeleting, error: &coordError) { deleteURL in
      try? FileManager.default.removeItem(at: deleteURL)
    }
  }
}
