import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:my_expense_book/app/state/auth_provider.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/data/local/security_service.dart';
import 'package:my_expense_book/features/security/presentation/auth_screens.dart';

/// Wraps the application to enforce:
/// - App-switcher privacy shield when [AppSettings.hideAmountsInAppSwitcher] is true.
/// - Background lock timeout + optional biometric unlock with secure PIN fallback.
class AppLockGate extends ConsumerStatefulWidget {
  const AppLockGate({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate>
    with WidgetsBindingObserver {
  final _pinController = TextEditingController();

  bool _inAppSwitcher = false;
  bool _isLocked = false;
  bool _initialChecked = false;
  bool _biometricAttempted = false;
  bool _hasPinConfigured = false;
  bool _showLoginInstead = false;
  DateTime? _backgroundedAt;
  String? _pinError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pinController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final settings = ref.read(financeStateProvider).asData?.value.settings;
    final hideInSwitcher = settings?.hideAmountsInAppSwitcher ?? true;
    final lockEnabled = settings?.appLockEnabled ?? false;

    switch (state) {
      case AppLifecycleState.inactive:
        if (hideInSwitcher) {
          setState(() => _inAppSwitcher = true);
        }
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        _backgroundedAt ??= DateTime.now();
        if (hideInSwitcher) {
          setState(() => _inAppSwitcher = true);
        }
      case AppLifecycleState.resumed:
        ref.read(appControlProvider.notifier).refresh();
        final shouldLock = SecurityService.shouldLockOnResume(
          appLockEnabled: lockEnabled,
          backgroundedAt: _backgroundedAt,
          timeoutSeconds: settings?.lockTimeoutSeconds ?? 0,
        );
        _backgroundedAt = null;
        setState(() {
          _inAppSwitcher = false;
          if (shouldLock) {
            _isLocked = true;
            _biometricAttempted = false;
            _pinError = null;
            _pinController.clear();
          }
        });
        if (shouldLock && (settings?.biometricLockEnabled ?? false)) {
          _tryBiometricUnlock();
        }
      case AppLifecycleState.detached:
        break;
    }
  }

  Future<void> _tryBiometricUnlock() async {
    if (_biometricAttempted) return;
    _biometricAttempted = true;
    final security = ref.read(securityServiceProvider);
    final ok = await security.authenticateBiometric();
    if (!mounted) return;
    if (ok) {
      setState(() {
        _isLocked = false;
        _pinError = null;
        _pinController.clear();
      });
    } else {
      // Biometric cancelled or failed -> fall back to secure PIN
      setState(() {});
    }
  }

  Future<void> _verifyPin() async {
    final security = ref.read(securityServiceProvider);
    final hasPin = await security.hasPin();
    final ok = hasPin
        ? await security.verifyPin(_pinController.text)
        : await security.verifyAccountPassword(_pinController.text);
    if (!mounted) return;
    if (ok) {
      setState(() {
        _isLocked = false;
        _pinError = null;
        _pinController.clear();
      });
    } else {
      setState(() {
        _pinError = hasPin
            ? 'Incorrect PIN. Please try again.'
            : 'Incorrect password. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final control = ref.watch(appControlProvider).asData?.value;
    if (control != null && !control.isAppEnabled) {
      final theme = Theme.of(context);
      final colorScheme = theme.colorScheme;
      return Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 80,
                        height: 80,
                        decoration: BoxDecoration(
                          color: colorScheme.errorContainer,
                          borderRadius: AppRadius.xlAll,
                        ),
                        child: Icon(
                          Icons.block_rounded,
                          size: 44,
                          color: colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    Text(
                      'Application Unavailable',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      control.maintenanceMessage.isNotEmpty
                          ? control.maintenanceMessage
                          : 'This application is currently unavailable. Please try again later.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    AppPrimaryButton(
                      label: 'Retry',
                      onPressed: () =>
                          ref.read(appControlProvider.notifier).refresh(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final authAsync = ref.watch(authStateProvider);
    final authSnapshot = authAsync.asData?.value;
    Widget? authGateScreen;
    if (authSnapshot != null) {
      switch (authSnapshot.status) {
        case AuthStatus.needsSignUp:
          _initialChecked = true;
          _isLocked = false;
          authGateScreen = _showLoginInstead
              ? LoginScreen(
                  profile: null,
                  biometricAvailable: authSnapshot.biometricAvailable,
                  onBackToSignUp: () =>
                      setState(() => _showLoginInstead = false),
                )
              : SignUpScreen(
                  onSignInTap: () => setState(() => _showLoginInstead = true),
                );
        case AuthStatus.needsLogin:
          _initialChecked = true;
          _isLocked = false;
          _showLoginInstead = false;
          authGateScreen = LoginScreen(
            profile: authSnapshot.profile,
            biometricAvailable: authSnapshot.biometricAvailable,
          );
        case AuthStatus.needsBiometricPrompt:
          _initialChecked = true;
          _isLocked = false;
          authGateScreen = BiometricSetupScreen(
            biometricAvailable: authSnapshot.biometricAvailable,
          );
        case AuthStatus.authenticated:
        case AuthStatus.bypassed:
          break;
      }
    }
    if (authGateScreen != null) {
      return Stack(
        children: [
          widget.child,
          Positioned.fill(
            child: Navigator(
              key: ValueKey('${authSnapshot!.status}-$_showLoginInstead'),
              onGenerateRoute: (_) =>
                  MaterialPageRoute<void>(builder: (_) => authGateScreen!),
            ),
          ),
        ],
      );
    }

    final financeAsync = ref.watch(financeStateProvider);
    final settings = financeAsync.asData?.value.settings;

    if (!_initialChecked && settings != null) {
      _initialChecked = true;
      if (settings.appLockEnabled) {
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          final hasPin = await ref.read(securityServiceProvider).hasPin();
          if (!mounted) return;
          _hasPinConfigured = hasPin;
          if (hasPin || settings.biometricLockEnabled) {
            setState(() => _isLocked = true);
            if (settings.biometricLockEnabled) {
              await _tryBiometricUnlock();
            }
          }
        });
      }
    }

    return Stack(
      children: [
        widget.child,
        if (_isLocked)
          Positioned.fill(
            child: Material(
              color: Theme.of(context).colorScheme.surface,
              child: SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Icon(
                            Icons.lock_outline_rounded,
                            size: 48,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Text(
                            'App Locked',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.headlineSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            _hasPinConfigured
                                ? 'Enter your PIN to view financial records.'
                                : 'Unlock with Fingerprint / Face Lock or your account password.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                                ),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          TextField(
                            controller: _pinController,
                            obscureText: true,
                            keyboardType: _hasPinConfigured
                                ? TextInputType.number
                                : TextInputType.visiblePassword,
                            textAlign: TextAlign.center,
                            onSubmitted: (_) => _verifyPin(),
                            decoration: InputDecoration(
                              labelText: _hasPinConfigured ? 'PIN' : 'Password',
                              errorText: _pinError,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          AppPrimaryButton(
                            label: 'Unlock',
                            isFullWidth: true,
                            onPressed: _verifyPin,
                          ),
                          if (settings?.biometricLockEnabled ?? false) ...[
                            const SizedBox(height: AppSpacing.sm),
                            TextButton.icon(
                              onPressed: () {
                                _biometricAttempted = false;
                                _tryBiometricUnlock();
                              },
                              icon: const Icon(Icons.fingerprint_rounded),
                              label: const Text('Use Fingerprint / Face Lock'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          )
        else if (_inAppSwitcher)
          Positioned.fill(
            child: Material(
              color: Theme.of(context).colorScheme.surface,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.visibility_off_outlined,
                      size: 48,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'My Expen\$e Book',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Sensitive financial values hidden',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
