import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/account_settings_page.dart';
import 'package:mybudget/accounts_page.dart';
import 'package:mybudget/settings_page.dart';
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
  String? syncStatus,
  VoidCallback? onOpenSettings,
}) => AccountsPage(
  accounts: accounts,
  hiddenCount: hiddenCount,
  onOpenAccount: onOpen ?? (_) {},
  syncStatus: syncStatus,
  onOpenSettings: onOpenSettings,
);

BankConnectionCard connectionCard({
  bool connected = false,
  int importedAccounts = 0,
  DateTime? lastImport,
  String? warning,
  bool syncing = false,
  DateTime? lastSync,
  String? message,
  VoidCallback? onConnect,
}) => BankConnectionCard(
  connected: connected,
  importedAccounts: importedAccounts,
  lastImport: lastImport,
  warning: warning,
  syncing: syncing,
  lastSync: lastSync,
  message: message,
  onConnect: onConnect ?? () {},
  onRefresh: () {},
  onReplaceToken: () {},
  onDisconnect: () {},
  onToggleSample: () {},
);

void main() {
  test('balances are summed per currency, never combined', () {
    expect(balancesByCurrency(demo), {'CAD': 359361, 'USD': 68000});
  });

  testWidgets('shows separate CAD and USD totals for shown accounts', (
    tester,
  ) async {
    await tester.pumpWidget(host(page()));
    expect(find.text(cad.format(3593.61)), findsOneWidget);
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
    expect(find.text('Demo Bank · CAD'), findsOneWidget);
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

  testWidgets('unconnected offers Connect and hides bank-only controls', (
    tester,
  ) async {
    var connects = 0;
    await tester.pumpWidget(host(connectionCard(onConnect: () => connects++)));
    expect(
      find.text('Connect for read-only bank balances and transactions.'),
      findsOneWidget,
    );
    expect(find.text('Refresh'), findsNothing);
    expect(find.text('Show bank data'), findsNothing);
    await tester.tap(find.text('Connect bank'));
    expect(connects, 1);
  });

  testWidgets('syncing disables connection actions', (tester) async {
    await tester.pumpWidget(
      host(connectionCard(connected: true, syncing: true)),
    );
    expect(find.text('Checking SimpleFin…'), findsOneWidget);
    final refresh = tester.widget<ButtonStyleButton>(
      find.ancestor(
        of: find.text('Refresh'),
        matching: find.bySubtype<ButtonStyleButton>(),
      ),
    );
    expect(refresh.onPressed, isNull);
  });

  testWidgets('partial import shows accounts imported, not a stalled sync', (
    tester,
  ) async {
    // Mirrors the reported screenshot: nine accounts, no complete sync yet.
    await tester.pumpWidget(
      host(
        connectionCard(
          connected: true,
          importedAccounts: 9,
          lastImport: DateTime(2026, 12, 19, 9, 30),
          warning: 'Some transactions are missing for 2 accounts.',
        ),
      ),
    );
    expect(
      find.text('9 accounts imported · some data missing'),
      findsOneWidget,
    );
    expect(find.textContaining('Data received Dec 19, 2026'), findsOneWidget);
    expect(find.text('No complete sync yet'), findsOneWidget);
    expect(
      find.text('Some transactions are missing for 2 accounts.'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.warning_amber), findsOneWidget);
    expect(find.textContaining('Waiting'), findsNothing);
    expect(find.text('Refresh'), findsOneWidget);
  });

  testWidgets('partial import keeps the earlier complete sync time', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        connectionCard(
          connected: true,
          importedAccounts: 1,
          lastSync: DateTime(2026, 12, 18, 15),
          lastImport: DateTime(2026, 12, 19, 9, 30),
          warning: 'Some transactions are missing for 1 account.',
          message: 'SimpleFin has limited requests. Try again later.',
        ),
      ),
    );
    expect(find.text('1 account imported · some data missing'), findsOneWidget);
    expect(
      find.textContaining('Last complete sync Dec 18, 2026'),
      findsOneWidget,
    );
    expect(
      find.text('SimpleFin has limited requests. Try again later.'),
      findsOneWidget,
    );
  });

  testWidgets('complete import shows count and time', (tester) async {
    final time = DateTime(2026, 12, 19, 9, 30);
    await tester.pumpWidget(
      host(
        connectionCard(
          connected: true,
          importedAccounts: 3,
          lastSync: time,
          lastImport: time,
        ),
      ),
    );
    expect(find.text('3 accounts imported'), findsOneWidget);
    expect(find.textContaining('Data received Dec 19, 2026'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
  });

  testWidgets('connected with nothing imported waits for the first import', (
    tester,
  ) async {
    await tester.pumpWidget(host(connectionCard(connected: true)));
    expect(find.text('Waiting for the first import.'), findsOneWidget);
  });

  testWidgets('disconnected keeps cached accounts and data switch', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        connectionCard(
          importedAccounts: 3,
          warning: 'Some transactions are missing for 1 account.',
          message: 'Couldn’t update bank data. Try again.',
        ),
      ),
    );
    expect(
      find.text(
        'Disconnected. Saved bank data stays on this phone; refreshing is off.',
      ),
      findsOneWidget,
    );
    expect(find.text('Couldn’t update bank data. Try again.'), findsOneWidget);
    expect(
      find.text('Some transactions are missing for 1 account.'),
      findsOneWidget,
    );
    expect(find.text('Connect bank'), findsOneWidget);
    expect(find.text('Show sample data'), findsOneWidget);
  });

  testWidgets('no bank store hides the sync line', (tester) async {
    await tester.pumpWidget(host(page()));
    expect(find.text('Bank sync'), findsNothing);
    expect(find.text('Demo chequing'), findsOneWidget);
  });

  testWidgets('sync line opens Settings', (tester) async {
    var opened = 0;
    await tester.pumpWidget(
      host(page(syncStatus: 'Updated now', onOpenSettings: () => opened++)),
    );
    await tester.tap(find.text('Bank sync'));
    expect(opened, 1);
  });

  testWidgets('large text and reduced motion lay out cleanly', (tester) async {
    // Phone-sized surface (360x740 dp), not the 800x600 test default.
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      host(
        connectionCard(connected: true, syncing: true),
        textScale: 2,
        still: true,
      ),
    );
    await tester.pumpWidget(
      host(connectionCard(connected: true), textScale: 2, still: true),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    final switchers = tester.widgetList<AnimatedSwitcher>(
      find.byType(AnimatedSwitcher),
    );
    expect(switchers, isNotEmpty);
    expect(switchers.every((s) => s.duration == Duration.zero), isTrue);
  });
}
