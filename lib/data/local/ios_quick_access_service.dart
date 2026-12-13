import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/repositories/repositories.dart';
import 'package:my_expense_book/domain/services/accounting_engine.dart';
import 'package:my_expense_book/domain/services/budget_calculator.dart';
import 'package:my_expense_book/domain/services/ledger_tree_index.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';

/// Represents a single queued quick-entry operation created by iOS App Intents,
/// Shortcuts, Siri, or WidgetKit without directly touching Flutter JSON files.
class QueuedQuickOperation {
  const QueuedQuickOperation({
    required this.operationId,
    required this.type,
    required this.amountMinor,
    required this.currencyCode,
    this.ledgerId,
    this.ledgerName,
    this.accountId,
    this.note,
    required this.createdAt,
    this.source = 'app_intent',
  });

  final String operationId;
  final TransactionType type;
  final int amountMinor;
  final String currencyCode;
  final String? ledgerId;
  final String? ledgerName;
  final String? accountId;
  final String? note;
  final DateTime createdAt;
  final String source;

  Map<String, dynamic> toJson() => {
    'operationId': operationId,
    'type': type.name,
    'amountMinor': amountMinor,
    'currencyCode': currencyCode,
    'ledgerId': ledgerId,
    'ledgerName': ledgerName,
    'accountId': accountId,
    'note': note,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'source': source,
  };

  static QueuedQuickOperation? tryFromJson(Map<String, dynamic> json) {
    final opId = json['operationId']?.toString().trim() ?? '';
    final typeRaw = json['type']?.toString().trim().toLowerCase() ?? '';
    final amountRaw = json['amountMinor'];
    final currency = json['currencyCode']?.toString().trim() ?? '';
    final createdAtRaw = json['createdAt']?.toString().trim() ?? '';

    if (opId.isEmpty || currency.length != 3) return null;
    final amountMinor = amountRaw is int
        ? amountRaw
        : int.tryParse(amountRaw?.toString() ?? '');
    if (amountMinor == null || amountMinor <= 0) return null;

    final type = switch (typeRaw) {
      'expense' => TransactionType.expense,
      'income' => TransactionType.income,
      _ => null,
    };
    if (type == null) return null;

    final createdAt = DateTime.tryParse(createdAtRaw)?.toUtc();
    if (createdAt == null) return null;

    return QueuedQuickOperation(
      operationId: opId,
      type: type,
      amountMinor: amountMinor,
      currencyCode: currency.toUpperCase(),
      ledgerId: json['ledgerId']?.toString(),
      ledgerName: json['ledgerName']?.toString(),
      accountId: json['accountId']?.toString(),
      note: json['note']?.toString(),
      createdAt: createdAt,
      source: json['source']?.toString() ?? 'app_intent',
    );
  }
}

/// Platform adapter for coordinated App Group snapshot writes, durable
/// native-to-Flutter operation queue reads/acks, and deep-link forwarding.
abstract interface class QuickAccessPlatformAdapter {
  Future<void> writeWidgetSnapshot(Map<String, dynamic> snapshotJson);
  Future<List<Map<String, dynamic>>> readPendingOperations();
  Future<void> acknowledgeOperation(String operationId);
  Future<String?> getInitialDeepLink();
  Stream<String> get deepLinks;
  void dispose();
}

class PlatformQuickAccessAdapter implements QuickAccessPlatformAdapter {
  PlatformQuickAccessAdapter();

  static const _channel = MethodChannel('com.myexpensebook.app/quick_access');

  static Future<bool> openShortcutsApp() async {
    try {
      return (await _channel.invokeMethod<bool>('openShortcutsApp')) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openSystemSettings() async {
    try {
      return (await _channel.invokeMethod<bool>('openSystemSettings')) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> pinAndroidShortcut(String type) async {
    try {
      return (await _channel.invokeMethod<bool>('pinShortcut', {
            'type': type,
          })) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> pinAndroidWidget() async {
    try {
      return (await _channel.invokeMethod<bool>('pinWidget')) ?? false;
    } catch (_) {
      return false;
    }
  }

  final StreamController<String> _deepLinkController =
      StreamController<String>.broadcast();
  bool _handlerRegistered = false;

  bool get _isSupportedPlatform =>
      !kIsWeb && (Platform.isIOS || Platform.isAndroid);

  void _ensureHandlerRegistered() {
    if (_handlerRegistered || !_isSupportedPlatform) return;
    try {
      _channel.setMethodCallHandler(_handleMethodCall);
      _handlerRegistered = true;
    } catch (_) {
      // Pure Dart unit tests without WidgetsFlutterBinding initialized.
    }
  }

  Future<dynamic> _handleMethodCall(MethodCall call) async {
    if (call.method == 'onDeepLink') {
      final url = call.arguments?.toString();
      if (url != null && url.isNotEmpty) {
        _deepLinkController.add(url);
      }
    }
    return null;
  }

  @override
  Future<void> writeWidgetSnapshot(Map<String, dynamic> snapshotJson) async {
    if (!_isSupportedPlatform) return;
    try {
      await _channel.invokeMethod<void>('writeWidgetSnapshot', {
        'snapshot': jsonEncode(snapshotJson),
      });
    } catch (_) {
      // Best-effort snapshot sync; authoritative storage is unaffected, and
      // pure Dart unit tests may run without a Flutter binary messenger.
    }
  }

  @override
  Future<List<Map<String, dynamic>>> readPendingOperations() async {
    if (!_isSupportedPlatform) return const [];
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>(
        'readPendingOperations',
      );
      if (raw == null) return const [];
      final result = <Map<String, dynamic>>[];
      for (final item in raw) {
        if (item is String) {
          final decoded = jsonDecode(item);
          if (decoded is Map<String, dynamic>) {
            result.add(decoded);
          }
        } else if (item is Map) {
          result.add(Map<String, dynamic>.from(item));
        }
      }
      return result;
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> acknowledgeOperation(String operationId) async {
    if (!_isSupportedPlatform) return;
    try {
      await _channel.invokeMethod<void>('acknowledgeOperation', {
        'operationId': operationId,
      });
    } catch (_) {
      // Idempotency in Flutter prevents duplicate processing even if ack fails.
    }
  }

  @override
  Future<String?> getInitialDeepLink() async {
    if (!_isSupportedPlatform) return null;
    try {
      return await _channel.invokeMethod<String>('getInitialDeepLink');
    } catch (_) {
      return null;
    }
  }

  @override
  Stream<String> get deepLinks {
    _ensureHandlerRegistered();
    return _deepLinkController.stream;
  }

  @override
  void dispose() {
    _deepLinkController.close();
  }
}

/// Coordinates iOS WidgetKit snapshots, App Intent operation queue ingestion,
/// and deep-link route resolution while keeping Flutter's JSON storage as the
/// single authoritative source of truth.
class IosQuickAccessService {
  IosQuickAccessService({QuickAccessPlatformAdapter? adapter})
    : _adapter = adapter ?? PlatformQuickAccessAdapter();

  final QuickAccessPlatformAdapter _adapter;

  /// Parses an incoming deep link (e.g. `myexpensebook://quick-add?type=expense`)
  /// into an in-app GoRouter path, or `null` if unrecognized.
  static String? parseDeepLinkToRoute(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null) return null;

    if (uri.scheme == 'myexpensebook') {
      final host = uri.host.toLowerCase();
      final query = uri.hasQuery ? '?${uri.query}' : '';
      return switch (host) {
        'quick-add' => '/quick-add$query',
        'budgets' => '/budgets',
        'reports' => '/reports',
        'activity' => '/activity',
        'home' || '' => '/home',
        _ => null,
      };
    }

    if (rawUrl.startsWith('/')) {
      return rawUrl;
    }
    return null;
  }

  /// Builds a privacy-aware read-only snapshot for WidgetKit & App Intents.
  ///
  /// When [AppSettings.appLockEnabled] or [AppSettings.hideAmountsInAppSwitcher]
  /// is enabled, sensitive monetary values are redacted from the snapshot.
  static Map<String, dynamic> buildWidgetSnapshot({
    required AppSettings settings,
    required List<Account> accounts,
    required List<Ledger> ledgers,
    required List<Budget> budgets,
    required List<Transaction> transactions,
    DateTime? referenceDate,
  }) {
    final hideSensitive =
        settings.appLockEnabled || settings.hideAmountsInAppSwitcher;
    final tree = LedgerTreeIndex(ledgers);

    Account? defaultAccount;
    if (settings.defaultAccountId != null) {
      for (final a in accounts) {
        if (a.id == settings.defaultAccountId && !a.isArchived) {
          defaultAccount = a;
          break;
        }
      }
    }
    defaultAccount ??= accounts.cast<Account?>().firstWhere(
      (a) => a != null && !a.isArchived,
      orElse: () => null,
    );

    Map<String, dynamic>? budgetSummary;
    final activeBudgets = budgets.where((b) => b.isActive).toList();
    if (activeBudgets.isNotEmpty) {
      final primary = activeBudgets.first;
      final status = BudgetCalculator.evaluate(
        budget: primary,
        tree: tree,
        transactions: transactions,
        referenceDate: referenceDate ?? DateTime.now().toUtc(),
      );
      final ledgerName = tree.byId(primary.ledgerId)?.name ?? 'Budget';
      budgetSummary = {
        'budgetId': primary.id,
        'ledgerName': hideSensitive ? 'Budget Summary' : ledgerName,
        'allocatedMinor': hideSensitive ? null : status.budgetAmountMinor,
        'spentMinor': hideSensitive ? null : status.actualSpentMinor,
        'remainingMinor': hideSensitive ? null : status.remainingMinor,
        'utilizationPercent': hideSensitive ? null : status.utilizationPercent,
        'isHidden': hideSensitive,
      };
    }

    return {
      'schemaVersion': 1,
      'currencyCode': settings.defaultCurrencyCode,
      'appLockEnabled': settings.appLockEnabled,
      'hideAmountsInAppSwitcher': settings.hideAmountsInAppSwitcher,
      'defaultAccountId': defaultAccount?.id,
      'defaultAccountName': defaultAccount?.name,
      'ledgers': ledgers
          .where((l) => !l.isArchived)
          .map((l) => {'id': l.id, 'name': l.name, 'type': l.type.name})
          .toList(),
      'budgetSummary': budgetSummary,
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
    };
  }

  Future<void> publishWidgetSnapshot({
    required AppSettings settings,
    required List<Account> accounts,
    required List<Ledger> ledgers,
    required List<Budget> budgets,
    required List<Transaction> transactions,
  }) {
    final snapshot = buildWidgetSnapshot(
      settings: settings,
      accounts: accounts,
      ledgers: ledgers,
      budgets: budgets,
      transactions: transactions,
    );
    return _adapter.writeWidgetSnapshot(snapshot);
  }

  /// Idempotently ingests pending native-to-Flutter quick operations into
  /// Flutter's authoritative JSON repositories and acknowledges each processed
  /// operation.
  Future<int> drainPendingOperations({
    required TransactionRepository transactionRepo,
    required AccountingEntryRepository accountingEntryRepo,
    required AppSettings settings,
    required List<Account> accounts,
    required List<Ledger> ledgers,
  }) async {
    final rawList = await _adapter.readPendingOperations();
    if (rawList.isEmpty) return 0;

    final ops = <QueuedQuickOperation>[];
    for (final raw in rawList) {
      final parsed = QueuedQuickOperation.tryFromJson(raw);
      if (parsed != null) {
        ops.add(parsed);
      }
    }
    ops.sort((a, b) => a.createdAt.compareTo(b.createdAt));

    final activeAccounts = accounts.where((a) => !a.isArchived).toList();
    final activeLedgers = ledgers.where((l) => !l.isArchived).toList();
    if (activeAccounts.isEmpty) return 0;

    var appliedCount = 0;
    for (final op in ops) {
      final existing = await transactionRepo.getById(op.operationId);
      if (existing != null) {
        await _adapter.acknowledgeOperation(op.operationId);
        continue;
      }

      final account = _resolveAccount(op, settings, activeAccounts);
      if (account == null) continue;

      final ledger = _resolveLedger(op, activeLedgers);
      final now = DateTime.now().toUtc();
      final tx = Transaction(
        id: op.operationId,
        type: op.type,
        amountMinor: op.amountMinor,
        currencyCode: account.currencyCode,
        ledgerId: ledger?.id,
        accountId: account.id,
        transactionDate: op.createdAt,
        note: op.note,
        createdAt: now,
        updatedAt: now,
      );

      await transactionRepo.save(tx);
      for (final entry in AccountingEngine.deriveEntriesForTransaction(tx)) {
        await accountingEntryRepo.save(entry);
      }
      await _adapter.acknowledgeOperation(op.operationId);
      appliedCount++;
    }
    return appliedCount;
  }

  Account? _resolveAccount(
    QueuedQuickOperation op,
    AppSettings settings,
    List<Account> activeAccounts,
  ) {
    if (op.accountId != null) {
      for (final a in activeAccounts) {
        if (a.id == op.accountId) return a;
      }
    }
    if (settings.defaultAccountId != null) {
      for (final a in activeAccounts) {
        if (a.id == settings.defaultAccountId) return a;
      }
    }
    for (final a in activeAccounts) {
      if (a.type == AccountType.cash || a.type == AccountType.bank) return a;
    }
    return activeAccounts.first;
  }

  Ledger? _resolveLedger(QueuedQuickOperation op, List<Ledger> activeLedgers) {
    final targetType = op.type == TransactionType.income
        ? LedgerType.income
        : LedgerType.expense;
    if (op.ledgerId != null) {
      for (final l in activeLedgers) {
        if (l.id == op.ledgerId && l.type == targetType) return l;
      }
    }
    if (op.ledgerName != null && op.ledgerName!.trim().isNotEmpty) {
      final needle = op.ledgerName!.trim().toLowerCase();
      for (final l in activeLedgers) {
        if (l.type == targetType && l.name.toLowerCase() == needle) return l;
      }
    }
    for (final l in activeLedgers) {
      if (l.type == targetType) return l;
    }
    return null;
  }

  Future<String?> consumeInitialDeepLinkRoute() async {
    final raw = await _adapter.getInitialDeepLink();
    if (raw == null) return null;
    return parseDeepLinkToRoute(raw);
  }

  Stream<String> get deepLinkRoutes => _adapter.deepLinks
      .map(parseDeepLinkToRoute)
      .where((route) => route != null)
      .cast<String>();

  void dispose() {
    _adapter.dispose();
  }
}
