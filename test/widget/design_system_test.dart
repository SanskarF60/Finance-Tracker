import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:my_expense_book/app/theme/app_theme.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/app/theme/theme_provider.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/features/settings/presentation/component_showcase_screen.dart';

Widget _wrapWithTheme({
  required Widget child,
  ThemeData? theme,
  Size surfaceSize = const Size(390, 844),
  TextScaler textScaler = TextScaler.noScaling,
}) {
  return ProviderScope(
    child: MaterialApp(
      theme: theme ?? AppTheme.light,
      home: MediaQuery(
        data: MediaQueryData(size: surfaceSize, textScaler: textScaler),
        child: Scaffold(body: child),
      ),
    ),
  );
}

void main() {
  group('Theme & Tokens', () {
    testWidgets('ThemeModeNotifier defaults to system and switches modes', (
      tester,
    ) async {
      late WidgetRef capturedRef;
      await tester.pumpWidget(
        ProviderScope(
          child: Consumer(
            builder: (context, ref, _) {
              capturedRef = ref;
              final mode = ref.watch(themeModeProvider);
              return MaterialApp(
                themeMode: mode,
                theme: AppTheme.light,
                darkTheme: AppTheme.dark,
                home: Text('Mode: ${mode.name}'),
              );
            },
          ),
        ),
      );

      expect(find.text('Mode: system'), findsOneWidget);

      capturedRef.read(themeModeProvider.notifier).setThemeMode(ThemeMode.dark);
      await tester.pumpAndSettle();
      expect(find.text('Mode: dark'), findsOneWidget);

      capturedRef
          .read(themeModeProvider.notifier)
          .setThemeMode(ThemeMode.light);
      await tester.pumpAndSettle();
      expect(find.text('Mode: light'), findsOneWidget);
    });
  });

  group('Reusable Components', () {
    testWidgets(
      'AppPrimaryButton and AppSecondaryButton handle taps & loading',
      (tester) async {
        var primaryTapped = false;
        var secondaryTapped = false;

        await tester.pumpWidget(
          _wrapWithTheme(
            child: Column(
              children: [
                AppPrimaryButton(
                  label: 'Save',
                  onPressed: () => primaryTapped = true,
                ),
                AppSecondaryButton(
                  label: 'Cancel',
                  onPressed: () => secondaryTapped = true,
                ),
                const AppPrimaryButton(
                  label: 'Loading',
                  isLoading: true,
                  onPressed: null,
                ),
              ],
            ),
          ),
        );

        await tester.tap(find.text('Save'));
        await tester.tap(find.text('Cancel'));
        expect(primaryTapped, isTrue);
        expect(secondaryTapped, isTrue);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
      },
    );

    testWidgets('AmountDisplay formats integer minor units with signs', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrapWithTheme(
          child: const Column(
            children: [
              AmountDisplay(
                minorUnits: 123456,
                tone: AmountTone.income,
                showSign: true,
              ),
              AmountDisplay(
                minorUnits: 4999,
                tone: AmountTone.expense,
                showSign: true,
              ),
              AmountDisplay(minorUnits: 50000, tone: AmountTone.transfer),
            ],
          ),
        ),
      );

      expect(find.text(r'+$1,234.56'), findsOneWidget);
      expect(find.text(r'-$49.99'), findsOneWidget);
      expect(find.text(r'$500.00'), findsOneWidget);
    });

    testWidgets(
      'BudgetProgressBar shows red indicator and actual % when overspent without overflowing',
      (tester) async {
        await tester.pumpWidget(
          _wrapWithTheme(
            theme: AppTheme.light,
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: BudgetProgressBar(
                label: 'Travel',
                spentMinor: 67500,
                limitMinor: 50000,
              ),
            ),
          ),
        );

        expect(find.text('Travel'), findsOneWidget);
        expect(find.text('135%'), findsOneWidget);

        final fractionBox = tester.widget<FractionallySizedBox>(
          find.byType(FractionallySizedBox),
        );
        expect(fractionBox.widthFactor, 1.0);

        final fillContainer = tester.widget<Container>(
          find.descendant(
            of: find.byType(FractionallySizedBox),
            matching: find.byType(Container),
          ),
        );
        final decoration = fillContainer.decoration! as BoxDecoration;
        expect(decoration.color, AppSemanticColors.light.expense);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('AppConfirmationDialog and AppBottomSheet open and close', (
      tester,
    ) async {
      bool? confirmed;

      await tester.pumpWidget(
        _wrapWithTheme(
          child: Builder(
            builder: (context) => Column(
              children: [
                AppPrimaryButton(
                  label: 'Show Dialog',
                  onPressed: () async {
                    confirmed = await AppConfirmationDialog.show(
                      context,
                      title: 'Confirm Delete',
                      message: 'Delete this item?',
                      confirmLabel: 'Delete',
                      isDestructive: true,
                    );
                  },
                ),
                AppSecondaryButton(
                  label: 'Show Sheet',
                  onPressed: () {
                    AppBottomSheet.show<void>(
                      context,
                      title: 'Entry Sheet',
                      child: const Text('Sheet Body'),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      );

      await tester.tap(find.text('Show Dialog'));
      await tester.pumpAndSettle();
      expect(find.text('Confirm Delete'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(confirmed, isTrue);

      await tester.tap(find.text('Show Sheet'));
      await tester.pumpAndSettle();
      expect(find.text('Entry Sheet'), findsOneWidget);
      expect(find.text('Sheet Body'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Entry Sheet'), findsNothing);
    });

    testWidgets('Empty, Error, Ledger, Transaction, and Form widgets render', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrapWithTheme(
          child: SingleChildScrollView(
            child: Column(
              children: [
                const FinancialSummaryCard(
                  title: 'Net Worth',
                  minorUnits: 900000,
                ),
                const LedgerListTile(
                  name: 'Sub-ledger',
                  minorUnits: 12000,
                  depth: 1,
                ),
                const TransactionListTile(
                  title: 'Lunch',
                  minorUnits: 1550,
                  kind: TransactionKind.expense,
                ),
                const AppTextField(label: 'Memo'),
                AppSelectorField(
                  label: 'Category',
                  valueText: 'Food',
                  onTap: () {},
                ),
                const AppSkeletonListTile(),
                const AppEmptyState(title: 'Empty'),
                const AppErrorState(title: 'Error', message: 'Failed'),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Net Worth'), findsOneWidget);
      expect(find.text('Sub-ledger'), findsOneWidget);
      expect(find.text('Lunch'), findsOneWidget);
      expect(find.text('Food'), findsOneWidget);
      expect(find.text('Empty'), findsOneWidget);
      expect(find.text('Error'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Responsive & Accessibility Matrix', () {
    final configs = [
      (
        name: 'Small screen light theme',
        size: const Size(320, 568),
        theme: AppTheme.light,
        scaler: TextScaler.noScaling,
      ),
      (
        name: 'Large screen dark theme',
        size: const Size(844, 1200),
        theme: AppTheme.dark,
        scaler: TextScaler.noScaling,
      ),
      (
        name: 'Large accessibility text light theme',
        size: const Size(360, 740),
        theme: AppTheme.light,
        scaler: const TextScaler.linear(2.0),
      ),
      (
        name: 'Large accessibility text dark theme',
        size: const Size(360, 740),
        theme: AppTheme.dark,
        scaler: const TextScaler.linear(2.0),
      ),
    ];

    for (final config in configs) {
      testWidgets('ComponentShowcaseScreen renders cleanly on ${config.name}', (
        tester,
      ) async {
        tester.view.physicalSize = config.size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: config.theme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: config.scaler),
                child: child!,
              ),
              home: const ComponentShowcaseScreen(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.text('Component Showcase (Dev)'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
