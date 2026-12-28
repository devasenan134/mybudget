import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/account_settings_page.dart';
import 'package:mybudget/accounts_page.dart';
import 'package:mybudget/bank_alerts.dart';
import 'package:mybudget/wallet_models.dart';

// Demo data only; no real institutions or credentials.
const chequing = Account(
  'Demo chequing',
  'CAD',
  423580,
  Icons.account_balance_outlined,
  bankId: 'demo-1',
  institution: 'Demo Bank',
);
const card = Account('Demo card', 'CAD', -64219, Icons.credit_card_outlined);
const savings = Account('Demo savings', 'USD', 68000, Icons.savings_outlined);
const demo = [chequing, card, savings];

final cad = NumberFormat.simpleCurrency(name: 'CAD');
final usd = NumberFormat.simpleCurrency(name: 'USD');

Widget host(Widget page, {double textScale = 1, bool still = false}) =>
    MaterialApp(
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: still,
          ),
          child: Scaffold(body: ListView(children: [page])),
        ),
      ),
    );

AccountsPage page({
  List<Account> accounts = demo,
  int hiddenCount = 0,
  ValueChanged<Account>? onOpen,
  VoidCallback? onOpenTransactions,
}) => AccountsPage(
  accounts: accounts,
  hiddenCount: hiddenCount,
  onOpenAccount: onOpen ?? (_) {},
  onOpenTransactions: onOpenTransactions,
);

void main() {
  test('balances are summed per currency, never combined', () {
    expect(balancesByCurrency(demo), {'CAD': 359361, 'USD': 68000});
  });

  testWidgets('shows separate CAD and USD totals for shown accounts', (
    tester,
  ) async {
    await tester.pumpWidget(host(page()));
    // The archived account counts at its last imported balance.
    expect(find.text(cad.format(3593.61)), findsOneWidget);
    expect(find.text('Includes last imported balances.'), findsOneWidget);
    expect(find.text(usd.format(680)), findsWidgets);
    expect(find.text('CAD · 2 accounts'), findsOneWidget);
    expect(find.text('USD · 1 account'), findsOneWidget);
  });

  testWidgets('hidden accounts are counted, not shown', (tester) async {
    var managed = 0;
    await tester.pumpWidget(
      host(
        AccountsPage(
          accounts: const [chequing, savings],
          hiddenCount: 1,
          onOpenAccount: (_) {},
          onManageAccounts: () => managed++,
        ),
      ),
    );
    expect(find.text('Demo card'), findsNothing);
    expect(find.byType(SwitchListTile), findsNothing);
    await tester.tap(find.text('1 hidden account · Manage accounts'));
    expect(managed, 1);
  });

  testWidgets('tapping a card opens that account', (tester) async {
    Account? opened;
    await tester.pumpWidget(host(page(onOpen: (a) => opened = a)));
    await tester.tap(find.text('Demo chequing'));
    expect(opened, same(chequing));
    expect(
      find.text('Demo Bank · CAD · Last imported balance'),
      findsOneWidget,
    );
  });

  testWidgets('settings switch reports the account and choice', (tester) async {
    (Account, bool)? change;
    await tester.pumpWidget(
      host(
        AccountSettingsPage(
          accounts: demo,
          hiddenKeys: const {'Demo savings'},
          onShow: (a, v) => change = (a, v),
          onEdit: (_) {},
        ),
      ),
    );
    final savingsCard = find.ancestor(
      of: find.text('Demo savings'),
      matching: find.byType(Card),
    );
    final toggle = find.descendant(
      of: savingsCard,
      matching: find.byType(SwitchListTile),
    );
    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
    expect(
      find.descendant(
        of: savingsCard,
        matching: find.text('Hidden everywhere'),
      ),
      findsOneWidget,
    );
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    expect(change, (savings, true));
  });

  testWidgets('archived-only accounts still open transactions', (tester) async {
    var opened = 0;
    await tester.pumpWidget(
      host(
        page(accounts: const [chequing], onOpenTransactions: () => opened++),
      ),
    );
    await tester.tap(find.text('Total balance'));
    expect(opened, 1);
  });

  testWidgets('the total balance opens transactions', (tester) async {
    var opened = 0;
    await tester.pumpWidget(host(page(onOpenTransactions: () => opened++)));
    await tester.tap(find.text('Total balance'));
    expect(opened, 1);
    expect(find.text('Bank alerts'), findsNothing);
  });

  testWidgets('large text and reduced motion lay out cleanly', (tester) async {
    // Phone-sized surface (360x740 dp), not the 800x600 test default.
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      host(
        BankAlertsCard(
          status: (
            allowed: false,
            notify: false,
            apps: {'com.bmo.mobile'},
            smsSender: '',
            alerts: [],
          ),
          error: null,
          onAccess: () {},
          onAppInfo: () {},
          onSources: () {},
          onRefresh: () {},
          onReview: (_) {},
          onDismiss: (_) {},
        ),
        textScale: 2,
        still: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
