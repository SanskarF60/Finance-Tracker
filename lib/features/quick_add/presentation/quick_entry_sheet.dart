import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/activity/presentation/activity_screen.dart';
import 'package:my_expense_book/features/contacts/presentation/contact_form_sheet.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_icons.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_selector_sheet.dart';
import 'package:my_expense_book/features/quick_add/presentation/numeric_keypad.dart';
import 'package:my_expense_book/features/quick_add/presentation/quick_entry_draft_provider.dart';
import 'package:uuid/uuid.dart';

/// Fast, Tappy-inspired modal transaction entry sheet.
class QuickEntrySheet extends ConsumerStatefulWidget {
  const QuickEntrySheet({this.initialType, this.initialLedgerId, super.key});

  final TransactionType? initialType;
  final String? initialLedgerId;

  static Future<void> show(
    BuildContext context, {
    TransactionType? initialType,
    String? initialLedgerId,
  }) {
    return Navigator.of(context, rootNavigator: true).push<void>(
      PageRouteBuilder<void>(
        fullscreenDialog: true,
        transitionDuration: const Duration(milliseconds: 300),
        reverseTransitionDuration: const Duration(milliseconds: 260),
        pageBuilder: (_, _, _) => Scaffold(
          body: SafeArea(
            child: QuickEntrySheet(
              initialType: initialType,
              initialLedgerId: initialLedgerId,
            ),
          ),
        ),
        transitionsBuilder: (_, animation, _, child) {
          final slide =
              Tween<Offset>(
                begin: const Offset(0, 1),
                end: Offset.zero,
              ).animate(
                CurvedAnimation(
                  parent: animation,
                  curve: Curves.easeOutCubic,
                  reverseCurve: Curves.easeInCubic,
                ),
              );
          return SlideTransition(position: slide, child: child);
        },
      ),
    );
  }

  @override
  ConsumerState<QuickEntrySheet> createState() => _QuickEntrySheetState();
}

enum _PaymentMethod {
  cash('Cash', AccountType.cash),
  bank('Bank', AccountType.bank),
  creditCard('Credit Card', AccountType.card);

  const _PaymentMethod(this.label, this.accountType);
  final String label;
  final AccountType accountType;
}

class _QuickEntrySheetState extends ConsumerState<QuickEntrySheet> {
  final TextEditingController _noteController = TextEditingController();
  final TextEditingController _referenceController = TextEditingController();

  bool _initialized = false;
  bool _isSaving = false;
  bool _allowImmediatePop = false;
  String? _statusMessage;
  bool _statusIsError = false;

  late TransactionType _type;
  late String _amountText;
  String? _ledgerId;
  String? _accountId;
  _PaymentMethod _paymentMethod = _PaymentMethod.cash;
  late DateTime _transactionDate;
  String? _contactId;

  @override
  void dispose() {
    _noteController.dispose();
    _referenceController.dispose();
    super.dispose();
  }

  void _initFromState(FinanceState state) {
    if (_initialized) return;
    _initialized = true;

    final prefillLedger = widget.initialLedgerId != null
        ? state.ledgerTree.byId(widget.initialLedgerId!)
        : null;

    if (prefillLedger != null) {
      _type = prefillLedger.type == LedgerType.income
          ? TransactionType.income
          : TransactionType.expense;
      _ledgerId = prefillLedger.id;
      _amountText = '0';
      _transactionDate = DateTime.now().toUtc();
      _accountId = QuickEntryHelpers.resolveDefaultAccountId(
        transactionsDesc: state.transactionIndex.byDateDesc,
        accounts: state.accounts,
      );
      return;
    }

    final draft = ref.read(quickEntryDraftProvider);
    if (draft != null) {
      _type = draft.type;
      _amountText = draft.amountText;
      _ledgerId = draft.ledgerId;
      _accountId =
          draft.accountId ??
          QuickEntryHelpers.resolveDefaultAccountId(
            transactionsDesc: state.transactionIndex.byDateDesc,
            accounts: state.accounts,
          );
      _transactionDate = draft.transactionDate ?? DateTime.now().toUtc();
      _noteController.text = draft.note;
      _referenceController.text = draft.referenceNumber;
      _contactId = draft.contactId;
      return;
    }

    final lastTx = state.transactionIndex.byDateDesc
        .where(
          (t) =>
              t.type == TransactionType.expense ||
              t.type == TransactionType.income,
        )
        .firstOrNull;
    if (widget.initialType == null && lastTx != null) {
      _type = lastTx.type;
      _ledgerId = lastTx.ledgerId;
      _accountId = lastTx.accountId;
      final account = state.accounts
          .where((a) => a.id == lastTx.accountId)
          .firstOrNull;
      if (account != null) {
        _paymentMethod = switch (account.type) {
          AccountType.bank => _PaymentMethod.bank,
          AccountType.card => _PaymentMethod.creditCard,
          _ => _PaymentMethod.cash,
        };
      }
    } else {
      _type = widget.initialType ?? TransactionType.expense;
    }
    _amountText = '0';
    _transactionDate = DateTime.now().toUtc();
    _accountId = QuickEntryHelpers.resolveDefaultAccountId(
      transactionsDesc: state.transactionIndex.byDateDesc,
      accounts: state.accounts,
    );
    final recents = QuickEntryHelpers.recentlyUsedLedgers(
      transactionsDesc: state.transactionIndex.byDateDesc,
      tree: state.ledgerTree,
      type: _type,
      limit: 1,
    );
    if (recents.isNotEmpty) {
      _ledgerId = recents.first.id;
    }
  }

  QuickEntryDraft _currentDraft() {
    return QuickEntryDraft(
      type: _type,
      amountText: _amountText,
      ledgerId: _ledgerId,
      accountId: _accountId,
      transactionDate: _transactionDate,
      note: _noteController.text,
      referenceNumber: _referenceController.text,
      contactId: _contactId,
    );
  }

  bool get _hasUnsavedChanges => _currentDraft().hasUnsavedChanges;

  void _onTypeChanged(TransactionType nextType, FinanceState state) {
    setState(() {
      _type = nextType;
      _statusMessage = null;
      final compatible = QuickEntryHelpers.compatibleLedgerType(nextType);
      final currentLedger = _ledgerId != null
          ? state.ledgerTree.byId(_ledgerId!)
          : null;
      if (currentLedger == null || currentLedger.type != compatible) {
        final recents = QuickEntryHelpers.recentlyUsedLedgers(
          transactionsDesc: state.transactionIndex.byDateDesc,
          tree: state.ledgerTree,
          type: nextType,
          limit: 1,
        );
        _ledgerId = recents.isNotEmpty ? recents.first.id : null;
      }
    });
  }

  Future<void> _pickLedger() async {
    FocusScope.of(context).unfocus();
    final chosen = await LedgerSelectorSheet.show(
      context,
      title: _type == TransactionType.income
          ? 'Select Income Category'
          : 'Select Expense Category',
      typeFilter: QuickEntryHelpers.compatibleLedgerType(_type),
      selectedLedgerId: _ledgerId,
    );
    if (chosen != null && mounted) {
      setState(() {
        _ledgerId = chosen.id;
        _statusMessage = null;
      });
    }
  }

  Future<void> _pickDate() async {
    FocusScope.of(context).unfocus();
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _transactionDate.toLocal(),
      firstDate: DateTime(1990),
      lastDate: DateTime(now.year + 5),
    );
    if (picked != null && mounted) {
      setState(() {
        _transactionDate = DateTime.utc(picked.year, picked.month, picked.day);
      });
    }
  }

  Future<void> _pickFromPhoneContacts(FinanceState state) async {
    final picked = await ref
        .read(phoneContactPickerServiceProvider)
        .pickContact();
    if (picked == null || !mounted) return;

    final activeContacts = state.contacts.where((c) => !c.isArchived);
    Contact? matched;
    final pickedPhone = picked.phone?.replaceAll(RegExp(r'\s+'), '');
    for (final c in activeContacts) {
      final cPhone = c.phone?.replaceAll(RegExp(r'\s+'), '');
      if (pickedPhone != null &&
          pickedPhone.isNotEmpty &&
          cPhone == pickedPhone) {
        matched = c;
        break;
      }
      if (c.name.toLowerCase() == picked.name.toLowerCase()) {
        matched = c;
        break;
      }
    }

    if (matched != null) {
      setState(() => _contactId = matched!.id);
      return;
    }

    final now = DateTime.now().toUtc();
    final created = Contact(
      id: const Uuid().v4(),
      name: picked.name,
      type: ContactType.person,
      phone: picked.phone,
      email: picked.email,
      createdAt: now,
      updatedAt: now,
    );
    await ref.read(financeStateProvider.notifier).saveContact(created);
    if (mounted) {
      setState(() => _contactId = created.id);
    }
  }

  Future<void> _pickContact(FinanceState state) async {
    FocusScope.of(context).unfocus();
    final activeContacts = state.contacts.where((c) => !c.isArchived).toList();

    final chosen = await AppBottomSheet.show<String>(
      context,
      title: 'Select Person / Contact',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.contacts_outlined),
            title: const Text('Pick from Phone Contacts'),
            subtitle: const Text('Import a person from your device contacts'),
            onTap: () => Navigator.of(context).pop('__phone__'),
          ),
          ListTile(
            leading: const Icon(Icons.person_add_alt_1_rounded),
            title: const Text('Add New Contact'),
            onTap: () => Navigator.of(context).pop('__add__'),
          ),
          ListTile(
            leading: const Icon(Icons.person_off_outlined),
            title: const Text('None'),
            onTap: () => Navigator.of(context).pop(''),
          ),
          ...activeContacts.map(
            (c) => ListTile(
              title: Text(c.name),
              subtitle: c.phone != null ? Text(c.phone!) : null,
              trailing: c.id == _contactId
                  ? Icon(
                      Icons.check_rounded,
                      color: Theme.of(context).colorScheme.primary,
                    )
                  : null,
              onTap: () => Navigator.of(context).pop(c.id),
            ),
          ),
        ],
      ),
    );
    if (chosen == '__phone__' && mounted) {
      await _pickFromPhoneContacts(state);
      return;
    }
    if (chosen == '__add__' && mounted) {
      final created = await ContactFormSheet.show(context);
      if (created != null && mounted) {
        setState(() => _contactId = created.id);
      }
      return;
    }
    if (chosen != null && mounted) {
      setState(() => _contactId = chosen.isEmpty ? null : chosen);
    }
  }

  Future<void> _handleDismissAttempt() async {
    if (_isSaving) return;
    if (!_hasUnsavedChanges) {
      ref.read(quickEntryDraftProvider.notifier).clearDraft();
      setState(() => _allowImmediatePop = true);
      if (mounted) {
        if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        } else {
          context.go('/home');
        }
      }
      return;
    }

    final action = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Unsaved Transaction'),
        content: const Text(
          'You have unsaved changes. Save as a draft for later or discard?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop('keep'),
            child: const Text('Keep Editing'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop('discard'),
            child: const Text('Discard'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop('draft'),
            child: const Text('Save Draft'),
          ),
        ],
      ),
    );

    if (!mounted) return;
    if (action == 'draft') {
      ref.read(quickEntryDraftProvider.notifier).saveDraft(_currentDraft());
      setState(() => _allowImmediatePop = true);
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      } else {
        context.go('/home');
      }
    } else if (action == 'discard') {
      ref.read(quickEntryDraftProvider.notifier).clearDraft();
      setState(() => _allowImmediatePop = true);
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      } else {
        context.go('/home');
      }
    }
  }

  Future<void> _submit(FinanceState state, {required bool addAnother}) async {
    if (_isSaving) return;
    FocusScope.of(context).unfocus();

    final amountMinor = AmountInputBuffer.toMinorUnits(_amountText);
    if (amountMinor == null || amountMinor <= 0) {
      setState(() {
        _statusMessage = 'Enter a valid amount greater than zero.';
        _statusIsError = true;
      });
      return;
    }

    final ledger = _ledgerId != null ? state.ledgerTree.byId(_ledgerId!) : null;
    final compatibleType = QuickEntryHelpers.compatibleLedgerType(_type);
    if (ledger == null || ledger.isArchived || ledger.type != compatibleType) {
      setState(() {
        _statusMessage = 'Select a valid ${compatibleType.name} ledger.';
        _statusIsError = true;
      });
      return;
    }

    var account = state.accounts.cast<Account?>().firstWhere(
      (a) => !(a?.isArchived ?? true) && a?.type == _paymentMethod.accountType,
      orElse: () => null,
    );
    if (account == null) {
      final now = DateTime.now().toUtc();
      final currencyCode =
          state.activeBook?.currencyCode ?? state.settings.defaultCurrencyCode;
      account = Account(
        id: const Uuid().v4(),
        name: _paymentMethod.label,
        type: _paymentMethod.accountType,
        openingBalanceMinor: 0,
        currencyCode: currencyCode,
        openingDate: now,
      );
      await ref.read(financeStateProvider.notifier).saveAccount(account);
    }

    setState(() {
      _isSaving = true;
      _statusMessage = null;
      _statusIsError = false;
    });

    try {
      final now = DateTime.now().toUtc();
      final currencyCode =
          state.activeBook?.currencyCode ?? account.currencyCode;

      final tx = Transaction(
        id: const Uuid().v4(),
        type: _type,
        amountMinor: amountMinor,
        currencyCode: currencyCode,
        ledgerId: ledger.id,
        accountId: account.id,
        contactId: _contactId,
        transactionDate: _transactionDate,
        note: _noteController.text.trim().isEmpty
            ? null
            : _noteController.text.trim(),
        referenceNumber: _referenceController.text.trim().isEmpty
            ? null
            : _referenceController.text.trim(),
        createdAt: now,
        updatedAt: now,
      );

      await ref.read(financeStateProvider.notifier).saveTransaction(tx);
      ref.read(quickEntryDraftProvider.notifier).clearDraft();

      if (!mounted) return;
      if (addAnother) {
        setState(() {
          _amountText = '0';
          _noteController.clear();
          _referenceController.clear();
          _contactId = null;
          _statusMessage = 'Saved!';
          _statusIsError = false;
        });
      } else {
        setState(() {
          _allowImmediatePop = true;
          _amountText = '0';
          _noteController.clear();
          _referenceController.clear();
          _contactId = null;
        });
        final messenger = ScaffoldMessenger.maybeOf(context);
        if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        } else {
          context.go('/home');
        }
        messenger?.showSnackBar(
          const SnackBar(content: Text('Transaction saved')),
        );
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _statusMessage = 'Failed to save transaction: $error';
          _statusIsError = true;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final financeAsync = ref.watch(financeStateProvider);
    final theme = Theme.of(context);

    return PopScope(
      canPop: _allowImmediatePop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_allowImmediatePop) {
          _handleDismissAttempt();
        }
      },
      child: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: financeAsync.when(
            loading: () => const SizedBox(
              height: 240,
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (error, _) => AppErrorState(
              title: 'Could Not Load Data',
              message: error.toString(),
              onRetry: () => ref.read(financeStateProvider.notifier).retry(),
            ),
            data: (state) {
              _initFromState(state);
              final currencyCode =
                  state.activeBook?.currencyCode ??
                  state.settings.defaultCurrencyCode;
              final parsedMinor =
                  AmountInputBuffer.toMinorUnits(_amountText) ?? 0;

              final recents = QuickEntryHelpers.recentlyUsedLedgers(
                transactionsDesc: state.transactionIndex.byDateDesc,
                tree: state.ledgerTree,
                type: _type,
              );
              final frequents = QuickEntryHelpers.frequentlyUsedLedgers(
                transactionsDesc: state.transactionIndex.byDateDesc,
                tree: state.ledgerTree,
                type: _type,
              );

              // Merge recent + frequent without duplicates, fallback to active
              // ledgers of compatible type if no history yet.
              final quickLedgers = <Ledger>[];
              final seenIds = <String>{};
              for (final l in [...recents, ...frequents]) {
                if (seenIds.add(l.id)) quickLedgers.add(l);
              }
              if (quickLedgers.isEmpty) {
                final compatibleType = QuickEntryHelpers.compatibleLedgerType(
                  _type,
                );
                for (final l in state.ledgers) {
                  if (!l.isArchived &&
                      l.type == compatibleType &&
                      seenIds.add(l.id)) {
                    quickLedgers.add(l);
                    if (quickLedgers.length >= 4) break;
                  }
                }
              }

              final selectedContact = state.contacts
                  .cast<Contact?>()
                  .firstWhere((c) => c?.id == _contactId, orElse: () => null);
              final dateLabel =
                  DateUtils.isSameDay(
                    _transactionDate.toLocal(),
                    DateTime.now(),
                  )
                  ? 'Today'
                  : DateFormat.MMMd().format(_transactionDate.toLocal());

              final colorScheme = theme.colorScheme;

              return Column(
                children: [
                  if (Navigator.of(context).canPop())
                    AppBar(
                      primary: false,
                      title: Text(
                        _type == TransactionType.income
                            ? 'Add Income'
                            : 'Add Expense',
                      ),
                    )
                  else
                    const SizedBox(height: AppSpacing.md),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  for (final option in const [
                                    (
                                      type: TransactionType.expense,
                                      label: 'Expense',
                                      color: Color(0xFF9CA3AF),
                                    ),
                                    (
                                      type: TransactionType.income,
                                      label: 'Income',
                                      color: Color(0xFF3B82F6),
                                    ),
                                  ])
                                    Expanded(
                                      child: InkWell(
                                        onTap: () =>
                                            _onTypeChanged(option.type, state),
                                        borderRadius: BorderRadius.circular(8),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 10,
                                          ),
                                          child: Text(
                                            option.label,
                                            textAlign: TextAlign.center,
                                            style: theme.textTheme.titleSmall
                                                ?.copyWith(
                                                  fontWeight:
                                                      _type == option.type
                                                      ? FontWeight.w700
                                                      : FontWeight.w500,
                                                  color: _type == option.type
                                                      ? option.color
                                                      : Colors.white.withValues(
                                                          alpha: 0.5,
                                                        ),
                                                ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              SizedBox(
                                height: 2.5,
                                child: Stack(
                                  children: [
                                    Container(
                                      color: Colors.white.withValues(
                                        alpha: 0.08,
                                      ),
                                    ),
                                    AnimatedAlign(
                                      duration: const Duration(
                                        milliseconds: 220,
                                      ),
                                      curve: Curves.easeOutCubic,
                                      alignment:
                                          _type == TransactionType.expense
                                          ? Alignment.centerLeft
                                          : Alignment.centerRight,
                                      child: FractionallySizedBox(
                                        widthFactor: 0.5,
                                        child: AnimatedContainer(
                                          duration: const Duration(
                                            milliseconds: 220,
                                          ),
                                          decoration: BoxDecoration(
                                            color:
                                                _type == TransactionType.expense
                                                ? const Color(0xFF9CA3AF)
                                                : const Color(0xFF3B82F6),
                                            borderRadius: BorderRadius.circular(
                                              2,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final isTall = constraints.maxHeight >= 300;
                        var displayedLedgers = quickLedgers.take(4).toList();
                        if (_ledgerId != null &&
                            displayedLedgers.every((l) => l.id != _ledgerId)) {
                          final selected = state.ledgerTree.byId(_ledgerId!);
                          if (selected != null) {
                            displayedLedgers = [
                              selected,
                              ...displayedLedgers.take(3),
                            ];
                          }
                        }
                        return SingleChildScrollView(
                          padding: EdgeInsets.fromLTRB(
                            AppSpacing.lg,
                            isTall ? AppSpacing.md : AppSpacing.xs,
                            AppSpacing.lg,
                            AppSpacing.sm,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Container(
                                constraints: BoxConstraints(
                                  minHeight: isTall ? 116 : 64,
                                ),
                                padding: EdgeInsets.symmetric(
                                  vertical: isTall
                                      ? AppSpacing.xl
                                      : AppSpacing.sm,
                                  horizontal: AppSpacing.lg,
                                ),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      colorScheme.surfaceContainerHigh,
                                      colorScheme.surfaceContainer,
                                    ],
                                  ),
                                  borderRadius: AppRadius.lgAll,
                                  border: Border.all(
                                    color: colorScheme.outlineVariant
                                        .withValues(alpha: 0.8),
                                    width: AppBorders.thin,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: 0.22,
                                      ),
                                      blurRadius: 14,
                                      offset: const Offset(0, 6),
                                    ),
                                    BoxShadow(
                                      color: colorScheme.primary.withValues(
                                        alpha: 0.08,
                                      ),
                                      blurRadius: 6,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Center(
                                  child: AmountDisplay(
                                    minorUnits: parsedMinor,
                                    currencyCode: currencyCode,
                                    tone: _type == TransactionType.income
                                        ? AmountTone.income
                                        : AmountTone.neutral,
                                    size: AmountSize.hero,
                                  ),
                                ),
                              ),
                              if (_statusMessage != null) ...[
                                const SizedBox(height: AppSpacing.xs),
                                Center(
                                  child: AppStatusBadge(
                                    label: _statusMessage!,
                                    tone: _statusIsError
                                        ? StatusTone.expense
                                        : StatusTone.income,
                                  ),
                                ),
                              ],
                              SizedBox(
                                height: isTall ? AppSpacing.md : AppSpacing.xs,
                              ),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  for (final l in displayedLedgers)
                                    Expanded(
                                      child: _CategoryTile(
                                        label: l.name,
                                        emoji: LedgerIconCatalog.emojiFor(
                                          l.icon,
                                        ),
                                        icon: LedgerIconCatalog.resolve(l.icon),
                                        color: Color(l.color),
                                        isSelected: _ledgerId == l.id,
                                        enabled: !_isSaving,
                                        onTap: () => setState(() {
                                          _ledgerId = l.id;
                                          _statusMessage = null;
                                        }),
                                      ),
                                    ),
                                  Expanded(
                                    child: _CategoryTile(
                                      label: 'All Ledgers',
                                      icon: Icons.search_rounded,
                                      color: colorScheme.primary,
                                      isSelected: false,
                                      isAccentLabel: true,
                                      enabled: !_isSaving,
                                      onTap: _pickLedger,
                                    ),
                                  ),
                                ],
                              ),
                              SizedBox(
                                height: isTall ? AppSpacing.md : AppSpacing.xs,
                              ),
                              Row(
                                children: [
                                  PopupMenuButton<_PaymentMethod>(
                                    enabled: !_isSaving,
                                    initialValue: _paymentMethod,
                                    onSelected: (method) => setState(() {
                                      _paymentMethod = method;
                                      _statusMessage = null;
                                    }),
                                    itemBuilder: (_) => _PaymentMethod.values
                                        .map(
                                          (m) =>
                                              PopupMenuItem<_PaymentMethod>(
                                                value: m,
                                                child: Text(m.label),
                                              ),
                                        )
                                        .toList(),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(
                                          alpha: 0.06,
                                        ),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons
                                                .account_balance_wallet_outlined,
                                            size: 15,
                                            color: colorScheme.primary,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            _paymentMethod.label,
                                            style: theme.textTheme.labelMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                          const SizedBox(width: 2),
                                          const Icon(
                                            Icons.keyboard_arrow_down_rounded,
                                            size: 16,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  InkWell(
                                    borderRadius: BorderRadius.circular(20),
                                    onTap: _isSaving ? null : _pickDate,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(
                                          alpha: 0.06,
                                        ),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.calendar_today_outlined,
                                            size: 14,
                                            color: colorScheme.primary,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            dateLabel,
                                            style: theme.textTheme.labelMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                          const SizedBox(width: 2),
                                          const Icon(
                                            Icons.keyboard_arrow_down_rounded,
                                            size: 16,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const Spacer(),
                                  InkWell(
                                    borderRadius: BorderRadius.circular(20),
                                    onTap: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              const ActivityScreen(),
                                        ),
                                      );
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(
                                          alpha: 0.06,
                                        ),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.history_rounded,
                                            size: 15,
                                            color: colorScheme.primary,
                                          ),
                                          const SizedBox(width: 5),
                                          Text(
                                            'History',
                                            style: theme.textTheme.labelMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              SizedBox(
                                height: isTall ? AppSpacing.md : AppSpacing.xs,
                              ),
                              AppTextField(
                                controller: _noteController,
                                label: 'Note (optional)',
                                hint: 'What was this for?',
                                enabled: !_isSaving,
                                textInputAction: TextInputAction.done,
                              ),
                              ExpansionTile(
                                dense: !isTall,
                                tilePadding: EdgeInsets.zero,
                                title: Text(
                                  'Advanced Details',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                children: [
                                  AppTextField(
                                    controller: _referenceController,
                                    label: 'Reference Number (optional)',
                                    hint: 'Receipt / Invoice #',
                                    enabled: !_isSaving,
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  AppSelectorField(
                                    label: 'Contact (optional)',
                                    valueText: selectedContact?.name,
                                    placeholder: 'None',
                                    enabled: !_isSaving,
                                    onTap: () => _pickContact(state),
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  if (MediaQuery.viewInsetsOf(context).bottom == 0)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.xs,
                        AppSpacing.lg,
                        AppSpacing.sm,
                      ),
                      child: NumericKeypad(
                      enabled: !_isSaving,
                      buttonHeight: MediaQuery.sizeOf(context).height >= 700
                          ? 54
                          : 40,
                      onDigit: (d) => setState(() {
                        _amountText = AmountInputBuffer.appendDigit(
                          _amountText,
                          d,
                        );
                        _statusMessage = null;
                      }),
                      onDecimal: () => setState(() {
                        _amountText = AmountInputBuffer.appendDecimal(
                          _amountText,
                        );
                        _statusMessage = null;
                      }),
                      onBackspace: () => setState(() {
                        _amountText = AmountInputBuffer.backspace(_amountText);
                        _statusMessage = null;
                      }),
                      onClear: () => setState(() {
                        _amountText = '0';
                        _statusMessage = null;
                      }),
                    ),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      color: colorScheme.surface,
                      border: Border(
                        top: BorderSide(
                          color: colorScheme.outlineVariant,
                          width: AppBorders.thin,
                        ),
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.sm,
                      AppSpacing.lg,
                      AppSpacing.md,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: AppSecondaryButton(
                            label: 'Save & Add',
                            isLoading: _isSaving,
                            onPressed: _isSaving
                                ? null
                                : () => _submit(state, addAnother: true),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: AppPrimaryButton(
                            label: 'Save',
                            isLoading: _isSaving,
                            onPressed: _isSaving
                                ? null
                                : () => _submit(state, addAnother: false),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.label,
    required this.icon,
    required this.color,
    required this.isSelected,
    required this.enabled,
    required this.onTap,
    this.emoji,
    this.isAccentLabel = false,
  });

  final String label;
  final String? emoji;
  final IconData icon;
  final Color color;
  final bool isSelected;
  final bool enabled;
  final VoidCallback onTap;
  final bool isAccentLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return InkWell(
      borderRadius: AppRadius.mdAll,
      onTap: enabled ? onTap : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: isSelected
                    ? colorScheme.primaryContainer.withValues(alpha: 0.5)
                    : isAccentLabel
                    ? colorScheme.surfaceContainerHighest
                    : Colors.transparent,
                borderRadius: AppRadius.lgAll,
                border: Border.all(
                  color: isSelected ? colorScheme.primary : Colors.transparent,
                  width: 2,
                ),
              ),
              child: Center(
                child: emoji != null
                    ? Text(emoji!, style: const TextStyle(fontSize: 28))
                    : Icon(
                        icon,
                        color: isSelected ? colorScheme.primary : color,
                        size: AppIconSizes.lg,
                      ),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: (isSelected || isAccentLabel)
                    ? FontWeight.w700
                    : FontWeight.w500,
                color: (isSelected || isAccentLabel)
                    ? colorScheme.primary
                    : colorScheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
