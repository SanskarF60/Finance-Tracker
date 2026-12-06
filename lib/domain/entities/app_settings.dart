import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/domain/value_objects/domain_validation.dart';

/// Immutable local application settings.
class AppSettings {
  AppSettings({
    this.themePreference = AppThemePreference.system,
    String? activeBookId,
    String defaultCurrencyCode = 'USD',
    int firstDayOfWeek = DateTime.monday,
    int budgetCycleStartDay = 1,
    String? defaultAccountId,
    this.defaultTransactionType = TransactionType.expense,
    this.autoRecordRecurringOnLaunch = false,
    this.appLockEnabled = false,
    this.biometricLockEnabled = false,
    this.lockTimeoutSeconds = 0,
    this.hideAmountsInAppSwitcher = true,
    this.dailyReminderEnabled = false,
    int dailyReminderHour = 20,
    int dailyReminderMinute = 0,
    this.recurringReminderEnabled = false,
    this.budgetAlertsEnabled = false,
    this.backupReminderEnabled = false,
    this.genericNotificationContent = true,
    List<String> notifiedAlertKeys = const [],
    List<String> recentSearches = const [],
    required DateTime updatedAt,
  }) : activeBookId = DomainValidators.optionalUuid(
         activeBookId,
         'activeBookId',
       ),
       defaultAccountId = DomainValidators.optionalUuid(
         defaultAccountId,
         'defaultAccountId',
       ),
       budgetCycleStartDay = DomainValidators.requireIntInRange(
         budgetCycleStartDay,
         1,
         28,
         'budgetCycleStartDay',
       ),
       dailyReminderHour = DomainValidators.requireIntInRange(
         dailyReminderHour,
         0,
         23,
         'dailyReminderHour',
       ),
       dailyReminderMinute = DomainValidators.requireIntInRange(
         dailyReminderMinute,
         0,
         59,
         'dailyReminderMinute',
       ),
       notifiedAlertKeys = List.unmodifiable(notifiedAlertKeys),
       recentSearches = List.unmodifiable(recentSearches),
       defaultCurrencyCode = DomainValidators.requireCurrencyCode(
         defaultCurrencyCode,
         'defaultCurrencyCode',
       ),
       firstDayOfWeek = DomainValidators.requireIntInRange(
         firstDayOfWeek,
         DateTime.monday,
         DateTime.sunday,
         'firstDayOfWeek',
       ),
       updatedAt = updatedAt.toUtc();

  final AppThemePreference themePreference;
  final String? activeBookId;
  final String defaultCurrencyCode;
  final int firstDayOfWeek;
  final int budgetCycleStartDay;
  final String? defaultAccountId;
  final TransactionType defaultTransactionType;
  final bool autoRecordRecurringOnLaunch;
  final bool appLockEnabled;
  final bool biometricLockEnabled;
  final int lockTimeoutSeconds;
  final bool hideAmountsInAppSwitcher;
  final bool dailyReminderEnabled;
  final int dailyReminderHour;
  final int dailyReminderMinute;
  final bool recurringReminderEnabled;
  final bool budgetAlertsEnabled;
  final bool backupReminderEnabled;
  final bool genericNotificationContent;
  final List<String> notifiedAlertKeys;
  final List<String> recentSearches;
  final DateTime updatedAt;

  AppSettings copyWith({
    AppThemePreference? themePreference,
    String? activeBookId,
    bool clearActiveBookId = false,
    String? defaultCurrencyCode,
    int? firstDayOfWeek,
    int? budgetCycleStartDay,
    String? defaultAccountId,
    bool clearDefaultAccountId = false,
    TransactionType? defaultTransactionType,
    bool? autoRecordRecurringOnLaunch,
    bool? appLockEnabled,
    bool? biometricLockEnabled,
    int? lockTimeoutSeconds,
    bool? hideAmountsInAppSwitcher,
    bool? dailyReminderEnabled,
    int? dailyReminderHour,
    int? dailyReminderMinute,
    bool? recurringReminderEnabled,
    bool? budgetAlertsEnabled,
    bool? backupReminderEnabled,
    bool? genericNotificationContent,
    List<String>? notifiedAlertKeys,
    List<String>? recentSearches,
    DateTime? updatedAt,
  }) {
    return AppSettings(
      themePreference: themePreference ?? this.themePreference,
      activeBookId: clearActiveBookId
          ? null
          : (activeBookId ?? this.activeBookId),
      defaultCurrencyCode: defaultCurrencyCode ?? this.defaultCurrencyCode,
      firstDayOfWeek: firstDayOfWeek ?? this.firstDayOfWeek,
      budgetCycleStartDay: budgetCycleStartDay ?? this.budgetCycleStartDay,
      defaultAccountId: clearDefaultAccountId
          ? null
          : (defaultAccountId ?? this.defaultAccountId),
      defaultTransactionType:
          defaultTransactionType ?? this.defaultTransactionType,
      autoRecordRecurringOnLaunch:
          autoRecordRecurringOnLaunch ?? this.autoRecordRecurringOnLaunch,
      appLockEnabled: appLockEnabled ?? this.appLockEnabled,
      biometricLockEnabled: biometricLockEnabled ?? this.biometricLockEnabled,
      lockTimeoutSeconds: lockTimeoutSeconds ?? this.lockTimeoutSeconds,
      hideAmountsInAppSwitcher:
          hideAmountsInAppSwitcher ?? this.hideAmountsInAppSwitcher,
      dailyReminderEnabled: dailyReminderEnabled ?? this.dailyReminderEnabled,
      dailyReminderHour: dailyReminderHour ?? this.dailyReminderHour,
      dailyReminderMinute: dailyReminderMinute ?? this.dailyReminderMinute,
      recurringReminderEnabled:
          recurringReminderEnabled ?? this.recurringReminderEnabled,
      budgetAlertsEnabled: budgetAlertsEnabled ?? this.budgetAlertsEnabled,
      backupReminderEnabled:
          backupReminderEnabled ?? this.backupReminderEnabled,
      genericNotificationContent:
          genericNotificationContent ?? this.genericNotificationContent,
      notifiedAlertKeys: notifiedAlertKeys ?? this.notifiedAlertKeys,
      recentSearches: recentSearches ?? this.recentSearches,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'themePreference': themePreference.name,
      'activeBookId': activeBookId,
      'defaultCurrencyCode': defaultCurrencyCode,
      'firstDayOfWeek': firstDayOfWeek,
      'budgetCycleStartDay': budgetCycleStartDay,
      'defaultAccountId': defaultAccountId,
      'defaultTransactionType': defaultTransactionType.name,
      'autoRecordRecurringOnLaunch': autoRecordRecurringOnLaunch,
      'appLockEnabled': appLockEnabled,
      'biometricLockEnabled': biometricLockEnabled,
      'lockTimeoutSeconds': lockTimeoutSeconds,
      'hideAmountsInAppSwitcher': hideAmountsInAppSwitcher,
      'dailyReminderEnabled': dailyReminderEnabled,
      'dailyReminderHour': dailyReminderHour,
      'dailyReminderMinute': dailyReminderMinute,
      'recurringReminderEnabled': recurringReminderEnabled,
      'budgetAlertsEnabled': budgetAlertsEnabled,
      'backupReminderEnabled': backupReminderEnabled,
      'genericNotificationContent': genericNotificationContent,
      'notifiedAlertKeys': notifiedAlertKeys,
      'recentSearches': recentSearches,
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final rawRecent = json['recentSearches'];
    final recent = rawRecent is List
        ? rawRecent.whereType<String>().toList()
        : const <String>[];
    final rawAlerts = json['notifiedAlertKeys'];
    final alerts = rawAlerts is List
        ? rawAlerts.whereType<String>().toList()
        : const <String>[];
    final rawTxType = json['defaultTransactionType'];
    final defaultTxType = rawTxType is String
        ? TransactionType.values.firstWhere(
            (t) => t.name == rawTxType,
            orElse: () => TransactionType.expense,
          )
        : TransactionType.expense;
    return AppSettings(
      themePreference: DomainValidators.requireEnumJson(
        AppThemePreference.values,
        json,
        'themePreference',
      ),
      activeBookId: DomainValidators.optionalStringJson(json, 'activeBookId'),
      defaultCurrencyCode: DomainValidators.requireStringJson(
        json,
        'defaultCurrencyCode',
      ),
      firstDayOfWeek:
          DomainValidators.optionalIntJson(json, 'firstDayOfWeek') ??
          DateTime.monday,
      budgetCycleStartDay:
          DomainValidators.optionalIntJson(json, 'budgetCycleStartDay') ?? 1,
      defaultAccountId: DomainValidators.optionalStringJson(
        json,
        'defaultAccountId',
      ),
      defaultTransactionType: defaultTxType,
      autoRecordRecurringOnLaunch:
          (json['autoRecordRecurringOnLaunch'] as bool?) ?? false,
      appLockEnabled: (json['appLockEnabled'] as bool?) ?? false,
      biometricLockEnabled: (json['biometricLockEnabled'] as bool?) ?? false,
      lockTimeoutSeconds:
          DomainValidators.optionalIntJson(json, 'lockTimeoutSeconds') ?? 0,
      hideAmountsInAppSwitcher:
          (json['hideAmountsInAppSwitcher'] as bool?) ?? true,
      dailyReminderEnabled: (json['dailyReminderEnabled'] as bool?) ?? false,
      dailyReminderHour:
          DomainValidators.optionalIntJson(json, 'dailyReminderHour') ?? 20,
      dailyReminderMinute:
          DomainValidators.optionalIntJson(json, 'dailyReminderMinute') ?? 0,
      recurringReminderEnabled:
          (json['recurringReminderEnabled'] as bool?) ?? false,
      budgetAlertsEnabled: (json['budgetAlertsEnabled'] as bool?) ?? false,
      backupReminderEnabled: (json['backupReminderEnabled'] as bool?) ?? false,
      genericNotificationContent:
          (json['genericNotificationContent'] as bool?) ?? true,
      notifiedAlertKeys: alerts,
      recentSearches: recent,
      updatedAt: DomainValidators.requireDateTimeJson(json, 'updatedAt'),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! AppSettings || runtimeType != other.runtimeType) {
      return false;
    }
    if (recentSearches.length != other.recentSearches.length ||
        notifiedAlertKeys.length != other.notifiedAlertKeys.length) {
      return false;
    }
    for (var i = 0; i < recentSearches.length; i++) {
      if (recentSearches[i] != other.recentSearches[i]) return false;
    }
    for (var i = 0; i < notifiedAlertKeys.length; i++) {
      if (notifiedAlertKeys[i] != other.notifiedAlertKeys[i]) return false;
    }
    return themePreference == other.themePreference &&
        activeBookId == other.activeBookId &&
        defaultCurrencyCode == other.defaultCurrencyCode &&
        firstDayOfWeek == other.firstDayOfWeek &&
        budgetCycleStartDay == other.budgetCycleStartDay &&
        defaultAccountId == other.defaultAccountId &&
        defaultTransactionType == other.defaultTransactionType &&
        autoRecordRecurringOnLaunch == other.autoRecordRecurringOnLaunch &&
        appLockEnabled == other.appLockEnabled &&
        biometricLockEnabled == other.biometricLockEnabled &&
        lockTimeoutSeconds == other.lockTimeoutSeconds &&
        hideAmountsInAppSwitcher == other.hideAmountsInAppSwitcher &&
        dailyReminderEnabled == other.dailyReminderEnabled &&
        dailyReminderHour == other.dailyReminderHour &&
        dailyReminderMinute == other.dailyReminderMinute &&
        recurringReminderEnabled == other.recurringReminderEnabled &&
        budgetAlertsEnabled == other.budgetAlertsEnabled &&
        backupReminderEnabled == other.backupReminderEnabled &&
        genericNotificationContent == other.genericNotificationContent &&
        updatedAt == other.updatedAt;
  }

  @override
  int get hashCode => Object.hashAll([
    themePreference,
    activeBookId,
    defaultCurrencyCode,
    firstDayOfWeek,
    budgetCycleStartDay,
    defaultAccountId,
    defaultTransactionType,
    autoRecordRecurringOnLaunch,
    appLockEnabled,
    biometricLockEnabled,
    lockTimeoutSeconds,
    hideAmountsInAppSwitcher,
    dailyReminderEnabled,
    dailyReminderHour,
    dailyReminderMinute,
    recurringReminderEnabled,
    budgetAlertsEnabled,
    backupReminderEnabled,
    genericNotificationContent,
    Object.hashAll(notifiedAlertKeys),
    Object.hashAll(recentSearches),
    updatedAt,
  ]);
}
