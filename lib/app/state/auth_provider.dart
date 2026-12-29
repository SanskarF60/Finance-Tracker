import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/data/local/security_service.dart';
import 'package:my_expense_book/data/remote/cloud_api_service.dart';

/// Holds the reactive authentication & onboarding gate state backed by
/// [SecurityService].
class AuthController extends AsyncNotifier<AuthSnapshot> {
  @override
  Future<AuthSnapshot> build() async {
    final security = ref.watch(securityServiceProvider);
    return security.getAuthSnapshot();
  }

  Future<void> refresh() async {
    final security = ref.read(securityServiceProvider);
    state = AsyncData(await security.getAuthSnapshot());
  }

  Future<void> signUp({
    required String name,
    required String email,
    required String password,
    String primaryCurrency = 'INR',
  }) async {
    final security = ref.read(securityServiceProvider);
    await security.signUp(
      name: name,
      email: email,
      password: password,
      primaryCurrency: primaryCurrency,
    );
    state = AsyncData(await security.getAuthSnapshot());
  }

  Future<bool> loginWithPassword({
    required String email,
    required String password,
  }) async {
    final security = ref.read(securityServiceProvider);
    final ok = await security.loginWithPassword(
      email: email,
      password: password,
    );
    if (ok) {
      state = AsyncData(await security.getAuthSnapshot());
    }
    return ok;
  }

  Future<bool> loginWithBiometrics() async {
    final security = ref.read(securityServiceProvider);
    final ok = await security.loginWithBiometrics();
    if (ok) {
      state = AsyncData(await security.getAuthSnapshot());
    }
    return ok;
  }

  Future<void> completeBiometricPrompt({required bool enableLock}) async {
    final security = ref.read(securityServiceProvider);
    if (enableLock) {
      final ok = await security.authenticateBiometric(
        reason: 'Verify Fingerprint or Face Lock to secure My Expense Book',
      );
      if (!ok) {
        throw StateError('Biometric verification was cancelled or failed.');
      }
      final currentState = ref.read(financeStateProvider).asData?.value;
      if (currentState != null) {
        await ref
            .read(financeStateProvider.notifier)
            .saveSettings(
              currentState.settings.copyWith(
                appLockEnabled: true,
                biometricLockEnabled: true,
                updatedAt: DateTime.now().toUtc(),
              ),
            );
      }
    }
    await security.markBiometricPrompted();
    state = AsyncData(await security.getAuthSnapshot());
  }

  Future<void> logout() async {
    final security = ref.read(securityServiceProvider);
    await security.logout();
    state = AsyncData(await security.getAuthSnapshot());
  }

  Future<void> resetAccount() async {
    final security = ref.read(securityServiceProvider);
    await security.clearAccount();
    state = AsyncData(await security.getAuthSnapshot());
  }

  Future<void> deleteAccount() async {
    final security = ref.read(securityServiceProvider);
    await security.deleteAccount();
    state = AsyncData(await security.getAuthSnapshot());
  }
}

final authStateProvider = AsyncNotifierProvider<AuthController, AuthSnapshot>(
  AuthController.new,
);

/// Checks and caches the global remote kill-switch (`isAppEnabled`) from
/// MongoDB.
class AppControlController extends AsyncNotifier<AppRemoteControl> {
  @override
  Future<AppRemoteControl> build() async {
    final security = ref.watch(securityServiceProvider);
    return security.checkRemoteAppControl();
  }

  Future<void> refresh() async {
    final security = ref.read(securityServiceProvider);
    state = AsyncData(await security.checkRemoteAppControl());
  }
}

final appControlProvider =
    AsyncNotifierProvider<AppControlController, AppRemoteControl>(
      AppControlController.new,
    );
