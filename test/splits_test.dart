import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/csv_transfer.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/monthly_report.dart';
import 'package:mybudget/period.dart';
import 'package:mybudget/reports.dart';
import 'package:mybudget/splits.dart';
import 'package:mybudget/wallet_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/navigation.dart';

const account = Account('Chequing', 'CAD', 0, Icons.abc, manualId: 'a');
Entry entry(String id, int cents, [Kind kind = Kind.expense]) =>
    Entry(id, account, DateTime(2026, 12, 3), 'Costco', cents, kind);

void main() {
  const split = Classification(
    Kind.expense,
    'Groceries',
    splits: [
      (category: 'Household', cents: 3000),
      (category: null, cents: 500),
    ],
  );

  test('each category counts its part and the total stays whole', () {
    MonthlyReport report({Set<String> only = const {}}) => MonthlyReport(
      [entry('a', 10000), entry('b', 4000, Kind.refund)],
      period: Period.all,
      currency: 'CAD',
      excluded: const {},
      only: only,
      classify: (e) => e.id == 'a'
          ? split
          : const Classification(
              Kind.refund,
              'Groceries',
              splits: [(category: 'Household', cents: 1000)],
            ),
    );
    expect(report().spending, 6000);
    expect(Map.fromEntries(report().categories), {
      'Groceries': 3500,
      'Household': 2000,
      'Uncategorized': 500,
    });
    expect(report().total(const ReportLine.category('Household')), 2000);
    expect(report(only: {'Household'}).spending, 2000);
    expect(report(only: {'Household'}).categories.single.value, 2000);
  });

  test('splits that exceed the amount are ignored', () {
    expect(MonthlyReport.parts(entry('a', 3500), split), [
      (category: 'Groceries', cents: 3500),
    ]);
  });

  test('search, filters and CSV know the parts', () {
    final costco = entry('a', 10000);
    expect(matchesQuery('household', costco, split, const []), isTrue);
    expect(
      const ReportFilter(categories: {'Household'})
          .matches(costco, split, const []),
      isTrue,
    );
    final csv = exportCsv([costco], (_) => split, (_) => const []);
    expect(
      parseCsv(csv).single['splits'],
      'Household 30.00;Uncategorized 5.00',
    );
  });

  test('typed splits need a category, an amount and something left', () {
    String? problem(List<SplitDraft> drafts) =>
        readSplits(drafts, 1000, 'CAD').problem;
    expect(readSplits([SplitDraft('A', '9.99')], 1000, 'CAD').splits, [
      (category: 'A', cents: 999),
    ]);
    expect(
      readSplits([SplitDraft('A', '9.99/3')], 1000, 'CAD').splits.single.cents,
      333,
    );
    expect(problem([]), isNull);
    expect(problem([SplitDraft(null, '1')]), isNotNull);
    expect(problem([SplitDraft('A', '')]), isNotNull);
    expect(problem([SplitDraft('A', '-1')]), isNotNull);
    expect(problem([SplitDraft('A', '10')]), isNotNull);
  });

  group('app', () {
    late SharedPreferences preferences;
    late BudgetDb db;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      preferences = await SharedPreferences.getInstance();
      db = BudgetDb.memory(preferences);
    });
    tearDown(() => db.database.close());

    Future<void> tap(WidgetTester tester, Finder target) async {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    Future<dynamic> open(WidgetTester tester) async {
      await tester.pumpWidget(MyBudget(preferences: preferences, database: db));
      await tester.pumpAndSettle();
      await openTransactions(tester);
      return tester.state(find.byType(Wallet));
    }

    /// Adds a split in the open editor.
    Future<void> addSplit(WidgetTester tester, String name, String sum) async {
      await tap(tester, find.text('Split across categories'));
      await tap(
        tester,
        find.widgetWithText(DropdownButtonFormField<String>, 'Split category'),
      );
      await tester.tap(find.text(name).last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Split amount'),
        sum,
      );
      await tester.pumpAndSettle();
    }

    testWidgets('a tracked transaction can be split and follows its category', (
      tester,
    ) async {
      final bank = db.addManualAccount(
        name: 'Chequing',
        currency: 'CAD',
        type: AccountType.chequing,
        color: 0xff13b886,
        icon: 'bank',
        balance: 0,
        today: today,
      );
      final [main, other, ...] = db.categories;
      final id = db.saveManual(
        account: bank,
        date: today,
        name: 'Costco',
        cents: 8000,
        kind: Kind.expense,
        category: main,
      );
      final state = await open(tester);
      await tap(tester, find.text('Costco'));
      await addSplit(tester, other, '80');
      await tap(tester, find.text('Save transaction'));
      expect(find.textContaining('must add up to less'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Split amount'),
        '30',
      );
      await tester.pumpAndSettle();
      expect(find.text('\$50.00 stays in $main.'), findsOneWidget);
      await tap(tester, find.text('Save transaction'));
      expect(db.splits[id], [(category: other, cents: 3000)]);
      expect(find.text('$main + $other'), findsOneWidget);

      state.navigate(Screen.transactions, line: ReportLine.category(other));
      await tester.pumpAndSettle();
      expect(find.text(r'of $80.00'), findsOneWidget);
      expect(find.text(r'-$30.00', findRichText: true), findsWidgets);

      db.renameCategoryEverywhere(other, 'Home');
      expect(db.splits[id]!.single.category, 'Home');
      db.renameCategoryEverywhere('Home', null);
      expect(db.splits[id]!.single.category, isNull);
      db.deleteManual(id);
      expect(db.splits, isEmpty);
    });

    testWidgets('an imported transaction can be split', (tester) async {
      final [main, other, ...] = db.categories;
      db.saveSnapshot({
        'accounts': [
          {
            'id': '1',
            'conn_id': 'demo',
            'name': 'Everyday chequing',
            'currency': 'CAD',
            'balance': '12.00',
            'transactions': [
              {
                'id': 't',
                'posted': now.millisecondsSinceEpoch ~/ 1000,
                'amount': '-80.00',
                'description': 'Costco',
              },
            ],
          },
        ],
      });
      final state = await open(tester);
      await tap(tester, find.text('Costco'));
      await tap(
        tester,
        find.widgetWithText(DropdownButtonFormField<String>, 'Category'),
      );
      await tester.tap(find.text(main).last);
      await tester.pumpAndSettle();
      await addSplit(tester, other, '30');
      await tap(tester, find.text('Save transaction'));
      expect(db.splits.values.single, [(category: other, cents: 3000)]);
      expect(Map.fromEntries(state.monthReport.categories), {
        main: 5000,
        other: 3000,
      });
    });
  });
}
