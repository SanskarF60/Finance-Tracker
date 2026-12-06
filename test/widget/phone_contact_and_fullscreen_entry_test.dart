import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_theme.dart';
import 'package:my_expense_book/data/local/phone_contact_picker_service.dart';
import 'package:my_expense_book/data/repositories/json_repositories.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/contacts/presentation/contact_form_sheet.dart';
import 'package:my_expense_book/features/quick_add/presentation/quick_entry_sheet.dart';
import 'package:uuid/uuid.dart';

import '../helpers/fake_repositories.dart';

class _FakePhoneContactAdapter implements PhoneContactPickerAdapter {
  _FakePhoneContactAdapter(this.contactToReturn);

  PickedPhoneContact? contactToReturn;

  @override
  Future<PickedPhoneContact?> pickContact() async => contactToReturn;
}

void main() {
  const uuid = Uuid();
  final now = DateTime.utc(2026, 7, 20, 12);

  group('Full-Screen QuickEntrySheet & Phone Contact Mapping', () {
    late InMemoryStorageService storage;
    late InMemoryTransactionRepository txRepo;
    late InMemoryContactRepository contactRepo;
    late _FakePhoneContactAdapter phoneAdapter;

    setUp(() async {
      storage = InMemoryStorageService();
      await storage.initialize();
      txRepo = InMemoryTransactionRepository();
      contactRepo = InMemoryContactRepository();
      phoneAdapter = _FakePhoneContactAdapter(
        const PickedPhoneContact(
          name: 'Rohan Sharma',
          phone: '+91 98765 43210',
          email: 'rohan@example.com',
        ),
      );

      final bookRepo = JsonFinanceBookRepository(storage);
      final accountRepo = JsonAccountRepository(storage);
      final ledgerRepo = JsonLedgerRepository(storage);

      await bookRepo.save(
        FinanceBook(
          id: uuid.v4(),
          name: 'Personal',
          type: BookType.personal,
          currencyCode: 'INR',
          createdAt: now,
          updatedAt: now,
        ),
      );
      await accountRepo.save(
        Account(
          id: uuid.v4(),
          name: 'Cash',
          type: AccountType.cash,
          openingBalanceMinor: 50000,
          currencyCode: 'INR',
          openingDate: now,
        ),
      );
      await ledgerRepo.save(
        Ledger(
          id: uuid.v4(),
          name: 'Food',
          type: LedgerType.expense,
          icon: 'restaurant',
          color: 0xFFDC2626,
          createdAt: now,
          updatedAt: now,
        ),
      );
    });

    List<dynamic> overrides() => [
      storageServiceProvider.overrideWithValue(storage),
      financeBookRepositoryProvider.overrideWithValue(
        JsonFinanceBookRepository(storage),
      ),
      ledgerRepositoryProvider.overrideWithValue(JsonLedgerRepository(storage)),
      accountRepositoryProvider.overrideWithValue(
        JsonAccountRepository(storage),
      ),
      transactionRepositoryProvider.overrideWithValue(txRepo),
      budgetRepositoryProvider.overrideWithValue(JsonBudgetRepository(storage)),
      contactRepositoryProvider.overrideWithValue(contactRepo),
      recurringRuleRepositoryProvider.overrideWithValue(
        JsonRecurringRuleRepository(storage),
      ),
      accountingEntryRepositoryProvider.overrideWithValue(
        JsonAccountingEntryRepository(storage),
      ),
      appSettingsRepositoryProvider.overrideWithValue(
        JsonAppSettingsRepository(storage),
      ),
      phoneContactPickerServiceProvider.overrideWithValue(
        PhoneContactPickerService(adapter: phoneAdapter),
      ),
    ];

    testWidgets(
      'opens QuickEntrySheet full-screen, picks a phone contact, and maps it to the expense',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: overrides().cast(),
            child: MaterialApp(
              theme: AppTheme.light,
              home: Builder(
                builder: (ctx) => Scaffold(
                  body: Center(
                    child: ElevatedButton(
                      onPressed: () => QuickEntrySheet.show(ctx),
                      child: const Text('Open Add'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Open Add'));
        await tester.pumpAndSettle();

        // Opened full-screen (Scaffold + QuickEntrySheet) with Person chip visible
        expect(find.byType(QuickEntrySheet), findsOneWidget);
        expect(find.text('Person'), findsOneWidget);

        // Enter amount 250 and select Food ledger
        await tester.tap(find.text('Food'));
        await tester.tap(find.text('2'));
        await tester.tap(find.text('5'));
        await tester.tap(find.text('0'));
        await tester.pumpAndSettle();

        // Pick from Phone Contacts in 1 tap
        await tester.ensureVisible(find.text('Person'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Person'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Pick from Phone Contacts'));
        await tester.pumpAndSettle();

        expect(find.text('Rohan Sharma'), findsOneWidget);

        // Save transaction
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        final contacts = await contactRepo.getAll();
        expect(contacts.length, 1);
        expect(contacts.first.name, 'Rohan Sharma');
        expect(contacts.first.phone, '+91 98765 43210');
        expect(contacts.first.type, ContactType.person);

        final txs = await txRepo.getAll();
        expect(txs.length, 1);
        expect(txs.first.amountMinor, 25000);
        expect(txs.first.contactId, contacts.first.id);
      },
    );

    testWidgets('ContactFormSheet imports phone contact fields into the form', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides().cast(),
          child: MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(
              body: SingleChildScrollView(child: ContactFormSheet()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Import from Phone Contacts'));
      await tester.pumpAndSettle();

      expect(find.text('Rohan Sharma'), findsOneWidget);
      expect(find.text('+91 98765 43210'), findsOneWidget);
      expect(find.text('rohan@example.com'), findsOneWidget);
    });
  });
}
