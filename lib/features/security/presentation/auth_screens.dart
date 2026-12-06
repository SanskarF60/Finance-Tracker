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
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  String _selectedCurrency = FirstLaunchBootstrapper.defaultCurrencyCode;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      await ref
          .read(firstLaunchBootstrapperProvider)
          .ensureInitialized(currencyCode: _selectedCurrency);
      await ref
          .read(authStateProvider.notifier)
          .signUp(
            name: _nameController.text,
            email: _emailController.text,
            password: _passwordController.text,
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
        child: Center(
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
                      controller: _nameController,
                      enabled: !_isSubmitting,
                      textInputAction: TextInputAction.next,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Full Name',
                        prefixIcon: Icon(Icons.person_outline_rounded),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Please enter your name.'
                          : null,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: _emailController,
                      enabled: !_isSubmitting,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Email Address',
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                      validator: (v) {
                        final trimmed = v?.trim() ?? '';
                        if (trimmed.isEmpty ||
                            !trimmed.contains('@') ||
                            !trimmed.contains('.')) {
                          return 'Please enter a valid email address.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                    DropdownButtonFormField<String>(
                      initialValue: _selectedCurrency,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Primary Currency',
                        prefixIcon: Icon(Icons.currency_exchange_rounded),
                      ),
                      items: _currencies
                          .map(
                            (c) => DropdownMenuItem<String>(
                              value: c.code,
                              child: Text(c.label),
                            ),
                          )
                          .toList(),
                      onChanged: _isSubmitting
                          ? null
                          : (val) {
                              if (val != null) {
                                setState(() => _selectedCurrency = val);
                              }
                            },
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: _passwordController,
                      enabled: !_isSubmitting,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: 'Set Password',
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
                        suffixIcon: IconButton(
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                      validator: (v) => (v == null || v.length < 6)
                          ? 'Password must be at least 6 characters.'
                          : null,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: _confirmController,
                      enabled: !_isSubmitting,
                      obscureText: _obscureConfirm,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        labelText: 'Confirm Password',
                        prefixIcon: const Icon(Icons.lock_reset_rounded),
                        suffixIcon: IconButton(
                          onPressed: () => setState(
                            () => _obscureConfirm = !_obscureConfirm,
                          ),
                          icon: Icon(
                            _obscureConfirm
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                      validator: (v) => v != _passwordController.text
                          ? 'Passwords do not match.'
                          : null,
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
                        onPressed: _isSubmitting ? null : widget.onSignInTap,
                        child: const Text('Already have an account? Sign In'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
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
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _emailController.text = widget.profile?.email ?? '';
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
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
            email: _emailController.text,
            password: _passwordController.text,
          );
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        if (!ok) {
          _errorMessage = 'Incorrect email or password. Please try again.';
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
        child: Center(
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
                    controller: _emailController,
                    enabled: !_isSubmitting,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Email Address',
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: _passwordController,
                    enabled: !_isSubmitting,
                    obscureText: _obscurePassword,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _loginWithPassword(),
                    decoration: InputDecoration(
                      labelText: 'Password',
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                        onPressed: () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                        icon: Icon(
                          _obscurePassword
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
                      onPressed: _isSubmitting ? null : _loginWithBiometrics,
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
        child: Center(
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
      ),
    );
  }
}
