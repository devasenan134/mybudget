import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:http/http.dart' as http;
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:url_launcher/url_launcher.dart';

import 'accounts_page.dart';
import 'app_updates.dart';
import 'app_updates_page.dart';
import 'bank_data.dart';
import 'bank_store.dart';
import 'monthly_report.dart';
import 'overview_widgets.dart';
import 'settings_page.dart';
import 'simplefin.dart';
import 'wallet_models.dart';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

const ink = Color(0xff192f28);
const paper = Color(0xfff8f7f2);
const green = Color(0xff275c48);

enum Screen { overview, transactions, accounts, settings }

const accounts = [
  Account('Everyday chequing', 'CAD', 423580, Icons.account_balance_outlined),
  Account('Rewards credit card', 'CAD', -64219, Icons.credit_card_outlined),
  Account('Travel savings', 'USD', 68000, Icons.savings_outlined),
];
const defaultCategories = [
  'Groceries',
  'Dining',
  'Transport',
  'Housing',
  'Bills',
  'Shopping',
];

List<Entry> sampleEntries(DateTime month) {
  final rows = <Entry>[];
  final today = DateTime.now();
  for (var offset = 0; offset < 3; offset++) {
    final date = DateTime(month.year, month.month - offset);
    final firstRow = rows.length;
    void add(
      int day,
      int account,
      String name,
      int cents,
      Kind kind, {
      String? category,
      bool pending = false,
      Kind? suggestion,
      bool outgoingTransfer = false,
    }) {
      final posted = DateTime(
        date.year,
        date.month,
        offset == 0 ? day.clamp(1, today.day) : day,
      );
      rows.add(
        Entry(
          '${date.year}-${date.month}-${rows.length - firstRow}',
          accounts[account],
          posted,
          name,
          cents,
          kind,
          category: category,
          pending: pending,
          suggestion: suggestion,
          outgoingTransfer: outgoingTransfer,
        ),
      );
    }

    add(1, 0, 'Monthly rent', 145000, Kind.expense, category: 'Housing');
    add(3, 1, 'Fresh Market', 8624, Kind.expense, category: 'Groceries');
    add(5, 0, 'City Transit', 15600, Kind.expense, category: 'Transport');
    add(7, 0, 'Northline Payroll', 238500, Kind.income);
    add(9, 1, 'Juniper Coffee', 1875, Kind.expense, category: 'Dining');
    add(11, 1, 'Fresh Market', 10428, Kind.expense);
    add(12, 0, 'Internet service', 6900, Kind.expense, category: 'Bills');
    add(
      13,
      0,
      'Credit card payment',
      30000,
      Kind.transfer,
      outgoingTransfer: true,
    );
    add(13, 1, 'Payment received', 30000, Kind.transfer);
    add(15, 1, 'Studio Supply', 12400, Kind.expense, category: 'Shopping');
    add(
      17,
      1,
      'Studio Supply return',
      3900,
      Kind.inflow,
      suggestion: Kind.refund,
      category: 'Shopping',
    );
    add(
      19,
      0,
      'Online transfer',
      12500,
      Kind.expense,
      suggestion: Kind.transfer,
    );
    add(20, 0, 'Electronic deposit', 8500, Kind.inflow);
    add(
      22,
      1,
      'Linden Kitchen',
      6450,
      Kind.expense,
      category: 'Dining',
      pending: true,
    );
    add(7, 2, 'Freelance deposit', 22500, Kind.income);
    add(9, 2, 'Airport café', 1865, Kind.expense, category: 'Dining');
  }
  return rows.reversed.toList()..sort((a, b) => b.date.compareTo(a.date));
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = await SharedPreferences.getInstance();
  tz_data.initializeTimeZones();
  var zone = preferences.getString('reportingTimeZone');
  if (zone == null) {
    try {
      zone = (await FlutterTimezone.getLocalTimezone()).identifier;
      tz.getLocation(zone);
    } on Exception {
      zone = 'UTC';
    }
    await preferences.setString('reportingTimeZone', zone);
  }
  final client = http.Client();
  // Releases are public now; drop any token an earlier build saved.
  unawaited(
    const FlutterSecureStorage()
        .delete(key: legacyUpdateTokenKey)
        .catchError((Object _) {}),
  );
  runApp(
    MyBudget(
      preferences: preferences,
      bankStore: BankStore(
        preferences,
        SimpleFin(client),
        const FlutterSecureStorage(),
      ),
      updates: UpdateChecker(UpdateClient(client), preferences),
      reportingZone: tz.getLocation(zone),
    ),
  );
}

class MyBudget extends StatelessWidget {
  const MyBudget({
    super.key,
    required this.preferences,
    this.bankStore,
    this.reportingZone,
    this.updates,
  });
  final BankStore? bankStore;
  final tz.Location? reportingZone;
  final UpdateChecker? updates;
  final SharedPreferences preferences;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MyBudget',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: green, surface: paper),
        scaffoldBackgroundColor: paper,
        useMaterial3: true,
      ),
      home: Wallet(
        preferences: preferences,
        bankStore: bankStore,
        reportingZone: reportingZone,
        updates: updates,
      ),
    );
  }
}

class Wallet extends StatefulWidget {
  const Wallet({
    super.key,
    required this.preferences,
    this.bankStore,
    this.reportingZone,
    this.updates,
  });
  final BankStore? bankStore;
  final tz.Location? reportingZone;
  final UpdateChecker? updates;
  final SharedPreferences preferences;

  @override
  State<Wallet> createState() => _WalletState();
}

class _WalletState extends State<Wallet> with WidgetsBindingObserver {
  DateTime get reportingNow => widget.reportingZone == null
      ? DateTime.now()
      : tz.TZDateTime.now(widget.reportingZone!);
  DateTime get currentMonth {
    final now = reportingNow;
    return DateTime(now.year, now.month);
  }

  late DateTime month = currentMonth;
  late final List<Entry> sample = sampleEntries(currentMonth);
  BankData bank = const BankData([], []);
  Uri? access;
  DateTime? lastSync;
  // Last time SimpleFin returned data, complete or not.
  DateTime? lastImport;
  // Problems with the saved import (persisted). [bankMessage] is the latest
  // attempt's error and clears on the next attempt.
  String? importWarning;
  String? bankMessage;
  bool syncing = false;
  bool sampleMode = true;
  bool loadingConnection = true;

  List<Account> get activeAccounts => sampleMode ? accounts : bank.accounts;
  List<Entry> get entries => sampleMode ? sample : bank.entries;
  List<String> get currencies =>
      {for (final account in activeAccounts) account.currency}.toList()..sort();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(loadBank());
    WidgetsBinding.instance.addPostFrameCallback((_) => checkForUpdate());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(syncBank(automatic: true));
    }
  }

  Future<void> checkForUpdate() async {
    final updates = widget.updates;
    if (updates == null || defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    final update = await updates.checkOnStart(DateTime.now());
    if (update != null && mounted) {
      await showUpdatePrompt(context, update, updates);
    }
  }

  Future<void> loadBank() async {
    final store = widget.bankStore;
    if (store == null) return;
    try {
      final snapshot = store.readSnapshot();
      final data = readBankData(snapshot, widget.reportingZone);
      final credential = await store.access();
      if (!mounted) return;
      setState(() {
        bank = data;
        lastSync = DateTime.tryParse(snapshot['lastSync'] as String? ?? '');
        lastImport = DateTime.tryParse(snapshot['lastImport'] as String? ?? '');
        importWarning = snapshot['warning'] as String?;
        access = credential;
        if (credential != null || data.accounts.isNotEmpty) setWorkspace(false);
      });
    } on Exception {
      if (mounted) {
        setState(
          () => bankMessage = 'Couldn’t open the saved SimpleFin connection.',
        );
      }
    } finally {
      if (mounted) setState(() => loadingConnection = false);
    }
    await syncBank(automatic: true);
  }

  void setWorkspace(bool sampleData) {
    sampleMode = sampleData;
    accountFilter = null;
    reportLine = null;
    reviewOnly = false;
    month = currentMonth;
    if (currencies.isNotEmpty && !currencies.contains(currency)) {
      currency = currencies.first;
    }
  }

  Future<void> syncBank({bool automatic = false, String? token}) async {
    final store = widget.bankStore;
    if (store == null || syncing || (access == null && token == null)) return;
    final now = DateTime.now().toUtc();
    final lastAttempt = store.lastAttempt;
    if (token == null && lastAttempt != null) {
      final cooldown = automatic
          ? const Duration(hours: 12)
          : const Duration(minutes: 5);
      if (now.difference(lastAttempt) < cooldown) {
        if (!automatic && mounted) {
          showBankNotice(
            'SimpleFin was checked recently. Try again in a few minutes.',
          );
        }
        return;
      }
    }
    setState(() {
      syncing = true;
      bankMessage = null;
    });
    try {
      if (token != null) {
        final credential = await store.connect(token);
        if (!mounted) return;
        setState(() {
          access = credential;
          setWorkspace(false);
        });
      }
      await store.recordAttempt(now);
      final previous = store.readSnapshot();
      final result = await store.bridge.fetch(access!, now);
      final snapshot = <String, dynamic>{
        'accounts': mergeBankAccounts(
          ((previous['accounts'] as List?) ?? const [])
              .cast<Map<String, dynamic>>(),
          result,
        ),
        'lastSync': result.warning == null
            ? now.toIso8601String()
            : previous['lastSync'],
        'lastImport': now.toIso8601String(),
        'warning': result.warning,
      };
      final updated = readBankData(snapshot, widget.reportingZone);
      await store.saveSnapshot(snapshot);
      if (!mounted) return;
      setState(() {
        bank = updated;
        lastSync = DateTime.tryParse(snapshot['lastSync'] as String? ?? '');
        lastImport = now;
        importWarning = result.warning;
        if (!sampleMode &&
            currencies.isNotEmpty &&
            !currencies.contains(currency)) {
          currency = currencies.first;
        }
      });
    } on BridgeException catch (issue) {
      if (mounted) setState(() => bankMessage = issue.message);
    } on Exception {
      if (mounted) {
        setState(() => bankMessage = 'Couldn’t update bank data. Try again.');
      }
    } on TypeError {
      if (mounted) {
        setState(
          () => bankMessage = 'SimpleFin returned unexpected bank data.',
        );
      }
    } finally {
      if (mounted) setState(() => syncing = false);
    }
  }

  void showBankNotice(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> connectBank() async {
    if (syncing || loadingConnection) return;
    String token = '';
    final selected = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Connect with SimpleFin'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Link your institution in SimpleFin Bridge, then paste the setup token here.',
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.open_in_new),
              label: const Text('Open SimpleFin Bridge'),
              onPressed: () async {
                if (!await launchUrl(
                      Uri.parse(bridgeSetupUrl),
                      mode: LaunchMode.externalApplication,
                    ) &&
                    mounted) {
                  showBankNotice('Could not open SimpleFin Bridge.');
                }
              },
            ),
            TextField(
              decoration: const InputDecoration(labelText: 'Setup token'),
              obscureText: true,
              enableSuggestions: false,
              enableIMEPersonalizedLearning: false,
              autocorrect: false,
              onChanged: (value) => token = value,
              onSubmitted: (value) {
                if (value.trim().isNotEmpty) Navigator.pop(dialog, value);
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (token.trim().isNotEmpty) Navigator.pop(dialog, token);
            },
            child: const Text('Connect'),
          ),
        ],
      ),
    );
    if (selected != null && mounted) await syncBank(token: selected);
  }

  Future<void> disconnectBank() async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Disconnect SimpleFin?'),
        content: const Text(
          'Imported history and edits will stay on this phone. Refreshing will stop.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Disconnect'),
          ),
        ],
      ),
    );
    if (approved != true || syncing || !mounted) return;
    setState(() => syncing = true);
    try {
      await widget.bankStore!.disconnect();
      if (mounted) {
        setState(() {
          access = null;
          bankMessage = null;
        });
      }
    } on Exception {
      if (mounted) showBankNotice('Could not disconnect SimpleFin. Try again.');
    } finally {
      if (mounted) setState(() => syncing = false);
    }
  }

  late final List<String> categories =
      widget.preferences.getStringList('categories') ?? [...defaultCategories];
  late final Set<String> excluded =
      (widget.preferences.getStringList('excluded') ?? <String>[]).toSet();
  late final Map<String, Classification> edits = {
    for (final item in (jsonDecode(
      widget.preferences.getString('edits') ?? '{}',
    ) as Map).entries)
      item.key as String: Classification(
        Kind.values.byName(item.value['kind'] as String),
        item.value['category'] as String?,
      ),
  };

  Screen screen = Screen.overview;

  /// Where Settings returns to.
  Screen beforeSettings = Screen.overview;
  String currency = 'CAD';
  ReportLine? reportLine;
  bool compactHeader = false;
  Account? accountFilter;
  bool reviewOnly = false;

  String money(int cents, [String? code]) {
    return NumberFormat.simpleCurrency(name: code ?? currency)
        .format(cents / math.pow(10, currencyDigits(code ?? currency)));
  }

  Classification classification(Entry entry) =>
      edits[entry.id] ??
      Classification(
        entry.kind,
        entry.suggestion == Kind.refund ? null : entry.category,
      );

  bool needsReview(Entry entry) {
    final value = classification(entry);
    return value.kind == Kind.inflow ||
        (value.kind == Kind.expense && value.category == null) ||
        (entry.suggestion != null && !edits.containsKey(entry.id));
  }

  List<Entry> get visibleMonth => entries
      .where(
        (entry) =>
            entry.date.year == month.year &&
            entry.date.month == month.month &&
            entry.account.currency == currency,
      )
      .toList();

  MonthlyReport get monthReport => MonthlyReport(
    entries,
    month: month,
    currency: currency,
    excluded: excluded,
    classify: classification,
  );

  void navigate(Screen target, {ReportLine? line, Account? account}) {
    setState(() {
      if (target == Screen.settings && screen != Screen.settings) {
        beforeSettings = screen;
      }
      screen = target;
      reportLine = line;
      accountFilter = account;
      if (account != null) currency = account.currency;
      reviewOnly = false;
    });
  }

  Future<void> saveEdit(Entry entry, Classification value) async {
    setState(() => edits[entry.id] = value);
    await widget.preferences.setString(
      'edits',
      jsonEncode({
        for (final item in edits.entries)
          item.key: {
            'kind': item.value.kind.name,
            'category': item.value.category,
          },
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final background = screen == Screen.overview ? overviewCanvas : paper;
    final inSettings = screen == Screen.settings;
    return PopScope(
      canPop: !inSettings,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && inSettings) navigate(beforeSettings);
      },
      child: Scaffold(
        backgroundColor: background,
        appBar: AppBar(
          backgroundColor: background,
          leading: inSettings
              ? BackButton(onPressed: () => navigate(beforeSettings))
              : null,
          title: Text(
            inSettings ? 'Settings' : 'MyBudget',
            style: const TextStyle(fontWeight: FontWeight.w800, color: ink),
          ),
          actions: [
            if (sampleMode && !inSettings)
              const Padding(
                padding: EdgeInsets.only(right: 4),
                child: Chip(label: Text('Sample data')),
              ),
            if (!inSettings)
              IconButton(
                tooltip: 'Settings',
                icon: const Icon(Icons.settings_outlined),
                onPressed: () => navigate(Screen.settings),
              ),
            const SizedBox(width: 8),
          ],
        ),
        body: SafeArea(
          child: screen == Screen.overview
              ? overview()
              : ListView(
                  key: ValueKey(screen),
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
                  children: switch (screen) {
                    Screen.transactions => transactions(),
                    Screen.settings => [settings()],
                    _ => accountList(),
                  },
                ),
        ),
        bottomNavigationBar: inSettings
            ? null
            : NavigationBar(
                selectedIndex: screen.index,
                onDestinationSelected: (index) =>
                    navigate(Screen.values[index]),
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.donut_large),
                    label: 'Overview',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.receipt_long_outlined),
                    label: 'Transactions',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.account_balance_wallet_outlined),
                    label: 'Accounts',
                  ),
                ],
              ),
      ),
    );
  }

  Widget title(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 29,
        fontWeight: FontWeight.w800,
        color: ink,
      ),
    ),
  );

  DateTime get earliestMonth {
    if (sampleMode) return DateTime(currentMonth.year, currentMonth.month - 2);
    final first = entries.isEmpty ? currentMonth : entries.last.date;
    return DateTime(first.year, first.month);
  }

  Future<void> pickMonth() async {
    final months = [
      for (
        var option = currentMonth;
        !option.isBefore(earliestMonth);
        option = DateTime(option.year, option.month - 1)
      )
        option,
    ];
    final picked = await showDialog<DateTime>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: const Text('Choose month'),
        children: [
          for (final option in months)
            Semantics(
              selected: option == month,
              child: SimpleDialogOption(
                onPressed: () => Navigator.pop(dialog, option),
                child: Row(
                  children: [
                    Expanded(child: Text(DateFormat.yMMMM().format(option))),
                    if (option == month)
                      const Icon(Icons.check, color: overviewIndigo, size: 20),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    if (picked != null && mounted) setState(() => month = picked);
  }

  /// Month and currency controls; [compactLine] fades in on the Overview
  /// header once the summary scrolls under it.
  Widget dateControls({String? compactLine}) {
    final motion = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);
    return Row(
      children: [
        IconButton(
          tooltip: 'Previous month',
          onPressed: month.isAfter(earliestMonth)
              ? () => setState(
                  () => month = DateTime(month.year, month.month - 1),
                )
              : null,
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedSlide(
                // Centers the month while the compact line is hidden.
                offset: compactLine != null && !compactHeader
                    ? const Offset(0, 0.22)
                    : Offset.zero,
                duration: motion,
                child: Semantics(
                  hint: 'Choose month',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: pickMonth,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              DateFormat.yMMMM().format(month),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const Icon(Icons.arrow_drop_down, size: 20),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              // Always laid out so the header height never changes mid-scroll.
              if (compactLine != null)
                ExcludeSemantics(
                  excluding: !compactHeader,
                  child: AnimatedOpacity(
                    key: const Key('compact-net-cash-flow'),
                    opacity: compactHeader ? 1 : 0,
                    duration: motion,
                    child: MergeSemantics(
                      child: DefaultTextStyle.merge(
                        maxLines: 1,
                        style: const TextStyle(
                          color: overviewIndigo,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                        // The label truncates first so the amount stays visible.
                        child: Row(
                          children: [
                            const Flexible(
                              child: Text(
                                'Net cash flow',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Text(' $compactLine'),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Next month',
          onPressed: month.isBefore(currentMonth)
              ? () => setState(
                  () => month = DateTime(month.year, month.month + 1),
                )
              : null,
          icon: const Icon(Icons.chevron_right),
        ),
        DropdownButton<String>(
          value: currencies.contains(currency) ? currency : null,
          items: [
            for (final code in currencies)
              DropdownMenuItem(value: code, child: Text(code)),
          ],
          onChanged: (value) {
            if (value != null) {
              setState(() {
                currency = value;
                accountFilter = null;
              });
            }
          },
        ),
      ],
    );
  }

  bool updateCompactHeader(Notification notification) {
    final metrics = switch (notification) {
      ScrollNotification(:final metrics, depth: 0) => metrics,
      ScrollMetricsNotification(:final metrics, depth: 0) => metrics,
      _ => null,
    };
    if (metrics == null) return false;
    // Compact once Net cash flow has scrolled under the pinned header.
    final compact =
        metrics.pixels > MediaQuery.textScalerOf(context).scale(120);
    if (compact != compactHeader) setState(() => compactHeader = compact);
    return false;
  }

  Widget overview() {
    final report = monthReport;
    final categories = report.categories;
    final scale = categories.fold<int>(
      1,
      (max, item) => item.value.abs() > max ? item.value.abs() : max,
    );

    final balanceAccounts = activeAccounts
        .where(
          (account) =>
              account.currency == currency && !excluded.contains(account.key),
        )
        .toList();
    final balance = balanceAccounts.fold<int>(
      0,
      (total, account) => total + account.balance,
    );

    final recent = visibleMonth
        .where((entry) => !excluded.contains(entry.account.key))
        .take(5)
        .toList();
    final body = [
      CashFlowSummary(
        cashFlow: money(report.netCashFlow),
        income: money(report.income),
        spending: money(report.spending),
        unclassified: report.unclassified == 0
            ? null
            : money(report.unclassified),
        accountBalance: balanceAccounts.isEmpty ? null : money(balance),
        onIncome: () => navigate(Screen.transactions, line: ReportLine.income),
        onSpending: () =>
            navigate(Screen.transactions, line: ReportLine.spending),
        onUnclassified: () =>
            navigate(Screen.transactions, line: ReportLine.unclassified),
        onAccounts: () => navigate(Screen.accounts),
      ),
      if (sampleMode &&
          currency == 'USD' &&
          month == DateTime(currentMonth.year, currentMonth.month - 2) &&
          !excluded.contains(accounts.last.name))
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            'Travel savings history starts on ${DateFormat.MMMd().format(DateTime(month.year, month.month, 7))}. Totals reflect the available history.',
          ),
        ),
      if (!sampleMode && (bankMessage ?? importWarning) != null)
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Text((bankMessage ?? importWarning)!),
        ),
      if (!sampleMode) ...coverageNotes(),
      const SizedBox(height: 17),
      const Text(
        'Spending breakdown',
        style: TextStyle(
          color: overviewInk,
          fontSize: 22,
          fontWeight: FontWeight.w800,
        ),
      ),
      const SizedBox(height: 8),
      if (categories.isEmpty)
        const Text('No posted spending for the selected accounts.')
      else
        Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (final item in categories)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 2,
                  ),
                  title: Text(
                    item.key,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 7),
                    child: LinearProgressIndicator(
                      minHeight: 4,
                      borderRadius: BorderRadius.circular(4),
                      value: item.value.abs() / scale,
                      backgroundColor: const Color(0xffeceefa),
                      color: item.value < 0 ? green : overviewIndigo,
                    ),
                  ),
                  trailing: Text(
                    money(item.value),
                    style: const TextStyle(
                      color: overviewInk,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  onTap: () => navigate(
                    Screen.transactions,
                    line: ReportLine.category(item.key),
                  ),
                ),
            ],
          ),
        ),
      const SizedBox(height: 17),
      Row(
        children: [
          const Expanded(
            child: Text(
              'Recent activity',
              style: TextStyle(
                color: overviewInk,
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          if (recent.isNotEmpty)
            TextButton(
              onPressed: () => navigate(Screen.transactions),
              child: const Text('See all'),
            ),
        ],
      ),
      if (recent.isEmpty)
        const Text('No activity this month yet.')
      else
        ...groupedByDay(recent, showTotals: false),
    ];

    return NotificationListener<Notification>(
      onNotification: updateCompactHeader,
      child: CustomScrollView(
        // Restores the scroll position after returning from a drill-down.
        key: const PageStorageKey('overview'),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
            sliver: SliverToBoxAdapter(child: title('Monthly overview')),
          ),
          PinnedHeaderSliver(
            child: ColoredBox(
              color: overviewCanvas,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  elevation: compactHeader ? 2 : 0,
                  animationDuration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  child: Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: dateControls(compactLine: money(report.netCashFlow)),
                  ),
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            sliver: SliverList.list(children: body),
          ),
        ],
      ),
    );
  }

  List<Widget> transactions() {
    final line = reportLine;
    final report = monthReport;
    final rows = (line == null ? visibleMonth : report.contributors(line))
        .where(
          (entry) =>
              (accountFilter == null ||
                  entry.account.key == accountFilter!.key) &&
              (!reviewOnly || needsReview(entry)),
        )
        .toList();
    return [
      title(
        line?.category ??
            accountFilter?.name ??
            switch (line?.kind) {
              Kind.income => 'Income deposits',
              Kind.expense => 'Spending',
              Kind.inflow => 'Unclassified inflows',
              _ => 'Transactions',
            },
      ),
      if (line != null)
        Text(
          'Posted total ${money(report.total(line))}',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      dateControls(),
      Align(
        alignment: Alignment.centerLeft,
        child: Wrap(
          spacing: 8,
          children: [
            FilterChip(
              label: const Text('Needs review'),
              selected: reviewOnly,
              onSelected: (value) => setState(() => reviewOnly = value),
            ),
            if (line != null || accountFilter != null)
              ActionChip(
                label: const Text('All transactions'),
                onPressed: () => navigate(Screen.transactions),
              ),
          ],
        ),
      ),
      if (rows.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Text('No matching transactions.'),
        ),
      ...groupedByDay(rows),
    ];
  }

  /// Rows under friendly day headings (Today, Yesterday, weekday) with each
  /// day's posted total, so a day's activity reads at a glance.
  Iterable<Widget> groupedByDay(
    List<Entry> rows, {
    bool showTotals = true,
  }) sync* {
    final today = DateUtils.dateOnly(reportingNow);
    for (var start = 0; start < rows.length;) {
      final day = rows[start].date;
      var end = start;
      while (end < rows.length && DateUtils.isSameDay(rows[end].date, day)) {
        end++;
      }
      final group = rows.sublist(start, end);
      final total = group
          .where((entry) => !entry.pending)
          .fold<int>(0, (sum, entry) => sum + signedCents(entry));
      final yesterday = DateTime(today.year, today.month, today.day - 1);
      final label = DateUtils.isSameDay(day, today)
          ? 'Today'
          : DateUtils.isSameDay(day, yesterday)
          ? 'Yesterday'
          : DateFormat('EEEE, MMM d').format(day);
      yield Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 6, left: 4, right: 4),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontWeight: FontWeight.w700, color: ink),
              ),
            ),
            if (showTotals)
              Text(
                money(total, group.first.account.currency),
                style: const TextStyle(
                  color: Color(0xff5d6b64),
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
      );
      yield Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [for (final entry in group) transactionTile(entry)],
        ),
      );
      start = end;
    }
  }

  /// Money in is positive, money out negative, as the bank recorded it.
  int signedCents(Entry entry) =>
      entry.kind == Kind.expense ||
          (entry.kind == Kind.transfer && entry.outgoingTransfer)
      ? -entry.cents
      : entry.cents;

  Widget transactionTile(Entry entry) {
    final value = classification(entry);
    final label = switch (value.kind) {
      Kind.expense => value.category ?? 'Uncategorized',
      Kind.refund => 'Refund · ${value.category ?? 'Uncategorized'}',
      Kind.income => 'Income',
      Kind.transfer => 'Transfer',
      Kind.inflow => 'Unclassified inflow',
    };
    final (icon, tint) = switch (value.kind) {
      Kind.income => (Icons.south_west_rounded, const Color(0xffe3efdc)),
      Kind.refund => (Icons.undo_rounded, const Color(0xffe3efdc)),
      Kind.transfer => (Icons.swap_horiz_rounded, const Color(0xffe8ecfa)),
      Kind.inflow => (Icons.help_outline_rounded, const Color(0xfffff1cc)),
      Kind.expense => (
        categoryIcon(value.category),
        value.category == null
            ? const Color(0xfffff1cc)
            : const Color(0xfff8e7df),
      ),
    };
    final cents = signedCents(entry);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      leading: CircleAvatar(
        backgroundColor: tint,
        child: Icon(icon, size: 20, color: ink),
      ),
      title: Text(
        entry.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        '$label${entry.pending ? ' · Pending' : ''}\n${entry.account.name}',
      ),
      isThreeLine: true,
      trailing: Text(
        money(cents, entry.account.currency),
        style: TextStyle(
          fontWeight: FontWeight.w700,
          color: cents > 0 && value.kind != Kind.transfer ? green : ink,
        ),
      ),
      onTap: () => editTransaction(entry),
    );
  }

  IconData categoryIcon(String? category) => switch (category?.toLowerCase()) {
    null => Icons.label_outline_rounded,
    'groceries' => Icons.local_grocery_store_outlined,
    'dining' => Icons.restaurant_outlined,
    'transport' => Icons.directions_bus_outlined,
    'housing' => Icons.home_outlined,
    'bills' => Icons.receipt_outlined,
    'shopping' => Icons.shopping_bag_outlined,
    _ => Icons.sell_outlined,
  };

  List<Widget> accountList() => [
    title('Accounts'),
    AccountsPage(
      accounts: activeAccounts,
      excludedKeys: excluded,
      syncStatus: syncStatus,
      syncProblem: bankMessage != null || importWarning != null,
      onOpenSettings: () => navigate(Screen.settings),
      onOpenAccount: (account) =>
          navigate(Screen.transactions, account: account),
      onOverviewChanged: (account, include) async {
        setState(
          () => include
              ? excluded.remove(account.key)
              : excluded.add(account.key),
        );
        await widget.preferences.setStringList('excluded', excluded.toList());
      },
    ),
  ];

  /// One-line bank sync summary for Accounts; details live in Settings.
  String? get syncStatus {
    if (widget.bankStore == null) return null;
    if (syncing) return 'Checking SimpleFin…';
    if (bankMessage != null) return bankMessage;
    if (access == null) {
      return bank.accounts.isEmpty
          ? 'Connect your bank in Settings'
          : 'Disconnected · saved data stays on this phone';
    }
    if (importWarning != null) return 'Some data missing · tap for details';
    if (lastImport != null) return 'Updated ${formatWhen(lastImport!)}';
    return 'Waiting for the first import';
  }

  Widget settings() => SettingsPage(
    connection: widget.bankStore == null
        ? null
        : BankConnectionCard(
            sampleMode: sampleMode,
            connected: access != null,
            importedAccounts: bank.accounts.length,
            syncing: syncing,
            loadingConnection: loadingConnection,
            lastSync: lastSync,
            lastImport: lastImport,
            warning: importWarning,
            message: bankMessage,
            onConnect: connectBank,
            onRefresh: () => syncBank(),
            onReplaceToken: connectBank,
            onDisconnect: disconnectBank,
            onToggleSample: () => setState(() => setWorkspace(!sampleMode)),
          ),
    onManageCategories: manageCategories,
    reportingZone: widget.reportingZone?.name,
    onAppUpdates:
        widget.bankStore != null &&
            defaultTargetPlatform == TargetPlatform.android
        ? () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => AppUpdatesPage(client: widget.updates?.client),
            ),
          )
        : null,
  );

  Iterable<Widget> coverageNotes() sync* {
    final firstByAccount = <String, DateTime>{};
    for (final entry in entries.reversed) {
      if (!entry.pending) {
        firstByAccount.putIfAbsent(entry.account.key, () => entry.date);
      }
    }
    for (final account in activeAccounts) {
      if (account.currency != currency || excluded.contains(account.key)) {
        continue;
      }
      final first = firstByAccount[account.key];
      if (first != null &&
          first.year == month.year &&
          first.month == month.month &&
          first.day > 1) {
        yield Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            '${account.name} has imported activity from ${DateFormat.MMMd().format(first)} onward.',
          ),
        );
      }
    }
  }

  Future<void> manageCategories() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => StatefulBuilder(
        builder: (context, updateSheet) => ListView(
          children: [
            for (final name in categories)
              ListTile(
                title: Text(name),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () async {
                  await changeCategory(name);
                  if (context.mounted) updateSheet(() {});
                },
              ),
            ListTile(
              leading: const Icon(Icons.add),
              title: const Text('Add category'),
              onTap: () async {
                await changeCategory();
                if (context.mounted) updateSheet(() {});
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> changeCategory([String? old]) async {
    var proposed = old ?? '';
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(old == null ? 'Add category' : 'Rename category'),
        content: TextFormField(
          initialValue: proposed,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Category name'),
          onChanged: (value) => proposed = value.trim(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, proposed),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (!mounted || name == null || name.isEmpty || name == old) return;
    if (name.toLowerCase() == 'uncategorized' ||
        categories.any(
          (existing) => existing.toLowerCase() == name.toLowerCase(),
        )) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choose a unique category name.')),
      );
      return;
    }
    if (old == null) {
      setState(() => categories.add(name));
    } else {
      setState(() {
        categories[categories.indexOf(old)] = name;
        for (final entry in entries) {
          final value = classification(entry);
          if (value.category == old) {
            edits[entry.id] = Classification(value.kind, name);
          }
        }
      });
      await widget.preferences.setString(
        'edits',
        jsonEncode({
          for (final item in edits.entries)
            item.key: {
              'kind': item.value.kind.name,
              'category': item.value.category,
            },
        }),
      );
    }
    await widget.preferences.setStringList('categories', categories);
  }

  String? suggestedCategory(Entry entry) {
    if (entry.suggestion == Kind.refund) return entry.category;
    for (final other in entries) {
      if (other.id != entry.id && other.name == entry.name) {
        final category = classification(other).category;
        if (category != null) return category;
      }
    }
    return null;
  }

  Future<void> editTransaction(Entry entry) async {
    final original = classification(entry);
    var kind = original.kind;
    var category = original.category;
    final suggestion = suggestedCategory(entry);
    final incoming =
        entry.kind == Kind.inflow ||
        entry.kind == Kind.income ||
        (entry.kind == Kind.transfer && !entry.outgoingTransfer);
    final choice = await showModalBottomSheet<Classification>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                title(entry.name),
                Text(
                  '${entry.account.name} · ${DateFormat.yMMMd().format(entry.date)}',
                ),
                const SizedBox(height: 10),
                if (entry.suggestion != null && !edits.containsKey(entry.id))
                  ActionChip(
                    label: Text('Use suggested ${entry.suggestion!.name}'),
                    onPressed: () => update(() {
                      kind = entry.suggestion!;
                      category = kind == Kind.refund ? suggestion : null;
                    }),
                  ),
                DropdownButtonFormField<Kind>(
                  key: ValueKey(kind),
                  initialValue: kind,
                  decoration: const InputDecoration(
                    labelText: 'Transaction type',
                  ),
                  items: [
                    if (incoming) ...const [
                      DropdownMenuItem(
                        value: Kind.inflow,
                        child: Text('Unclassified inflow'),
                      ),
                      DropdownMenuItem(
                        value: Kind.income,
                        child: Text('Income'),
                      ),
                      DropdownMenuItem(
                        value: Kind.refund,
                        child: Text('Refund'),
                      ),
                    ] else
                      const DropdownMenuItem(
                        value: Kind.expense,
                        child: Text('Expense'),
                      ),
                    const DropdownMenuItem(
                      value: Kind.transfer,
                      child: Text('Transfer'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) update(() => kind = value);
                  },
                ),
                if (kind == Kind.expense || kind == Kind.refund) ...[
                  if (suggestion != null &&
                      categories.contains(suggestion) &&
                      suggestion != category)
                    ActionChip(
                      label: Text('Use suggested category: $suggestion'),
                      onPressed: () => update(() => category = suggestion),
                    ),
                  DropdownButtonFormField<String>(
                    key: ValueKey(category),
                    initialValue: categories.contains(category) ? category : '',
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('Uncategorized'),
                      ),
                      for (final name in categories)
                        DropdownMenuItem(value: name, child: Text(name)),
                    ],
                    onChanged: (value) =>
                        update(() => category = value == '' ? null : value),
                  ),
                ],
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: kind == Kind.refund && category == null
                      ? null
                      : () => Navigator.pop(
                          context,
                          Classification(
                            kind,
                            kind == Kind.expense || kind == Kind.refund
                                ? category
                                : null,
                          ),
                        ),
                  child: const Text('Save transaction'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (choice != null && mounted) await saveEdit(entry, choice);
  }
}
