import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:my_expense_book/app/state/auth_provider.dart';
import 'package:my_expense_book/app/state/first_launch_bootstrapper.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/data/local/security_service.dart';

/// First-time local account sign-up screen.
class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({this.onSignInTap, super.key});

  final VoidCallback? onSignInTap;

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  static const List<({String code, String label})> _currencies = [
    (code: 'INR', label: 'INR (₹) — Indian Rupee'),
    (code: 'USD', label: r'USD ($) — US Dollar'),
    (code: 'EUR', label: 'EUR (€) — Euro'),
    (code: 'GBP', label: 'GBP (£) — British Pound'),
    (code: 'JPY', label: 'JPY (¥) — Japanese Yen'),
  ];

  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _pinController = TextEditingController();

  String _selectedCurrency = FirstLaunchBootstrapper.defaultCurrencyCode;
  bool _obscurePin = true;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _usernameController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  String _toEmail(String username) {
    final clean = username.trim().toLowerCase();
    return clean.contains('@') ? clean : '$clean@myexpensebook.app';
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      final username = _usernameController.text.trim();
      await ref
          .read(firstLaunchBootstrapperProvider)
          .ensureInitialized(currencyCode: _selectedCurrency);
      await ref
          .read(authStateProvider.notifier)
          .signUp(
            name: username,
            email: _toEmail(username),
            password: _pinController.text.trim(),
            primaryCurrency: _selectedCurrency,
          );
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = e.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(
                              color: colorScheme.primaryContainer,
                              borderRadius: AppRadius.lgAll,
                            ),
                            child: Icon(
                              Icons.account_balance_wallet_rounded,
                              size: 38,
                              color: colorScheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        Text(
                          'Create Your Account',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'Set up your profile once. You stay signed in until you choose to log out.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xl),
                        TextFormField(
                          controller: _usernameController,
                          enabled: !_isSubmitting,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'Username',
                            hintText: 'e.g. sanskar',
                            prefixIcon: Icon(Icons.person_outline_rounded),
                          ),
                          validator: (v) {
                            final trimmed = v?.trim() ?? '';
                            if (trimmed.length < 3) {
                              return 'Username must be at least 3 characters.';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: AppSpacing.md),
                        TextFormField(
                          controller: _pinController,
                          enabled: !_isSubmitting,
                          obscureText: _obscurePin,
                          keyboardType: TextInputType.number,
                          maxLength: 6,
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: (_) => _submit(),
                          decoration: InputDecoration(
                            labelText: 'PIN (4 or 6 digits)',
                            counterText: '',
                            prefixIcon: const Icon(Icons.pin_outlined),
                            suffixIcon: IconButton(
                              onPressed: () =>
                                  setState(() => _obscurePin = !_obscurePin),
                              icon: Icon(
                                _obscurePin
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                            ),
                          ),
                          validator: (v) {
                            final pin = v?.trim() ?? '';
                            if (!RegExp(r'^(\d{4}|\d{6})$').hasMatch(pin)) {
                              return 'Enter a 4 or 6 digit PIN.';
                            }
                            return null;
                          },
                        ),
                        if (_errorMessage != null) ...[
                          const SizedBox(height: AppSpacing.md),
                          Text(
                            _errorMessage!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.error,
                            ),
                          ),
                        ],
                        const SizedBox(height: AppSpacing.xl),
                        AppPrimaryButton(
                          label: 'Create Account',
                          isLoading: _isSubmitting,
                          onPressed: _isSubmitting ? null : _submit,
                        ),
                        if (widget.onSignInTap != null) ...[
                          const SizedBox(height: AppSpacing.md),
                          TextButton(
                            onPressed: _isSubmitting
                                ? null
                                : widget.onSignInTap,
                            child: const Text(
                              'Already have an account? Sign In',
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 12,
              right: 16,
              child: PopupMenuButton<String>(
                enabled: !_isSubmitting,
                initialValue: _selectedCurrency,
                onSelected: (val) => setState(() => _selectedCurrency = val),
                itemBuilder: (_) => _currencies
                    .map(
                      (c) => PopupMenuItem<String>(
                        value: c.code,
                        child: Text(c.label),
                      ),
                    )
                    .toList(),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.currency_exchange_rounded, size: 16),
                      const SizedBox(width: 6),
                      Text(
                        _selectedCurrency,
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 2),
                      const Icon(Icons.arrow_drop_down_rounded, size: 18),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Login screen shown after explicit logout. Supports password and system
/// Fingerprint / Face Lock login.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({
    required this.profile,
    required this.biometricAvailable,
    this.onBackToSignUp,
    super.key,
  });

  final UserAccountProfile? profile;
  final bool biometricAvailable;
  final VoidCallback? onBackToSignUp;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _usernameController = TextEditingController();
  final _pinController = TextEditingController();
  bool _obscurePin = true;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _usernameController.text = widget.profile?.name ?? '';
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  String _toEmail(String username) {
    final clean = username.trim().toLowerCase();
    return clean.contains('@') ? clean : '$clean@myexpensebook.app';
  }

  Future<void> _loginWithPassword() async {
    if (_isSubmitting) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      final ok = await ref
          .read(authStateProvider.notifier)
          .loginWithPassword(
            email: _toEmail(_usernameController.text),
            password: _pinController.text.trim(),
          );
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        if (!ok) {
          _errorMessage = 'Incorrect username or PIN. Please try again.';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = e.toString();
      });
    }
  }

  Future<void> _loginWithBiometrics() async {
    if (_isSubmitting) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    final ok = await ref.read(authStateProvider.notifier).loginWithBiometrics();
    if (!mounted) return;
    setState(() {
      _isSubmitting = false;
      if (!ok) {
        _errorMessage =
            'Fingerprint / Face verification failed. Enter your password.';
      }
    });
  }

  Future<void> _confirmSwitchAccount() async {
    if (widget.profile == null && widget.onBackToSignUp != null) {
      widget.onBackToSignUp!();
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Create New Account?'),
        content: const Text(
          'This will replace the saved login profile on this device. Your expense books and transactions will remain stored locally.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await ref.read(authStateProvider.notifier).resetAccount();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final greeting = (widget.profile?.name.isNotEmpty ?? false)
        ? 'Welcome back, ${widget.profile!.name}'
        : 'Welcome Back';

    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(
                            color: colorScheme.primaryContainer,
                            borderRadius: AppRadius.lgAll,
                          ),
                          child: Icon(
                            Icons.lock_open_rounded,
                            size: 36,
                            color: colorScheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        greeting,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'Log in to continue to your books.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      TextField(
                        controller: _usernameController,
                        enabled: !_isSubmitting,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Username',
                          prefixIcon: Icon(Icons.person_outline_rounded),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      TextField(
                        controller: _pinController,
                        enabled: !_isSubmitting,
                        obscureText: _obscurePin,
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _loginWithPassword(),
                        decoration: InputDecoration(
                          labelText: 'PIN (4 or 6 digits)',
                          counterText: '',
                          prefixIcon: const Icon(Icons.pin_outlined),
                          suffixIcon: IconButton(
                            onPressed: () =>
                                setState(() => _obscurePin = !_obscurePin),
                            icon: Icon(
                              _obscurePin
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                      ),
                      if (_errorMessage != null) ...[
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          _errorMessage!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.error,
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.xl),
                      AppPrimaryButton(
                        label: 'Log In',
                        isLoading: _isSubmitting,
                        onPressed: _isSubmitting ? null : _loginWithPassword,
                      ),
                      if (widget.biometricAvailable) ...[
                        const SizedBox(height: AppSpacing.md),
                        AppSecondaryButton(
                          label: 'Log In with Fingerprint / Face Lock',
                          icon: Icons.fingerprint_rounded,
                          onPressed: _isSubmitting
                              ? null
                              : _loginWithBiometrics,
                        ),
                      ],
                      const SizedBox(height: AppSpacing.lg),
                      TextButton(
                        onPressed: _isSubmitting ? null : _confirmSwitchAccount,
                        child: const Text('Create a Different Account'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// First-time prompt shown once after sign up to enable device Fingerprint /
/// Face Lock.
class BiometricSetupScreen extends ConsumerStatefulWidget {
  const BiometricSetupScreen({required this.biometricAvailable, super.key});

  final bool biometricAvailable;

  @override
  ConsumerState<BiometricSetupScreen> createState() =>
      _BiometricSetupScreenState();
}

class _BiometricSetupScreenState extends ConsumerState<BiometricSetupScreen> {
  bool _isBusy = false;
  String? _errorMessage;

  Future<void> _complete({required bool enableLock}) async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });
    try {
      await ref
          .read(authStateProvider.notifier)
          .completeBiometricPrompt(enableLock: enableLock);
    } catch (e) {
      if (mounted) {
        setState(
          () => _errorMessage =
              'Could not verify Fingerprint / Face Lock. Try again or skip.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 84,
                          height: 84,
                          decoration: BoxDecoration(
                            color: colorScheme.primaryContainer,
                            borderRadius: AppRadius.xlAll,
                          ),
                          child: Icon(
                            Icons.fingerprint_rounded,
                            size: 48,
                            color: colorScheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      Text(
                        'Lock App with Fingerprint or Face Lock?',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        widget.biometricAvailable
                            ? 'Use your phone\'s Fingerprint or Face Lock to quickly unlock My Expense Book and keep your finances private. You can change this anytime in Settings.'
                            : 'Your device does not currently have Fingerprint or Face Lock enrolled. You can enable App Lock anytime in Settings.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (_errorMessage != null) ...[
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          _errorMessage!,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.error,
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.xxl),
                      if (widget.biometricAvailable) ...[
                        AppPrimaryButton(
                          label: 'Enable Fingerprint / Face Lock',
                          icon: Icons.fingerprint_rounded,
                          isLoading: _isBusy,
                          onPressed: _isBusy
                              ? null
                              : () => _complete(enableLock: true),
                        ),
                        const SizedBox(height: AppSpacing.md),
                        AppSecondaryButton(
                          label: 'Not Now',
                          onPressed: _isBusy
                              ? null
                              : () => _complete(enableLock: false),
                        ),
                      ] else
                        AppPrimaryButton(
                          label: 'Continue to App',
                          isLoading: _isBusy,
                          onPressed: _isBusy
                              ? null
                              : () => _complete(enableLock: false),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
