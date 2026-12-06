import 'dart:convert';
import 'dart:io';

import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/services/report_calculator.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

enum CsvExportType {
  allTransactions('All Transactions'),
  filteredTransactions('Filtered Transactions'),
  ledgerHistory('Ledger History'),
  budgetVsActual('Budget vs Actual'),
  accountHistory('Account History'),
  financialReport('Financial Report');

  const CsvExportType(this.label);
  final String label;
}

class CsvExportRequest {
  const CsvExportRequest({
    required this.type,
    this.dateRange,
    this.ledgerId,
    this.accountId,
    this.transactionType,
    this.budgetPeriodType = BudgetPeriodType.monthly,
  });

  final CsvExportType type;
  final ReportDateRange? dateRange;
  final String? ledgerId;
  final String? accountId;
  final TransactionType? transactionType;
  final BudgetPeriodType budgetPeriodType;
}

/// Offline-first UTF-8 CSV generator and platform share helper.
///
/// - Uses integer minor units for exact monetary formatting.
/// - Escapes commas, quotes, and multiline notes per RFC 4180.
/// - Mitigates spreadsheet formula injection in user-entered text fields.
/// - Never uploads files automatically; user initiates share via platform sheet.
class CsvExportService {
  const CsvExportService();

  static const List<String> _formulaTriggers = ['=', '+', '-', '@', '\t', '\r'];

  /// Formats integer [minorUnits] into an exact decimal string (e.g. `-12550` -> `"-125.50"`).
  static String formatExactMinor(int minorUnits, {int decimalDigits = 2}) {
    final isNeg = minorUnits < 0;
    final absVal = minorUnits.abs();
    var divisor = 1;
    for (var i = 0; i < decimalDigits; i++) {
      divisor *= 10;
    }
    final whole = absVal ~/ divisor;
    final frac = (absVal % divisor).toString().padLeft(decimalDigits, '0');
    final sign = isNeg ? '-' : '';
    return decimalDigits > 0 ? '$sign$whole.$frac' : '$sign$whole';
  }

  /// Mitigates spreadsheet formula injection in user-entered text fields and
  /// applies RFC 4180 quoting.
  static String escapeTextField(String? raw) {
    if (raw == null || raw.isEmpty) return '';
    var safe = raw;
    if (_formulaTriggers.any((prefix) => safe.startsWith(prefix))) {
      safe = "'$safe";
    }
    return _rfc4180Quote(safe);
  }

  /// Applies RFC 4180 quoting without formula prefixing (for numeric/ISO columns).
  static String escapeRawField(String raw) => _rfc4180Quote(raw);

  static String _rfc4180Quote(String value) {
    if (value.contains(',') ||
        value.contains('"') ||
        value.contains('\n') ||
        value.contains('\r')) {
      final doubled = value.replaceAll('"', '""');
      return '"$doubled"';
    }
    return value;
  }

  /// Generates a UTF-8 CSV string for [request] from [state].
  static String generateCsv({
    required FinanceState state,
    required CsvExportRequest request,
    Map<String, int> accountBalances = const {},
  }) {
    final accountMap = {for (final a in state.accounts) a.id: a};
    final contactMap = {for (final c in state.contacts) c.id: c};
    final ledgerPaths = <String, String>{};
    for (final l in state.ledgers) {
      final chain = [...state.ledgerTree.ancestorsOf(l.id).reversed, l];
      ledgerPaths[l.id] = chain.map((x) => x.name).join(' > ');
    }

    switch (request.type) {
      case CsvExportType.allTransactions:
        return _buildTransactionsCsv(
          transactions: state.transactionIndex.byDateDesc,
          accountMap: accountMap,
          contactMap: contactMap,
          ledgerPaths: ledgerPaths,
        );

      case CsvExportType.filteredTransactions:
        final txs = _filterTransactions(
          state: state,
          dateRange: request.dateRange,
          ledgerId: request.ledgerId,
          accountId: request.accountId,
          transactionType: request.transactionType,
        );
        return _buildTransactionsCsv(
          transactions: txs,
          accountMap: accountMap,
          contactMap: contactMap,
          ledgerPaths: ledgerPaths,
        );

      case CsvExportType.ledgerHistory:
        final txs = _filterTransactions(
          state: state,
          dateRange: request.dateRange,
          ledgerId: request.ledgerId,
        );
        return _buildTransactionsCsv(
          transactions: txs,
          accountMap: accountMap,
          contactMap: contactMap,
          ledgerPaths: ledgerPaths,
        );

      case CsvExportType.accountHistory:
        final txs = _filterTransactions(
          state: state,
          dateRange: request.dateRange,
          accountId: request.accountId,
        );
        return _buildTransactionsCsv(
          transactions: txs,
          accountMap: accountMap,
          contactMap: contactMap,
          ledgerPaths: ledgerPaths,
        );

      case CsvExportType.budgetVsActual:
        return _buildBudgetVsActualCsv(
          state: state,
          request: request,
          accountBalances: accountBalances,
        );

      case CsvExportType.financialReport:
        return _buildFinancialReportCsv(
          state: state,
          request: request,
          accountBalances: accountBalances,
        );
    }
  }

  static List<Transaction> _filterTransactions({
    required FinanceState state,
    ReportDateRange? dateRange,
    String? ledgerId,
    String? accountId,
    TransactionType? transactionType,
  }) {
    final Iterable<Transaction> base = dateRange != null
        ? dateRange.filterTransactions(state.transactionIndex)
        : state.transactionIndex.byDateDesc;
    final subtree = ledgerId != null
        ? state.ledgerTree.subtreeIds(ledgerId)
        : null;

    return base.where((tx) {
      if (transactionType != null && tx.type != transactionType) return false;
      if (subtree != null &&
          (tx.ledgerId == null || !subtree.contains(tx.ledgerId))) {
        return false;
      }
      if (accountId != null &&
          tx.accountId != accountId &&
          tx.destinationAccountId != accountId) {
        return false;
      }
      return true;
    }).toList();
  }

  static String _buildTransactionsCsv({
    required List<Transaction> transactions,
    required Map<String, Account> accountMap,
    required Map<String, Contact> contactMap,
    required Map<String, String> ledgerPaths,
  }) {
    final buf = StringBuffer()
      ..writeln(
        'ID,Date (ISO),Type,Amount,Currency,Account,Destination Account,Ledger,Contact,Reference,Note',
      );

    for (final tx in transactions) {
      final accName = accountMap[tx.accountId]?.name ?? tx.accountId;
      final destName = tx.destinationAccountId != null
          ? (accountMap[tx.destinationAccountId!]?.name ??
                tx.destinationAccountId!)
          : '';
      final ledgerName = tx.ledgerId != null
          ? (ledgerPaths[tx.ledgerId!] ?? tx.ledgerId!)
          : '';
      final contactName = tx.contactId != null
          ? (contactMap[tx.contactId!]?.name ?? '')
          : '';

      buf.writeln(
        [
          escapeRawField(tx.id),
          escapeRawField(tx.transactionDate.toUtc().toIso8601String()),
          escapeRawField(tx.type.name),
          escapeRawField(formatExactMinor(tx.amountMinor)),
          escapeRawField(tx.currencyCode),
          escapeTextField(accName),
          escapeTextField(destName),
          escapeTextField(ledgerName),
          escapeTextField(contactName),
          escapeTextField(tx.referenceNumber),
          escapeTextField(tx.note),
        ].join(','),
      );
    }

    return buf.toString();
  }

  static String _buildBudgetVsActualCsv({
    required FinanceState state,
    required CsvExportRequest request,
    required Map<String, int> accountBalances,
  }) {
    final range = request.dateRange ?? ReportDateRange.thisMonth();
    final input = ReportCalculationInput(
      accounts: state.accounts,
      ledgers: state.ledgers,
      ledgerTree: state.ledgerTree,
      transactions: state.transactions,
      transactionIndex: state.transactionIndex,
      budgets: state.budgets,
      contacts: state.contacts,
      dateRange: range,
      accountBalances: accountBalances,
      accountingEntries: state.accountingEntries,
    );
    final report = BudgetVsActualReportCalculator(
      periodType: request.budgetPeriodType,
    ).calculate(input);
    final currency = state.settings.defaultCurrencyCode;

    final buf = StringBuffer()
      ..writeln(
        'Ledger,Level,Period Type,Allocated,Actual Spent,Remaining,Overspent,Utilization %,Currency',
      );

    for (final row in [...report.mainLedgerRows, ...report.subLedgerRows]) {
      final s = row.status;
      buf.writeln(
        [
          escapeTextField(row.ledgerName),
          escapeRawField(row.isSubLedger ? 'Sub-Ledger' : 'Main Ledger'),
          escapeRawField(report.periodType.name),
          escapeRawField(formatExactMinor(s.budgetAmountMinor)),
          escapeRawField(formatExactMinor(s.actualSpentMinor)),
          escapeRawField(formatExactMinor(s.remainingMinor)),
          escapeRawField(formatExactMinor(s.overspentMinor)),
          escapeRawField('${s.utilizationPercent}%'),
          escapeRawField(currency),
        ].join(','),
      );
    }

    return buf.toString();
  }

  static String _buildFinancialReportCsv({
    required FinanceState state,
    required CsvExportRequest request,
    required Map<String, int> accountBalances,
  }) {
    final range = request.dateRange ?? ReportDateRange.thisMonth();
    final input = ReportCalculationInput(
      accounts: state.accounts,
      ledgers: state.ledgers,
      ledgerTree: state.ledgerTree,
      transactions: state.transactions,
      transactionIndex: state.transactionIndex,
      budgets: state.budgets,
      contacts: state.contacts,
      dateRange: range,
      accountBalances: accountBalances,
      accountingEntries: state.accountingEntries,
    );
    final ie = const IncomeExpenseReportCalculator().calculate(input);
    final cf = const CashFlowReportCalculator().calculate(input);
    final currency = state.settings.defaultCurrencyCode;

    final buf = StringBuffer()
      ..writeln('Section,Metric,Amount,Currency,Period');
    void addRow(String section, String metric, int minor) {
      buf.writeln(
        [
          escapeTextField(section),
          escapeTextField(metric),
          escapeRawField(formatExactMinor(minor)),
          escapeRawField(currency),
          escapeTextField(range.label),
        ].join(','),
      );
    }

    addRow('Income & Expenses', 'Total Income', ie.incomeMinor);
    addRow('Income & Expenses', 'Total Expenses', ie.expenseMinor);
    addRow('Income & Expenses', 'Net Income', ie.netMinor);
    for (final cat in ie.topExpenseLedgers) {
      addRow('Expense Category', cat.name, cat.amountMinor);
    }
    for (final cat in ie.topIncomeLedgers) {
      addRow('Income Category', cat.name, cat.amountMinor);
    }
    addRow('Cash Flow', 'Opening Cash Balance', cf.openingCashBalanceMinor);
    addRow('Cash Flow', 'Cash Inflows', cf.inflowsMinor);
    addRow('Cash Flow', 'Cash Outflows', cf.outflowsMinor);
    addRow('Cash Flow', 'Net Cash Movement', cf.netCashMovementMinor);
    addRow('Cash Flow', 'Closing Cash Balance', cf.closingCashBalanceMinor);

    return buf.toString();
  }

  /// Writes [csvContent] as UTF-8 to a temporary export file, invokes the
  /// platform share sheet, and cleans up stale temporary export files.
  Future<void> exportAndShare({
    required String csvContent,
    required String fileName,
    Future<void> Function(List<XFile> files, {String? subject})? shareOverride,
    Directory? tempDirOverride,
  }) async {
    final tempRoot = tempDirOverride ?? await getTemporaryDirectory();
    final exportDir = Directory(p.join(tempRoot.path, 'csv_exports'));
    await exportDir.create(recursive: true);
    await cleanupStaleTempExports(exportDir);

    final file = File(p.join(exportDir.path, fileName));
    await file.writeAsBytes(utf8.encode(csvContent), flush: true);

    if (shareOverride != null) {
      await shareOverride([
        XFile(file.path, mimeType: 'text/csv'),
      ], subject: fileName);
      // Safe to delete immediately when caller/test has awaited shareOverride.
      if (await file.exists()) {
        await file.delete();
      }
      return;
    }

    await Share.shareXFiles([
      XFile(file.path, mimeType: 'text/csv'),
    ], subject: fileName);
  }

  /// Removes temporary CSV export files older than [maxAge].
  Future<void> cleanupStaleTempExports(
    Directory exportDir, {
    Duration maxAge = const Duration(minutes: 10),
  }) async {
    if (!await exportDir.exists()) return;
    final cutoff = DateTime.now().subtract(maxAge);
    await for (final entity in exportDir.list()) {
      if (entity is File) {
        try {
          final stat = await entity.stat();
          if (stat.modified.isBefore(cutoff)) {
            await entity.delete();
          }
        } catch (_) {}
      }
    }
  }
}
