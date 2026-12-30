import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show
        LicenseEntryWithLineBreaks,
        LicenseRegistry,
        TargetPlatform,
        defaultTargetPlatform;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sqlite3/sqlite3.dart' show SqliteException;
import 'package:http/http.dart' as http;
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'account_settings_page.dart';
import 'app_lock.dart';
import 'accounts_page.dart';
import 'amount_field.dart';
import 'android_extras.dart';
import 'app_updates.dart';
import 'appearance.dart';
import 'app_updates_page.dart';
import 'bank_data.dart';
import 'auto_backup.dart';
import 'bank_alerts.dart';
import 'bank_alert_rules.dart';
import 'budget_db.dart';
import 'categories_page.dart';
import 'csv_transfer.dart';
import 'duplicates.dart';
import 'ivy_style.dart';
import 'learning.dart';
import 'manual_entry_sheet.dart';
import 'monthly_report.dart';
import 'motion.dart';
import 'overview_widgets.dart';
import 'settings_page.dart';
import 'budgets.dart';
import 'period.dart';
import 'planned.dart';
import 'reminder.dart';
import 'privacy.dart';
import 'reports.dart';
import 'rules.dart';
import 'safe_to_spend.dart';
import 'spending_chart.dart';
import 'splits.dart';
import 'subscriptions.dart';
import 'tags.dart';
import 'transfers.dart';
import 'trends.dart';
import 'wallet_models.dart';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

const green = ivyGreen;

/// The first three are tabs; the rest open over them with a back arrow.
/// The tabs come first, up to [Screen.accounts]; the rest are pushed.
enum Screen {
  overview,
  accounts,
  transactions,
  settings,
  categories,
  chart,
  accountSettings,
  tags,
  rules,
  planned,
  budgets,
  reports,
  safeToSpend,
  duplicates,
}

const accounts = [
  Account('Everyday chequing', 'CAD', 423580, Icons.account_balance_outlined),
  Account(
    'Rewards credit card',
    'CAD',
    -64219,
    Icons.credit_card_outlined,
    type: AccountType.card,
  ),
  Account('Travel savings', 'USD', 68000, Icons.savings_outlined),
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
    // Detected as a credit card payment pair, as real bank data would be.
    add(13, 0, 'Credit card payment', 30000, Kind.expense);
    add(13, 1, 'Payment received', 30000, Kind.inflow);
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
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Raleway',
    ], await rootBundle.loadString('assets/fonts/Raleway-OFL.txt'));
  });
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
  final database = BudgetDb.open(
    '${(await getApplicationSupportDirectory()).path}/budget.db',
    preferences,
  );
  final client = http.Client();
  // Releases are public now; drop any token an earlier build saved.
  unawaited(
    const FlutterSecureStorage()
        .delete(key: legacyUpdateTokenKey)
        .catchError((Object _) {}),
  );
  // Earlier versions saved a read-only bank credential. History is in SQLite.
  unawaited(
    const FlutterSecureStorage()
        .delete(key: 'simplefin.access')
        .catchError((Object _) {}),
  );
  runApp(
    MyBudget(
      preferences: preferences,
      database: database,
      bankAlerts: defaultTargetPlatform == TargetPlatform.android
          ? const BankAlerts()
          : null,
      updates: UpdateChecker(UpdateClient(client), preferences),
      reportingZone: tz.getLocation(zone),
      appLock: defaultTargetPlatform == TargetPlatform.android
          ? const AppLock()
          : null,
      reminder: defaultTargetPlatform == TargetPlatform.android
          ? Reminder(tz.getLocation(zone))
          : null,
      autoBackup: defaultTargetPlatform == TargetPlatform.android
          ? const AutoBackup()
          : null,
    ),
  );
}

class MyBudget extends StatefulWidget {
  const MyBudget({
    super.key,
    required this.preferences,
    this.database,
    this.bankAlerts,
    this.reportingZone,
    this.updates,
    this.appLock,
    this.reminder,
    this.autoBackup,
  });
  final BankAlerts? bankAlerts;

  /// Null hides Automatic backup.
  final AutoBackup? autoBackup;

  /// Null hides Daily reminder.
  final Reminder? reminder;

  /// Null hides App lock (tests, and platforms without it).
  final AppLock? appLock;
  final tz.Location? reportingZone;
  final UpdateChecker? updates;
  final SharedPreferences preferences;

  /// Budget data; tests leave it out to get an in-memory copy of
  /// [preferences].
  final BudgetDb? database;

  @override
  State<MyBudget> createState() => _MyBudgetState();
}

class _MyBudgetState extends State<MyBudget> {
  int restores = 0;
  late final BudgetDb database =
      widget.database ?? BudgetDb.memory(widget.preferences);
  late ThemeMode themeMode = ThemeMode.values.firstWhere(
    (mode) => mode.name == widget.preferences.getString('themeMode'),
    orElse: () => ThemeMode.system,
  );

  late Appearance appearance = Appearance.load(widget.preferences);

  Future<void> setAppearance(Appearance value) async {
    setState(() => appearance = value);
    await value.save(widget.preferences);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    setState(() => themeMode = mode);
    await widget.preferences.setString('themeMode', mode.name);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Margin',
      debugShowCheckedModeBanner: false,
      theme: ivyTheme(
        Brightness.light,
        accent: appearance.colors.light,
        glass: appearance.glass,
      ),
      darkTheme: ivyTheme(
        Brightness.dark,
        accent: appearance.colors.dark,
        glass: appearance.glass,
      ),
      themeMode: themeMode,
      builder: (context, child) => AppearanceScope(
        value: appearance,
        onChanged: setAppearance,
        child: child!,
      ),
      home: Wallet(
        key: ValueKey(restores),
        onRestored: () => setState(() => restores++),
        preferences: widget.preferences,
        database: database,
        bankAlerts: widget.bankAlerts,
        reportingZone: widget.reportingZone,
        updates: widget.updates,
        appLock: widget.appLock,
        reminder: widget.reminder,
        autoBackup: widget.autoBackup,
        themeMode: themeMode,
        onThemeMode: setThemeMode,
      ),
    );
  }
}

class Wallet extends StatefulWidget {
  const Wallet({
    super.key,
    required this.preferences,
    required this.database,
    this.bankAlerts,
    this.reportingZone,
    this.updates,
    this.themeMode = ThemeMode.system,
    this.onThemeMode,
    this.onRestored,
    this.appLock,
    this.reminder,
    this.autoBackup,
  });
  final BankAlerts? bankAlerts;
  final AutoBackup? autoBackup;
  final tz.Location? reportingZone;
  final UpdateChecker? updates;
  final SharedPreferences preferences;
  final BudgetDb database;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode>? onThemeMode;

  /// Called after a restore so a fresh wallet reads the new data.
  final VoidCallback? onRestored;
  final AppLock? appLock;
  final Reminder? reminder;

  @override
  State<Wallet> createState() => _WalletState();
}

class _WalletState extends State<Wallet> with WidgetsBindingObserver {
  DateTime get reportingNow => widget.reportingZone == null
      ? DateTime.now()
      : tz.TZDateTime.now(widget.reportingZone!);

  /// The month today falls in, counting from [startDay].
  DateTime get currentMonth => monthOf(reportingNow, startDay);

  late int startDay = widget.database.startDay;

  /// A custom range, last N days or all time; null shows [month].
  Period? customPeriod;
  Period get period => customPeriod ?? Period.month(month, startDay: startDay);

  late DateTime month = currentMonth;
  late final List<Entry> sample = sampleEntries(currentMonth);
  BankData bank = const BankData([], []);
  BankAlertStatus? alertStatus;
  String? alertError;
  bool refreshingAlerts = false;
  bool reviewingAlert = false;
  bool sampleMode = true;
  String? historyError;

  /// The day archived balances were imported, when known.
  DateTime? importedOn;

  late List<CategoryRule> rules = widget.database.rules;
  late List<PlannedPayment> planned = widget.database.planned;

  /// Planned payments added from detected subscriptions and not yet
  /// opened, by id.
  late Set<int> newSubscriptions = {
    for (final id in jsonDecode(
      widget.database.setting('subscriptions.new') ?? '[]',
    ))
      id as int,
  };
  late List<Budget> budgets = widget.database.budgets;

  late String? userName = widget.database.setting('name');
  late bool hideBalance = widget.database.setting('hideBalance') == 'true';
  late bool hideIncome = widget.database.setting('hideIncome') == 'true';

  late bool lockOn =
      widget.appLock != null && widget.database.setting('lock') == 'true';

  /// Set from the saved setting at once, so nothing shows before unlocking.
  late bool locked = lockOn;
  bool unlocking = false;
  DateTime? backgroundedAt;

  Future<void> unlock() async {
    if (unlocking || widget.appLock == null) return;
    unlocking = true;
    final ok = await widget.appLock!.unlock('Unlock Margin');
    unlocking = false;
    if (ok && mounted) {
      setState(() => locked = false);
      if (pendingLaunch case final request?) {
        pendingLaunch = null;
        requestLaunch(request);
      }
    }
  }

  /// The daily reminder's time as "HH:mm", or null when it's off.
  late String? reminderAt = widget.reminder == null
      ? null
      : widget.database.setting('reminder');

  TimeOfDay? get reminderTime => switch (reminderAt?.split(':')) {
    [final h, final m] => TimeOfDay(
      hour: int.tryParse(h) ?? 20,
      minute: int.tryParse(m) ?? 0,
    ),
    _ => null,
  };

  Future<void> setReminder(bool on) async {
    final reminder = widget.reminder;
    if (reminder == null) return;
    TimeOfDay? time;
    if (on) {
      time = await showTimePicker(
        context: context,
        initialTime: reminderTime ?? const TimeOfDay(hour: 20, minute: 0),
        helpText: 'Remind me every day at',
      );
      if (time == null || !mounted) return;
      if (!await reminder.allow()) {
        showBankNotice(
          'Notifications are off for Margin. Allow them in Android '
          'settings to get the reminder.',
        );
        return;
      }
      await reminder.schedule(time);
    } else {
      await reminder.cancel();
    }
    final saved = time == null
        ? null
        : '${time.hour.toString().padLeft(2, '0')}:'
              '${time.minute.toString().padLeft(2, '0')}';
    widget.database.setSetting('reminder', saved);
    if (mounted) setState(() => reminderAt = saved);
  }

  late bool billReminders =
      widget.reminder != null &&
      widget.database.setting('billReminders') == 'true';

  Future<void> setBillReminders(bool on) async {
    if (on && !await widget.reminder!.allow()) {
      if (mounted) {
        showBankNotice(
          'Notifications are off for Margin. Allow them in Android '
          'settings to get bill reminders.',
        );
      }
      return;
    }
    widget.database.setSetting('billReminders', on ? 'true' : null);
    if (mounted) setState(() => billReminders = on);
  }

  late bool budgetWarnings =
      widget.reminder != null &&
      widget.database.setting('budgetWarnings') == 'true';

  Future<void> setBudgetWarnings(bool on) async {
    if (on && !await widget.reminder!.allow()) {
      if (mounted) {
        showBankNotice(
          'Notifications are off for Margin. Allow them in Android '
          'settings to get budget warnings.',
        );
      }
      return;
    }
    widget.database.setSetting('budgetWarnings', on ? 'true' : null);
    // Turning it on again warns about budgets already near their limit.
    if (!on) widget.database.setSetting('budgetWarned', null);
    _budgetsFor = null;
    if (mounted) setState(() => budgetWarnings = on);
  }

  /// What [checkBudgets] last looked at.
  Object? _budgetsFor;

  /// Warns once when a budget reaches 80% and once at its limit, this
  /// month. Spending only changes while Margin is open, so this runs after
  /// frames and looks again only when something it depends on changed.
  void checkBudgets() {
    if (!budgetWarnings || sampleMode) return;
    final month = currentMonth;
    final basis = (entries, _editsVersion, rules, budgets, month, startDay);
    if (basis == _budgetsFor) return;
    _budgetsFor = basis;
    final db = widget.database;
    final saved =
        jsonDecode(db.setting('budgetWarned') ?? '{}') as Map<String, dynamic>;
    final since = '${month.year}-${month.month}';
    final warned = saved['month'] == since ? saved : const {};
    final levels = <String, Object>{'month': since};
    final reports = <String, MonthlyReport>{};
    final due = <(Budget, int)>[];
    for (final budget in budgets) {
      final report = reports[budget.currency] ??= MonthlyReport(
        entries,
        period: Period.month(month, startDay: startDay),
        currency: budget.currency,
        excluded: excluded,
        classify: counted,
      );
      final level = budgetLevel(budget.spent(report), budget.cents);
      levels['${budget.id}'] = level;
      if (level > (warned['${budget.id}'] as int? ?? 0)) {
        due.add((budget, level));
      }
    }
    db.setSetting('budgetWarned', jsonEncode(levels));
    for (final (budget, level) in due) {
      unawaited(
        widget.reminder!
            .warnBudget(budget.id!, budget.name, level)
            .catchError((Object _) {}),
      );
    }
  }

  /// The bills last scheduled, as text; null before the first time.
  String? _scheduledBills;
  Future<void> _scheduling = Future.value();

  /// Keeps bill reminders in step with planned payments and cards. Runs
  /// after each frame, and schedules only when the bills changed.
  void updateBillReminders() {
    final reminder = widget.reminder;
    if (reminder == null) return;
    // Off since the start: nothing was scheduled.
    if (!billReminders && _scheduledBills == null) return;
    final shown = {for (final account in shownAccounts) account.key: account};
    final cards = widget.database.cardDetails;
    final bills = !billReminders || sampleMode
        ? const <({DateTime due, List<String> names})>[]
        : billsByDay(
            planned.where((payment) => shown.containsKey(payment.account)),
            [
              for (final account in shown.values)
                if (account.isCard && account.balance < 0)
                  if (cards[account.key]?.dueDay case final day?)
                    (name: account.name, day: day),
            ],
            today,
          );
    final text = '$bills';
    if (text == _scheduledBills) return;
    _scheduledBills = text;
    _scheduling = _scheduling
        .then((_) => reminder.scheduleBills(bills))
        .catchError((Object _) => _scheduledBills = '');
  }

  BackupStatus? backupStatus;
  bool backupWarned = false;

  /// Updates the automatic backup file if anything changed.
  Future<void> runAutoBackup() async {
    final backup = widget.autoBackup;
    if (backup == null) return;
    try {
      var status = await backup.status();
      // An empty app must never replace a good backup.
      if (status.file != null &&
          mounted &&
          (manual.accounts.isNotEmpty || bank.accounts.isNotEmpty)) {
        // Without the date, unchanged data gives an unchanged file.
        final data = widget.database.backup(reportingNow)..remove('exported');
        await backup.run(jsonEncode(data));
        status = await backup.status();
      }
      if (!mounted) return;
      setState(() => backupStatus = status);
    } on Exception {
      // Status stays as it was; the next pause tries again.
    }
  }

  /// Says once per failure that the backup file is out of date.
  void warnBackupFailed() {
    final failed = backupStatus?.failed ?? false;
    if (failed && !backupWarned) {
      showBankNotice(
        'Automatic backup failed. Turn it off and on in Settings to choose '
        'the file again.',
      );
    }
    backupWarned = failed;
  }

  Future<void> setAutoBackup(bool on) async {
    final backup = widget.autoBackup!;
    try {
      if (on) {
        final password = await askBackupPassword(context, creating: true);
        if (password == null || !await backup.choose(password)) return;
        await runAutoBackup();
        if (!mounted) return;
        if (backupStatus?.failed ?? true) {
          backupWarned = false;
          warnBackupFailed();
        } else {
          showBankNotice('Backup saved to ${backupStatus!.file}.');
        }
      } else {
        await backup.off();
        await runAutoBackup();
        if (mounted) {
          showBankNotice('Automatic backup is off. The file was kept.');
        }
      }
    } on Exception {
      if (mounted) showBankNotice('Couldn’t change automatic backup.');
    }
  }

  Future<void> setLock(bool on) async {
    final lock = widget.appLock;
    if (lock == null) return;
    if (on && !await lock.supported) {
      showBankNotice('Set a screen lock or fingerprint on this phone first.');
      return;
    }
    final ok = await lock.unlock(
      on ? 'Confirm to turn on App lock' : 'Confirm to turn off App lock',
    );
    if (!ok || !mounted) return;
    widget.database.setSetting('lock', on ? 'true' : null);
    setState(() => lockOn = on);
  }

  Widget lockScreen() => Scaffold(
    backgroundColor: c.canvas,
    body: SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.lock_outline, size: 56, color: c.ink),
              const SizedBox(height: 16),
              Text(
                'Margin is locked',
                style: TextStyle(
                  color: c.ink,
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: c.inverse,
                  foregroundColor: c.onInverse,
                  minimumSize: const Size(200, 50),
                ),
                icon: const Icon(Icons.fingerprint),
                label: const Text('Unlock'),
                onPressed: unlock,
              ),
            ],
          ),
        ),
      ),
    ),
  );

  /// Hidden amounts show for a few seconds after a tap.
  bool revealed = false;
  Timer? revealTimer;

  void reveal() {
    revealTimer?.cancel();
    setState(() => revealed = true);
    revealTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => revealed = false);
    });
  }

  void hideAgain() {
    revealTimer?.cancel();
    setState(() => revealed = false);
  }

  /// This currency's monthly savings goal in minor units, if set.
  int? get savingsGoal =>
      int.tryParse(widget.database.setting('savingsGoal.$currency') ?? '');

  Future<void> editName() async {
    var text = userName ?? '';
    final saved = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Your name'),
        content: TextFormField(
          initialValue: text,
          autofocus: true,
          decoration: const InputDecoration(
            helperText: 'Overview greets you with it. Leave empty for none.',
          ),
          onChanged: (value) => text = value.trim(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved == null || !mounted) return;
    widget.database.setSetting('name', saved.isEmpty ? null : saved);
    setState(() => userName = saved.isEmpty ? null : saved);
  }

  Future<void> editSavingsGoal() async {
    final digits = currencyDigits(currency);
    var text = switch (savingsGoal) {
      final goal? => (goal / math.pow(10, digits)).toStringAsFixed(digits),
      null => '',
    };
    final saved = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('Monthly savings goal · $currency'),
        content: TextFormField(
          initialValue: text,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            helperText:
                'How much more you want to earn than spend each '
                'month. Leave empty for none.',
            helperMaxLines: 2,
          ),
          onChanged: (value) => text = value.trim(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved == null || !mounted) return;
    int? cents;
    final cleaned = saved.replaceAll(RegExp(r'[^0-9.]'), '');
    if (cleaned.isNotEmpty) {
      try {
        cents = minorUnits(cleaned, currency);
      } on FormatException {
        showBankNotice('Enter the goal as a number, like 500.');
        return;
      }
    }
    widget.database.setSetting(
      'savingsGoal.$currency',
      cents == null || cents == 0 ? null : '$cents',
    );
    setState(() {});
  }

  /// Overview: this month's net cash flow against the savings goal.
  Widget? savingsCard(MonthlyReport report) {
    final goal = savingsGoal;
    if (goal == null || period.month == null) return null;
    final saved = report.netCashFlow;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Material(
        color: c.card,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: editSavingsGoal,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Savings goal',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    Text(
                      saved >= goal
                          ? 'Reached'
                          : '${(100 * saved.clamp(0, goal) / goal).round()}%',
                      style: TextStyle(
                        color: saved >= goal ? ivyGreen : c.muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                FillingBar(
                  value: saved / goal,
                  color: ivyGreen,
                  background: c.surface,
                ),
                const SizedBox(height: 8),
                Text(
                  saved < 0
                      ? 'Spent ${money(-saved)} more than came in, '
                            'goal ${money(goal)}'
                      : 'Saved ${money(saved)} of ${money(goal)}',
                  style: TextStyle(color: c.muted, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  final searchController = TextEditingController();
  final reportController = TextEditingController();
  ReportFilter reportFilter = const ReportFilter();

  /// Reports: shown accounts' transactions in the period and currency that
  /// pass the filters, with totals counted as Overview counts them.
  List<Widget> reportList() {
    final filter = reportFilter.withQuery(reportController.text.trim());
    final rows = [
      for (final entry in entries)
        if (!excluded.contains(entry.account.key) &&
            entry.account.currency == currency &&
            period.contains(entry.date) &&
            filter.matches(entry, counted(entry), tagsOf(entry)))
          entry,
    ];
    final report = MonthlyReport(
      rows,
      period: period,
      currency: currency,
      excluded: excluded,
      classify: counted,
      only: filter.categories,
    );
    Widget total(String label, int cents, {Color? color, Secret? secret}) =>
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: TextStyle(color: c.onInverse, fontSize: 13)),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Hideable(
                  secret,
                  size: 18,
                  color: color ?? c.onInverse,
                  child: MoneyText(
                    money(cents),
                    size: 18,
                    color: color ?? c.onInverse,
                  ),
                ),
              ),
            ],
          ),
        );
    return [
      Material(
        color: c.card,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.only(right: 12),
          child: dateControls(),
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: reportController,
        decoration: InputDecoration(
          hintText: 'Keywords',
          prefixIcon: const Icon(Icons.search),
          filled: true,
          fillColor: c.card,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
        ),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          OutlinedButton.icon(
            icon: const Icon(Icons.tune),
            label: Text(
              filter.count == 0 ? 'Filters' : 'Filters (${filter.count})',
            ),
            onPressed: () async {
              final chosen = await showReportFilters(
                context,
                filter: reportFilter,
                accounts: shownAccounts,
                categories: categories,
                tags: tags.values.toList(),
                currency: currency,
              );
              if (chosen != null && mounted) {
                setState(() => reportFilter = chosen);
              }
            },
          ),
          const Spacer(),
          if (!sampleMode)
            TextButton.icon(
              icon: const Icon(Icons.ios_share),
              label: const Text('Export CSV'),
              onPressed: rows.isEmpty
                  ? null
                  : () => exportTransactions(rows, 'mybudget-report'),
            ),
        ],
      ),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: c.inverse,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            total(
              'Income',
              report.income,
              color: ivyGreenLight,
              secret: Secret.income,
            ),
            total('Spending', report.spending),
            total('Net cash flow', report.netCashFlow),
          ],
        ),
      ),
      const SizedBox(height: 8),
      Text(
        '${rows.length} ${rows.length == 1 ? 'transaction' : 'transactions'}',
        style: TextStyle(color: c.muted),
      ),
      const SizedBox(height: 8),
      ...groupedByDay(rows, only: filter.categories),
    ];
  }

  List<Budget> get shownBudgets => [
    for (final budget in budgets)
      if (budget.currency == currency) budget,
  ];

  Future<void> editBudget(Budget? budget) async {
    final result = await showBudgetEditor(
      context,
      currency: budget?.currency ?? currency,
      categories: categories,
      budget: budget,
    );
    if (result == null || !mounted) return;
    final db = widget.database;
    if (result.budget case final saved?) {
      db.saveBudget(saved);
    } else {
      db.deleteBudget(budget!.id!);
    }
    setState(() => budgets = db.budgets);
  }

  Widget budgetCard(Budget budget, MonthlyReport report) => BudgetCard(
    key: Key('budget-${budget.id}'),
    budget: budget,
    spent: budget.spent(report),
    money: (cents) => money(cents, budget.currency),
    color: budgetStyleColor(budget),
    onTap: () => editBudget(budget),
  );

  Color budgetStyleColor(Budget budget) => budget.categories?.length == 1
      ? styles.of(budget.categories!.single).color
      : ivyGreen;

  /// Overview: the budgets closest to their limit for the selected month, a
  /// budget for all spending first.
  List<Widget> budgetSection(MonthlyReport report) {
    if (sampleMode || period.month == null) return const [];
    double used(Budget budget) => budget.spent(report) / budget.cents;
    final shown = shownBudgets
      ..sort(
        (a, b) => a.total != b.total
            ? (a.total ? -1 : 1)
            : used(b).compareTo(used(a)),
      );
    // Empty sections hide; the Set up more card offers to add one.
    if (shown.isEmpty) return const [];
    final now = period.contains(today);
    final days = period.indexOf(period.to);
    final day = period.indexOf(today) + 1;
    final left = leftToSpend(shown, report);
    final over = [
      for (final budget in shown)
        if (budget.spent(report) > budget.cents) budget.name,
    ];
    final near = shown
        .where((b) => budgetLevel(b.spent(report), b.cents) >= 80)
        .length;
    return [
      const SizedBox(height: 24),
      collapsibleCard(
        key: 'budgets',
        title: 'Budgets',
        // Says what the closed card would hide.
        subtitle: [
          left < 0 ? 'Over by ${money(-left)}' : '${money(left)} left',
          if (over.length == 1)
            '${over.single} is over'
          else if (over.isNotEmpty)
            '${over.length} are over'
          else if (near > 0)
            '$near close to the limit',
        ].join(' · '),
        alert: over.isNotEmpty,
        children: [
          for (final budget in shown)
            BudgetRow(
              key: Key('budget-${budget.id}'),
              budget: budget,
              spent: budget.spent(report),
              money: (cents) => money(cents, budget.currency),
              color: budgetStyleColor(budget),
              onTap: () => editBudget(budget),
              elapsed: now ? day / days : null,
              daysLeft: now ? days - day + 1 : null,
            ),
          if (now)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
              child: Text(
                'The mark on each bar is today. Past it, you are spending '
                'faster than the month is passing.',
                style: TextStyle(color: c.muted, fontSize: 12.5),
              ),
            ),
          seeAllTile(() => navigate(Screen.budgets)),
        ],
      ),
    ];
  }

  List<Widget> budgetList() {
    final budgetPeriod = Period.month(month, startDay: startDay);
    final report = MonthlyReport(
      entries,
      period: budgetPeriod,
      currency: currency,
      excluded: excluded,
      classify: counted,
    );
    final shown = shownBudgets;
    final left = leftToSpend(shown, report);
    return [
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: c.inverse,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              left < 0
                  ? 'Over budget in ${budgetPeriod.label}'
                  : 'Left to spend in ${budgetPeriod.label}',
              style: TextStyle(color: c.onInverse),
            ),
            const SizedBox(height: 8),
            MoneyText(
              money(left.abs()),
              size: 30,
              color: left < 0 ? ivyRed : c.onInverse,
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: c.inverse,
          foregroundColor: c.onInverse,
          minimumSize: const Size.fromHeight(48),
        ),
        icon: const Icon(Icons.add),
        label: const Text('Add budget'),
        onPressed: () => editBudget(null),
      ),
      const SizedBox(height: 16),
      if (shown.isEmpty) Text('No $currency budgets yet.'),
      for (final budget in shown) budgetCard(budget, report),
      if (budgets.length > shown.length)
        Text(
          '${budgets.length - shown.length} more in other currencies.',
          style: TextStyle(color: c.muted),
        ),
    ];
  }

  DateTime get today {
    final now = reportingNow;
    return DateTime(now.year, now.month, now.day);
  }

  /// Planned payments on shown accounts in the selected currency.
  List<PlannedPayment> get shownPlanned {
    final keys = {
      for (final account in shownAccounts)
        if (account.currency == currency) account.key,
    };
    return [
      for (final payment in planned)
        if (keys.contains(payment.account)) payment,
    ];
  }

  Account? plannedAccount(PlannedPayment payment) =>
      activeAccounts.where((a) => a.key == payment.account).firstOrNull;

  Future<void> editPlanned(PlannedPayment? payment) async {
    if (shownAccounts.isEmpty) {
      showBankNotice('Add an account first.');
      return;
    }
    final result = await showPlannedEditor(
      context,
      accounts: shownAccounts,
      cards: [
        for (final account in activeAccounts)
          if (account.isCard &&
              (!excluded.contains(account.key) || account.key == payment?.card))
            account,
      ],
      categories: categories,
      today: today,
      payment: payment,
    );
    if (result == null || !mounted) return;
    final db = widget.database;
    if (result.payment case final saved?) {
      db.savePlanned(saved);
    } else {
      db.deletePlanned(payment!.id!);
    }
    // Saving or deleting a detected subscription reviews it.
    if (payment?.id case final id? when newSubscriptions.contains(id)) {
      newSubscriptions.remove(id);
      db.setSetting('subscriptions.new', jsonEncode([...newSubscriptions]));
    }
    setState(() => planned = db.planned);
  }

  static const paidEntriesKey = 'planned.paid';

  /// Transactions the Pay button added or the user matched, by [Entry.id].
  Iterable<String> get paidEntries =>
      (jsonDecode(widget.database.setting(paidEntriesKey) ?? '[]') as List)
          .cast<String>();

  /// Adds a planned payment for each new subscription in the Subscriptions
  /// category and moves known ones past charges that have posted. A
  /// merchant is added once: deleting its planned payment keeps it away.
  void updateSubscriptions() {
    if (sampleMode) return;
    final db = widget.database;
    final known = <String>{
      for (final key in jsonDecode(db.setting('subscriptions.known') ?? '[]'))
        key as String,
    };
    final charges = <(Entry, String)>[];
    for (final entry in entries) {
      if (entry.pending || excluded.contains(entry.account.key)) {
        continue;
      }
      final value = classification(entry);
      if (value.kind == Kind.expense &&
          isSubscriptionCategory(value.category)) {
        charges.add((entry, value.category!));
      }
    }
    var changed = false;
    // Latest charge per merchant, to mark planned dates paid.
    final latest = <String, DateTime>{};
    final paid = {...paidEntries};
    for (final (entry, _) in charges) {
      if (paid.contains(entry.id)) continue; // Pay already moved it on
      final key = subscriptionKey(entry.account.key, entry.name);
      if (latest[key] case final date? when !entry.date.isAfter(date)) {
        continue;
      }
      latest[key] = entry.date;
    }
    for (final payment in planned) {
      final date = latest[subscriptionKey(payment.account, payment.name)];
      if (date == null || payment.kind != Kind.expense) continue;
      final done = paidThrough(payment, date);
      if (done > payment.done) {
        db.savePlanned(payment.withDone(done));
        changed = true;
      }
    }
    final found = findSubscriptions(
      charges,
      known: {
        ...known,
        for (final payment in planned)
          subscriptionKey(payment.account, payment.name),
      },
    );
    for (final (:key, :payment) in found) {
      newSubscriptions.add(db.savePlanned(payment));
      known.add(key);
      changed = true;
    }
    if (found.isNotEmpty) {
      db.setSetting('subscriptions.known', jsonEncode([...known]));
      db.setSetting('subscriptions.new', jsonEncode([...newSubscriptions]));
    }
    if (changed) setState(() => planned = db.planned);
  }

  /// What [updateSubscriptions] last looked at.
  Object? _subscriptionsFor;
  Object? _subscriptionsRules;
  int _subscriptionsEdits = -1;

  /// Runs [updateSubscriptions] after a frame whenever the transactions,
  /// edits or rules change.
  void checkSubscriptions() {
    if (identical(_subscriptionsFor, entries) &&
        _subscriptionsEdits == _editsVersion &&
        identical(_subscriptionsRules, rules)) {
      return;
    }
    _subscriptionsFor = entries;
    _subscriptionsEdits = _editsVersion;
    _subscriptionsRules = rules;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) updateSubscriptions();
    });
  }

  /// Moves [payment] past [count] occurrences; a one-time one is removed.
  void advancePlanned(PlannedPayment payment, int count) {
    final db = widget.database;
    if (payment.once) {
      db.deletePlanned(payment.id!);
    } else {
      db.savePlanned(payment.withDone(payment.done + count));
    }
  }

  /// Adds the transaction dated today and moves the schedule on. An
  /// untracked account starts being tracked.
  void payPlanned(PlannedPayment payment) {
    final account = plannedAccount(payment)!;
    final db = widget.database;
    ensureTracked([account.key, payment.card]);
    final id = db.saveManual(
      account: account.key,
      date: today,
      name: payment.name,
      cents: payment.cents,
      kind: payment.card == null ? payment.kind : Kind.cardPayment,
      category: payment.category,
      to: payment.card,
    );
    db.setSetting(paidEntriesKey, jsonEncode([...paidEntries, id]));
    advancePlanned(payment, 1);
    setState(() {
      manual = db.manualData;
      planned = db.planned;
    });
    showBankNotice('Added ${payment.name} to ${account.name}.');
  }

  static const notPaymentsKey = 'planned.notMatch';

  static String _matchKey(PlannedPayment payment, Entry entry) =>
      '${payment.id}|${entry.id}';

  /// The saved transaction to ask about for [payment]; see [likelyPayment].
  Entry? matchFor(PlannedPayment payment) {
    final paid = {...paidEntries};
    final refused = {
      ...jsonDecode(widget.database.setting(notPaymentsKey) ?? '[]') as List,
    };
    return likelyPayment(
      payment,
      entries,
      counted,
      skip: (entry) =>
          paid.contains(entry.id) ||
          refused.contains(_matchKey(payment, entry)),
    );
  }

  SafeToSpend? get safe {
    final planned = shownPlanned;
    return safeToSpend(
      shownAccounts.where((account) => account.currency == currency),
      planned,
      today,
      waiting: {
        for (final payment in planned)
          if (matchFor(payment) != null) payment.id!,
      },
    );
  }

  List<Widget> safeToSpendPage() => [
    if (safe case final safe?)
      SafeToSpendDetails(
        safe: safe,
        money: money,
        today: today,
        note:
            shownAccounts.any(
              (a) =>
                  a.bankId != null &&
                  a.currency == currency &&
                  (a.isCard || a.type == AccountType.chequing),
            )
            ? importedNote(importedOn)
            : null,
      ),
  ];

  /// Marks [payment] paid by [entry], or remembers that it isn't.
  void answerMatch(PlannedPayment payment, Entry entry, bool same) {
    final db = widget.database;
    if (same) {
      db.setSetting(paidEntriesKey, jsonEncode([...paidEntries, entry.id]));
      advancePlanned(payment, 1);
    } else {
      final refused =
          jsonDecode(db.setting(notPaymentsKey) ?? '[]') as List<dynamic>;
      db.setSetting(
        notPaymentsKey,
        jsonEncode([...refused, _matchKey(payment, entry)]),
      );
    }
    setState(() => planned = db.planned);
  }

  static const keptDuplicatesKey = 'duplicates.kept';

  List<dynamic> get keptDuplicates =>
      jsonDecode(widget.database.setting(keptDuplicatesKey) ?? '[]')
          as List<dynamic>;

  List<DuplicatePair> duplicatePairs() => findDuplicates(
    manual.entries.where((entry) => !excluded.contains(entry.account.key)),
    receipts: widget.database.alertReceipts,
    kept: {...keptDuplicates.cast<String>()},
  );

  Widget duplicateList() => DuplicatesPage(
    pairs: duplicatePairs(),
    receipts: widget.database.alertReceipts,
    // Only what the user saved: a guessed category isn't lost by deleting.
    details: (entry) => [
      ?entry.category,
      for (final split in splits[entry.id] ?? const <CategorySplit>[])
        split.category ?? 'Uncategorized',
      for (final tag in tagsOf(entry)) '#${tag.name}',
    ],
    money: money,
    onEdit: editTransaction,
    onDelete: deleteDuplicate,
    onKeepBoth: (pair) => setState(
      () => widget.database.setSetting(
        keptDuplicatesKey,
        jsonEncode([...keptDuplicates, duplicateKey(pair)]),
      ),
    ),
  );

  void reloadTracked() => setState(() {
    final db = widget.database;
    manual = db.manualData;
    entryTags = db.entryTags;
    splits = db.splits;
  });

  /// Deletes [gone] and offers Undo. If it had paid a planned payment, [kept]
  /// takes that over so it can't settle another date.
  void deleteDuplicate(Entry gone, Entry kept) {
    final db = widget.database;
    final paid = {...paidEntries};
    final moved = paid.contains(gone.id) && !paid.contains(kept.id);
    final putBack = db.deleteWithUndo(gone.id);
    if (moved) {
      db.setSetting(paidEntriesKey, jsonEncode([...paid, kept.id]));
    }
    reloadTracked();
    offerUndo('Deleted ${gone.name}.', () {
      try {
        putBack();
      } on Object {
        // Its account or tag was deleted meanwhile.
        showBankNotice('Couldn’t bring ${gone.name} back.');
        return;
      }
      if (moved) {
        db.setSetting(
          paidEntriesKey,
          jsonEncode([
            for (final id in paidEntries)
              if (id != kept.id) id,
          ]),
        );
      }
      reloadTracked();
    });
  }

  void offerUndo(String message, VoidCallback undo) =>
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 8),
            persist: false,
            content: Text(message),
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () {
                if (mounted) undo();
              },
            ),
          ),
        );

  void skipPlanned(PlannedPayment payment, [int count = 1]) {
    advancePlanned(payment, count);
    setState(() => planned = widget.database.planned);
  }

  void skipAllOverdue() {
    for (final payment in shownPlanned) {
      final late = overdueCount(payment, today);
      if (late > 0) advancePlanned(payment, late);
    }
    setState(() => planned = widget.database.planned);
  }

  Widget plannedTile(PlannedPayment payment, {bool actions = true}) {
    final account = plannedAccount(payment)!;
    final match = actions ? matchFor(payment) : null;
    return PlannedTile(
      key: Key('planned-${payment.id}'),
      payment: payment,
      amount: money(payment.cents, account.currency),
      accountName: payment.card == null
          ? account.name
          : '${account.name} to ${accountName(payment.card)}',
      style: styles.of(payment.category),
      today: today,
      onTap: () => editPlanned(payment),
      detected: newSubscriptions.contains(payment.id),
      onPay: actions ? () => payPlanned(payment) : null,
      onSkip: actions ? () => skipPlanned(payment) : null,
      match: match == null
          ? null
          : '${match.name}, ${money(match.cents, account.currency)} on '
                '${DateFormat.MMMd().format(match.date)}.',
      onMatch: match == null
          ? null
          : (same) => answerMatch(payment, match, same),
    );
  }

  /// The upcoming payment opened on Overview to pay or skip it.
  int? openPlanned;

  /// Overview's payments: those that need an answer now, and the rest of the
  /// next 30 days on one line each.
  ({List<Widget> now, List<Widget> later}) plannedSections() {
    if (sampleMode || period.month != currentMonth) {
      return (now: const [], later: const []);
    }
    final horizon = DateTime(today.year, today.month, today.day + 30);
    final now = <PlannedPayment>[];
    final later = <PlannedPayment>[];
    for (final payment in shownPlanned) {
      if (!payment.next.isAfter(today) || matchFor(payment) != null) {
        now.add(payment);
      } else if (!payment.next.isAfter(horizon)) {
        later.add(payment);
      }
    }
    final overdue = now.fold(0, (sum, p) => sum + overdueCount(p, today));
    void seeAll() => navigate(Screen.planned);
    return (
      now: [
        if (now.isNotEmpty) ...[
          const SizedBox(height: 24),
          sectionHeader(
            'Needs attention',
            action: overdue > 1
                ? 'Skip all overdue'
                : later.isEmpty
                ? 'See all'
                : null,
            onAction: overdue > 1 ? skipAllOverdue : seeAll,
          ),
          for (final payment in now) plannedTile(payment),
        ],
      ],
      later: [
        if (later.isNotEmpty) ...[
          const SizedBox(height: 12),
          collapsibleCard(
            key: 'upcoming',
            title: 'Upcoming payments',
            subtitle: [
              'Next: ${later.first.name}, '
                  '${DateFormat.MMMd().format(later.first.next)}',
              later.any((p) => newSubscriptions.contains(p.id))
                  ? 'new subscription to check'
                  : '${later.length} in 30 days',
            ].join(' · '),
            children: [
              for (final payment in later)
                if (payment.id == openPlanned)
                  plannedTile(payment)
                else
                  PlannedRow(
                    key: Key('upcoming-${payment.id}'),
                    payment: payment,
                    amount: money(
                      payment.cents,
                      plannedAccount(payment)!.currency,
                    ),
                    style: styles.of(payment.category),
                    today: today,
                    detected: newSubscriptions.contains(payment.id),
                    // The editor is where a detected one is checked.
                    onTap: newSubscriptions.contains(payment.id)
                        ? () => editPlanned(payment)
                        : () => setState(() => openPlanned = payment.id),
                  ),
              seeAllTile(seeAll),
            ],
          ),
        ],
      ],
    );
  }

  /// Settings › Planned payments: the balance after them, then every one.
  List<Widget> plannedList() {
    final horizon = DateTime(today.year, today.month, today.day + 30);
    final shown = shownPlanned;
    // Paying a shown card moves money inside the total.
    final cards = {
      for (final account in shownAccounts)
        if (account.isCard) account.key,
    };
    var income = 0;
    var spending = 0;
    for (final (:payment, date: _) in occurrencesThrough(shown, horizon)) {
      if (payment.kind == Kind.income) {
        income += payment.cents;
      } else if (!cards.contains(payment.card)) {
        spending += payment.cents;
      }
    }
    final balance = shownAccounts
        .where((a) => a.currency == currency)
        .fold<int>(0, (sum, a) => sum + a.balance);
    final hidden = planned.length - shown.length;
    return [
      PlannedBalance(
        now: money(balance),
        income: money(income),
        spending: money(spending),
        after: money(balance + income - spending),
        through: horizon,
      ),
      const SizedBox(height: 16),
      FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: c.inverse,
          foregroundColor: c.onInverse,
          minimumSize: const Size.fromHeight(48),
        ),
        icon: const Icon(Icons.add),
        label: const Text('Add planned payment'),
        onPressed: () => editPlanned(null),
      ),
      const SizedBox(height: 16),
      if (shown.isEmpty) const Text('No planned payments yet.'),
      for (final payment in shown) plannedTile(payment, actions: false),
      if (hidden > 0)
        Text(
          '$hidden more on hidden accounts or in other currencies.',
          style: TextStyle(color: c.muted),
        ),
    ];
  }

  Classification? ruleClassification(Entry entry) =>
      switch (entry.open ? matchRule(entry, rules) : null) {
        final rule? => Classification(rule.kind, rule.category),
        null => null,
      };

  Future<void> editRule(CategoryRule? rule) async {
    final result = await showRuleEditor(
      context,
      rule: rule,
      categories: categories,
    );
    if (result == null || !mounted) return;
    final db = widget.database;
    if (result.delete) {
      db.deleteRule(rule!.id);
    } else {
      db.saveRule(rule?.id, result.pattern, result.kind, result.category);
    }
    setState(() => rules = db.rules);
  }

  Widget ruleList() {
    final matches = <int, int>{};
    for (final entry in entries) {
      if (!entry.open ||
          edits.containsKey(entry.id) ||
          detected.containsKey(entry.id)) {
        continue;
      }
      if (matchRule(entry, rules) case final rule?) {
        matches.update(rule.id, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    return RulesPage(
      rules: rules,
      matches: matches,
      onEdit: editRule,
      onAdd: () => editRule(null),
    );
  }

  late Map<int, Tag> tags = widget.database.tags;

  /// Tag ids per [Entry.id].
  late Map<String, Set<int>> entryTags = widget.database.entryTags;

  /// Transactions shows only this tag when set.
  int? tagFilter;

  Iterable<Tag> tagsOf(Entry entry) => [
    for (final id in entryTags[entry.id] ?? const <int>{}) ?tags[id],
  ];

  /// Parts of transactions in other categories, by [Entry.id].
  late Map<String, List<CategorySplit>> splits = widget.database.splits;

  void saveSplits(String entryId, List<CategorySplit> parts) {
    widget.database.setSplits(entryId, parts);
    splits = widget.database.splits;
  }

  void saveTags(String entryId, Set<int> selected) {
    widget.database.setEntryTags(entryId, selected);
    entryTags = widget.database.entryTags;
  }

  /// Adds a tag from an editor; null if cancelled or the name is taken.
  Future<Tag?> createTag() async {
    final result = await showTagEditor(context);
    if (result == null || !mounted) return null;
    try {
      final id = widget.database.saveTag(
        null,
        result.name,
        result.color.toARGB32(),
      );
      setState(() => tags = widget.database.tags);
      return tags[id];
    } on SqliteException {
      showBankNotice('A tag named ${result.name} already exists.');
      return null;
    }
  }

  Future<void> editTag(Tag? tag) async {
    if (tag == null) {
      await createTag();
      return;
    }
    final result = await showTagEditor(context, tag: tag);
    if (result == null || !mounted) return;
    final db = widget.database;
    if (result.delete) {
      db.deleteTag(tag.id);
      if (tagFilter == tag.id) tagFilter = null;
    } else {
      try {
        db.saveTag(tag.id, result.name, result.color.toARGB32());
      } on SqliteException {
        showBankNotice('A tag named ${result.name} already exists.');
      }
    }
    setState(() {
      tags = db.tags;
      entryTags = db.entryTags;
    });
  }

  Widget tagList() => TagsPage(
    tags: tags.values.toList(),
    counts: {
      for (final id in tags.keys)
        id: entryTags.values.where((ids) => ids.contains(id)).length,
    },
    onEdit: editTag,
    onAdd: () => editTag(null),
  );

  /// Manual accounts and transactions, reread after each change.
  late BankData manual = widget.database.manualData;

  List<Account> get activeAccounts {
    if (sampleMode) return accounts;
    final tracked = {for (final account in manual.accounts) account.key};
    return [
      for (final account in bank.accounts)
        if (!tracked.contains(account.key)) account,
      ...manual.accounts,
    ];
  }

  /// Accounts a transaction can be entered on, tracked ones first so a new
  /// entry never defaults to an archived account. See [ensureTracked].
  List<Account> get entryAccounts {
    final tracked = {for (final account in manual.accounts) account.key};
    return [
      ...manual.accounts,
      for (final account in bank.accounts)
        if (!tracked.contains(account.key)) account,
    ];
  }

  /// Starts tracking any archived accounts in [keys] from their last imported
  /// balance. Transactions saved on an untracked account would not show.
  void ensureTracked(Iterable<String?> keys) {
    final archived = [
      for (final account in entryAccounts)
        if (!account.manual && keys.contains(account.key)) account,
    ];
    if (archived.isEmpty) return;
    for (final account in archived) {
      widget.database.trackArchivedAccount(
        account,
        account.balance,
        reportingNow,
      );
    }
    setState(() => manual = widget.database.manualData);
    showBankNotice(
      'Now tracking ${archived.map((a) => a.name).join(' and ')} from the '
      'last imported balance. Edit Starting balance if it has changed.',
    );
  }

  /// Connected and manual transactions, newest first. Built once per change
  /// so [detected]'s memo (keyed on this list) holds.
  List<Entry> get entries {
    if (sampleMode) return sample;
    if (!identical(_mergedBank, bank) || !identical(_mergedManual, manual)) {
      _merged = [...bank.entries, ...manual.entries]
        ..sort((a, b) => b.date.compareTo(a.date));
      _mergedBank = bank;
      _mergedManual = manual;
    }
    return _merged;
  }

  List<Entry> _merged = const [];
  BankData? _mergedBank;
  BankData? _mergedManual;
  List<String> get currencies =>
      {for (final account in activeAccounts) account.currency}.toList()..sort();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (manual.accounts.isNotEmpty) setWorkspace(false);
    loadBankHistory();
    unawaited(refreshBankAlerts());
    // Keeps the reminder scheduled after updates and time zone changes.
    if (reminderTime case final time?) {
      unawaited(widget.reminder!.schedule(time).catchError((Object _) {}));
    }
    unawaited(
      runAutoBackup().then((_) {
        if (mounted) warnBackupFailed();
      }),
    );
    LaunchActions.listen(requestLaunch);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      checkForUpdate();
      if (locked) unlock();
      LaunchActions.initial().then((request) {
        if (request != null && mounted) requestLaunch(request);
      });
    });
  }

  /// A request from a shortcut, the tile, the widget or the bank alert
  /// notification that waits for the app lock.
  String? pendingLaunch;

  void requestLaunch(String request) {
    final away = backgroundedAt;
    final relocking =
        lockOn &&
        away != null &&
        DateTime.now().difference(away) > const Duration(seconds: 60);
    if (locked || relocking) {
      pendingLaunch = request;
      return;
    }
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (!mounted) return;
        if (request == LaunchActions.alerts) {
          if (screen != Screen.settings) navigate(Screen.settings);
        } else if (LaunchActions.kindOf(request) case final kind?) {
          addManualTransaction(kind: kind);
        }
      })
      ..scheduleFrame();
  }

  /// Keeps the home-screen balance widget in step with this month. Amounts
  /// hidden in Settings, or behind the app lock, stay hidden there too.
  void updateHomeWidget() {
    if (month != currentMonth || customPeriod != null) return;
    if (sampleMode) {
      HomeWidgets.update((
        label: 'Margin',
        balance: '—',
        detail: 'Add an account to start',
      ));
      return;
    }
    final report = monthReport;
    final balanceAccounts = activeAccounts.where(
      (a) => a.currency == currency && !excluded.contains(a.key),
    );
    final balance = balanceAccounts.fold<int>(
      0,
      (total, a) => total + a.balance,
    );
    HomeWidgets.update((
      label: 'Total balance · $currency',
      balance: lockOn || hideBalance
          ? '••••'
          : balanceAccounts.isEmpty
          ? '—'
          : money(balance),
      detail: lockOn
          ? 'Open Margin to see this month'
          : hideIncome
          ? 'Spent ${money(report.spending)} this month'
          : 'In ${money(report.income)} · Out ${money(report.spending)} this month',
    ));
  }

  @override
  void dispose() {
    revealTimer?.cancel();
    searchController.dispose();
    reportController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    LaunchActions.stop();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      backgroundedAt ??= DateTime.now();
      unawaited(runAutoBackup());
    }
    if (state == AppLifecycleState.resumed) {
      // Relock only after a real absence: the share sheet, file picker and
      // the unlock prompt itself also send the app to the background.
      final away = backgroundedAt;
      backgroundedAt = null;
      if (lockOn &&
          !unlocking &&
          away != null &&
          DateTime.now().difference(away) > const Duration(seconds: 60)) {
        setState(() => locked = true);
        unlock();
      }
      warnBackupFailed();
      unawaited(refreshBankAlerts());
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

  void loadBankHistory() {
    try {
      final snapshot = widget.database.snapshot;
      importedOn = DateTime.tryParse(snapshot['lastImport'] as String? ?? '')
          ?.toLocal();
      final data = readBankData(
        snapshot,
        widget.reportingZone,
        overrides: accountOverrides,
        changes: widget.database.importedChanges,
      );
      bank = data;
      if (widget.database.refreshMirrors(data.entries)) {
        manual = widget.database.manualData;
      }
      if (data.accounts.isNotEmpty) setWorkspace(false);
    } on Object {
      historyError = 'Couldn’t read the saved bank history.';
    }
  }

  static const bankAlertRulesKey = 'bankAlert.rules';

  late List<BankAlertRule> bankAlertRules = [
    for (final row in jsonDecode(
      widget.database.setting(bankAlertRulesKey) ?? '[]',
    ))
      BankAlertRule.fromJson(row as Map<String, dynamic>),
  ];

  Future<void> manageBankAlertRules() async {
    final current = alertStatus;
    if (current == null) return;
    try {
      final apps = await widget.bankAlerts!.apps();
      if (!mounted || locked) return;
      final rules = await editBankAlertRules(
        context,
        rules: bankAlertRules,
        accounts: entryAccounts,
        sources: {
          for (final source in current.apps)
            source: apps[source] ?? bankAppNames[source] ?? source,
          if (current.smsSender.isNotEmpty)
            'SMS · ${current.smsSender}': 'SMS · ${current.smsSender}',
        },
      );
      if (rules == null || !mounted) return;
      ensureTracked([
        for (final rule in rules)
          if (!bankAlertRules.contains(rule)) rule.account,
      ]);
      widget.database.setSetting(bankAlertRulesKey, jsonEncode(rules));
      bankAlertRules = rules;
      await refreshBankAlerts();
    } on Exception {
      if (mounted) showBankNotice('Couldn’t save the auto-add rules.');
    }
  }

  DateTime alertReportingDate(DateTime time) => widget.reportingZone == null
      ? time
      : tz.TZDateTime.from(time, widget.reportingZone!);

  /// A transaction in [existing] that [alert] may repeat: the same amount
  /// and direction on [account], and close enough by [mayRepeat].
  Entry? recorded(
    BankAlert alert,
    Iterable<Entry> existing,
    String account,
    int cents,
    DateTime date, {
    required bool outgoing,
  }) {
    final receipts = widget.database.alertReceipts;
    return existing
        .where(
          (entry) =>
              entry.account.key == account &&
              entry.kind != Kind.adjustment &&
              entry.cents == cents &&
              signedAmount(entry).isNegative == outgoing &&
              mayRepeat(alert, date, entry, receipts[entry.id]),
        )
        .firstOrNull;
  }

  /// Asks before saving an alert that looks already recorded, such as the
  /// second alert for a transfer whose two sides were saved together.
  Future<bool> confirmNotRecorded(BankAlert alert, ManualEdit result) async {
    Entry? find(String account, bool outgoing) => recorded(
      alert,
      entries,
      account,
      result.cents,
      result.date!,
      outgoing: outgoing,
    );
    final match =
        find(
          result.account,
          result.kind == Kind.expense || result.kind == Kind.transfer,
        ) ??
        (result.to == null ? null : find(result.to!, false));
    if (match == null) return true;
    final sure = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Already recorded?'),
        content: Text(
          '${match.account.name} has ${match.name} for '
          '${money(match.cents, match.account.currency)} on '
          '${DateFormat.MMMd().format(match.date)}. If this is the same one, '
          'cancel and dismiss the alert.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Add anyway'),
          ),
        ],
      ),
    );
    return sure ?? false;
  }

  /// What to call the merchant in [alert]: the name the user last gave it, or
  /// a tidier form of the bank's. Renames follow the bank's own text, so one
  /// DoorDash restaurant's name doesn't spread to the others.
  String alertName(BankAlert alert, Iterable<Entry> existing) {
    final name = tidyMerchant(alert.description);
    if (!namesMerchant(alert.description)) return name;
    final receipts = widget.database.alertReceipts;
    Entry? last;
    for (final entry in existing) {
      if (receipts[entry.id]?['name'] case final String original
          when merchantKey(original) == merchantKey(alert.description) &&
              entry.name != original &&
              namesMerchant(entry.name) &&
              entry.name != entry.category &&
              (last == null || !entry.date.isBefore(last.date))) {
        last = entry;
      }
    }
    return last?.name ?? name;
  }

  /// Drops [alert] when another app already reported the same purchase, on
  /// [account] or, when that is null, on any shown one.
  bool mergeAlert(BankAlert alert, List<Entry> existing, {String? account}) {
    final db = widget.database;
    final receipts = db.alertReceipts;
    final merged = db.mergedAlerts;
    for (final entry in existing) {
      final receipt = receipts[entry.id];
      final currency = entry.account.currency;
      if (receipt != null &&
          entry.kind == Kind.expense &&
          (account == null
              ? !excluded.contains(entry.account.key)
              : entry.account.key == account) &&
          (alert.currency == null || alert.currency == currency) &&
          samePurchase(alert, receipt) &&
          entry.cents == minorUnits(alert.amount, currency) &&
          !merged.contains((entry.id, alert.source))) {
        db.mergeBankAlert(alert.id, alert.source, entry.id);
        return true;
      }
    }
    return false;
  }

  /// Offers to save the next alerts like [alert] without review, now that the
  /// user saved it on [account]. False when there is nothing to offer.
  bool offerAutoAdd(BankAlert alert, String account) {
    final suffix = alert.accountSuffix;
    bool same(BankAlertRule rule) =>
        rule.source == alert.source && rule.suffix == suffix;
    if (suffix == null ||
        !alert.certain ||
        alert.movement != null ||
        bankAlertRules.any(
          (rule) =>
              same(rule) &&
              (rule.useAlertDate ||
                  rule.account != account ||
                  alert.postedDate != null),
        )) {
      return false;
    }
    final name = manual.accounts
        .where((a) => a.key == account)
        .firstOrNull
        ?.name;
    if (name == null) return false;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 10),
        content: Text(
          'Save the next ${bankAppNames[alert.source] ?? alert.source} alerts '
          'for ••$suffix to $name automatically?',
        ),
        action: SnackBarAction(
          label: 'Automate',
          onPressed: () {
            if (!mounted) return;
            bankAlertRules = [
              ...bankAlertRules.where((rule) => !same(rule)),
              BankAlertRule(
                source: alert.source,
                suffix: suffix,
                account: account,
                // Later alerts already waiting are saved too.
                since: alert.time,
                useAlertDate: true,
              ),
            ];
            widget.database.setSetting(
              bankAlertRulesKey,
              jsonEncode(bankAlertRules),
            );
            unawaited(refreshBankAlerts());
          },
        ),
      ),
    );
    return true;
  }

  bool autoAddBankAlert(
    BankAlert alert,
    BankAlertStatus current,
    List<Entry> existing,
  ) {
    if (!current.allowed ||
        !(current.apps.contains(alert.source) ||
            (current.smsSender.isNotEmpty &&
                alert.source == 'SMS · ${current.smsSender}'))) {
      return false;
    }
    if (!alert.certain || alert.movement != null) return false;
    // Wallet may show a phone-only number, so its alert needn't be linked to
    // recognize a purchase the bank reported.
    if (alert.source == googleWallet &&
        !bankAlertRules.any(
          (rule) =>
              rule.source == alert.source && rule.suffix == alert.accountSuffix,
        )) {
      return mergeAlert(alert, existing);
    }
    final matches = bankAlertRules.where((rule) => rule.recognizes(alert));
    if (matches.length != 1) return false;
    final rule = matches.single;
    final account = manual.accounts
        .where((a) => a.key == rule.account)
        .firstOrNull;
    if (account == null ||
        excluded.contains(account.key) ||
        (alert.currency != null && alert.currency != account.currency)) {
      return false;
    }
    final date = alert.postedDate ?? alertReportingDate(alert.time);
    final now = reportingNow;
    if (DateTime(
      date.year,
      date.month,
      date.day,
    ).isAfter(DateTime(now.year, now.month, now.day))) {
      return false;
    }
    if (mergeAlert(alert, existing, account: account.key)) return true;
    final cents = minorUnits(alert.amount, account.currency);
    if (cents <= 0 ||
        recorded(
              alert,
              existing,
              account.key,
              cents,
              date,
              outgoing: alert.kind == Kind.expense,
            ) !=
            null) {
      return false;
    }
    final db = widget.database;
    final name = alertName(alert, existing);
    db.acceptBankAlert(alert.id, () {
      final id = db.saveManual(
        account: account.key,
        date: date,
        name: name,
        cents: cents,
        kind: alert.kind,
      );
      existing.add(Entry(id, account, date, name, cents, alert.kind));
      return id;
    }, receipt: alert.receipt);
    return true;
  }

  Future<void> refreshBankAlerts() async {
    final importer = widget.bankAlerts;
    if (importer == null || refreshingAlerts) return;
    refreshingAlerts = true;
    try {
      final current = await importer.status();
      if (!mounted) return;
      final db = widget.database;
      final entries = [...bank.entries, ...manual.entries];
      final accepted = <String>[];
      var remaining = current.alerts.reversed.toList();
      var added = false;
      var failed = false;
      // A saved alert can settle one before it, such as Wallet's for a
      // purchase the bank reports a moment later.
      for (var again = true; again;) {
        again = false;
        final waiting = <BankAlert>[];
        for (final alert in remaining) {
          if (db.hasAcceptedAlert(alert.id)) {
            accepted.add(alert.id);
            continue;
          }
          try {
            if (!reviewingAlert && autoAddBankAlert(alert, current, entries)) {
              accepted.add(alert.id);
              added = again = true;
              continue;
            }
          } on Exception {
            failed = true;
          }
          waiting.add(alert);
        }
        remaining = waiting;
      }
      setState(() {
        if (added) manual = db.manualData;
        alertStatus = (
          allowed: current.allowed,
          notify: current.notify,
          apps: current.apps,
          smsSender: current.smsSender,
          alerts: remaining.reversed.toList(),
        );
        alertError = failed
            ? 'Some alerts couldn’t be saved automatically.'
            : null;
      });
      for (final id in accepted) {
        try {
          await importer.dismiss(id);
        } on Exception {
          // The receipt prevents another write if clearing the inbox fails.
        }
      }
    } on Exception {
      if (mounted) {
        setState(() => alertError = 'The bank alert inbox is unavailable.');
      }
    } finally {
      refreshingAlerts = false;
    }
  }

  Future<void> chooseAlertSources() async {
    final current = alertStatus;
    if (current == null) return;
    final importer = widget.bankAlerts!;
    try {
      final apps = await importer.apps();
      if (!mounted || locked) return;
      final sources = await pickBankAlertSources(context, apps, current);
      if (sources == null || !mounted) return;
      await importer.setSources(sources.apps, sources.smsSender);
      await refreshBankAlerts();
    } on Exception {
      if (mounted) showBankNotice('Couldn’t save the alert sources.');
    }
  }

  Future<void> setAlertNotifications(bool on) async {
    try {
      if (on && !(await widget.reminder?.allow() ?? false)) {
        if (mounted) {
          showBankNotice(
            'Notifications are off for Margin. Allow them in Android '
            'settings first.',
          );
        }
        return;
      }
      await widget.bankAlerts!.setNotify(on);
      await refreshBankAlerts();
    } on Exception {
      if (mounted) showBankNotice('Couldn’t change the notification setting.');
    }
  }

  Future<void> openAlertAccess() async {
    try {
      await widget.bankAlerts!.settings();
    } on Exception {
      if (mounted) showBankNotice('Couldn’t open Android notification access.');
    }
  }

  Future<void> openAppInfo() async {
    try {
      await widget.bankAlerts!.appInfo();
    } on Exception {
      if (mounted) showBankNotice('Couldn’t open Android app info.');
    }
  }

  Future<void> dismissAlert(BankAlert alert) async {
    try {
      await widget.bankAlerts!.dismiss(alert.id);
      if (!mounted) return;
      final status = alertStatus;
      if (status != null) {
        setState(
          () => alertStatus = (
            allowed: status.allowed,
            notify: status.notify,
            apps: status.apps,
            smsSender: status.smsSender,
            alerts: status.alerts.where((item) => item.id != alert.id).toList(),
          ),
        );
      }
      await refreshBankAlerts();
    } on Exception {
      if (mounted) showBankNotice('Couldn’t clear the alert from the inbox.');
    }
  }

  Future<void> reviewBankAlert(BankAlert alert) async {
    if (reviewingAlert) return;
    reviewingAlert = true;
    try {
      List<Account> alertAccounts() => entryAccounts
          .where(
            (account) =>
                alert.currency == null || account.currency == alert.currency,
          )
          .toList();
      var targets = alertAccounts();
      if (targets.isEmpty) {
        final create = await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: const Text('Add an account for this alert'),
            content: Text(
              'Set up an account${alert.currency == null ? '' : ' in ${alert.currency}'} '
              'to track these transactions. Use its opening balance before the '
              'first alert you plan to save.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('Add account'),
              ),
            ],
          ),
        );
        if (create != true || !mounted) return;
        await addAccount(currencyHint: alert.currency);
        if (!mounted) return;
        targets = alertAccounts();
        if (targets.isEmpty) return;
      }
      final date = alert.postedDate ?? alertReportingDate(alert.time);
      // The account an auto-add rule links to these digits, if any.
      final linked = targets
          .where(
            (account) => bankAlertRules.any(
              (rule) =>
                  rule.account == account.key &&
                  rule.source == alert.source &&
                  rule.suffix == alert.accountSuffix,
            ),
          )
          .firstOrNull;
      final incoming = alert.kind != Kind.expense;
      final moving = alert.movement == 'card' || alert.movement == 'own';
      Account? from = linked;
      Account? to;
      if (moving) {
        // A payment always ends on the card, whichever bank reports it.
        final linkedIsTo = alert.movement == 'card'
            ? linked?.isCard ?? false
            : incoming;
        to = linkedIsTo ? linked : null;
        from = linkedIsTo ? null : linked;
        final shown = targets.where((a) => !excluded.contains(a.key));
        final cards = shown.where((a) => a.isCard);
        if (alert.movement == 'card' && cards.length == 1) {
          to ??= cards.single;
        }
        final senders = shown.where(
          (a) =>
              a.key != to?.key &&
              !a.isCard &&
              (to == null || a.currency == to.currency),
        );
        from ??=
            senders.where((a) => a.type == AccountType.chequing).firstOrNull ??
            senders.where((a) => a.type != AccountType.other).firstOrNull;
      }
      final name = alertName(alert, entries);
      final suggested = moving ? null : suggestFor(name, alert.kind);
      final result = await showManualEntrySheet(
        context,
        accounts: targets,
        categories: categories,
        tags: tags.values.toList(),
        onCreateTag: createTag,
        today: reportingNow,
        initialKind: moving
            ? Kind.transfer
            // A transfer or payment has no Income or Refund choice.
            : alert.movement != null
            ? alert.kind
            : suggested?.kind ?? alert.kind,
        initialCategory: suggested?.category,
        initialAccount: from,
        initialTo: to,
        alert: (
          movement: alert.movement != null,
          certain: alert.certain,
          text: alert.text,
          name: name,
          amount: alert.amount,
          date: date,
          currency: alert.currency,
        ),
      );
      if (result == null || !mounted) return;
      if (!await confirmNotRecorded(alert, result) || !mounted) return;
      ensureTracked([result.account, result.to]);
      final db = widget.database;
      var id = '';
      db.acceptBankAlert(
        alert.id,
        () => id = writeManual(null, result),
        receipt: alert.receipt,
      );
      setState(() {
        manual = db.manualData;
        entryTags = db.entryTags;
        if (sampleMode) setWorkspace(false);
      });
      if (result.kind != Kind.expense ||
          alert.kind != Kind.expense ||
          !offerAutoAdd(alert, result.account)) {
        offerRuleFor(id);
      }
      await dismissAlert(alert);
    } on Exception {
      if (mounted) {
        showBankNotice('Couldn’t save the alert. It is still in the inbox.');
      }
    } finally {
      reviewingAlert = false;
    }
  }

  void setWorkspace(bool sampleData) {
    sampleMode = sampleData;
    accountFilter = null;
    reportLine = null;
    reviewOnly = false;
    customPeriod = null;
    month = currentMonth;
    if (currencies.isNotEmpty && !currencies.contains(currency)) {
      currency = currencies.first;
    }
  }

  void showBankNotice(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  late final List<String> categories = widget.database.categories;

  /// Account renames and types by [Account.key]; see [readBankData].
  late final Map<String, dynamic> accountOverrides =
      widget.database.accountOverrides;

  /// Accounts switched off in Settings › Accounts: hidden everywhere.
  late final Set<String> excluded = widget.database.hidden;
  late final Map<String, Classification> edits = widget.database.edits;

  /// Transfers and card payments found in unedited transactions; they count
  /// right away and stay in Needs review until confirmed. Recomputed when
  /// the transactions or edits change.
  Map<String, Classification> get detected {
    if (!identical(_detectedFor, entries) || _detectedEdits != _editsVersion) {
      // Only connected accounts: manual transfers are entered as such.
      _detected = detectTransfers(
        entries.where((entry) => !entry.account.manual),
        skip: edits.keys.toSet(),
        hidden: excluded,
      );
      _detectedFor = entries;
      _detectedEdits = _editsVersion;
    }
    return _detected;
  }

  /// Categories learned from the user's choices per merchant, for
  /// transactions no choice, detected transfer or rule covers. They count
  /// right away and stay in Needs review until confirmed.
  Map<String, ({Classification value, int samples})> get learned {
    if (!identical(_learnedFor, entries) ||
        _learnedEdits != _editsVersion ||
        !identical(_learnedRules, rules)) {
      final found = detected;
      _learned = learnCategories(
        entries,
        edits,
        skip: (entry) =>
            found.containsKey(entry.id) || matchRule(entry, rules) != null,
      );
      _learnedFor = entries;
      _learnedEdits = _editsVersion;
      _learnedRules = rules;
    }
    return _learned;
  }

  Map<String, ({Classification value, int samples})> _learned = const {};
  Object? _learnedFor;
  Object? _learnedRules;
  int _learnedEdits = -1;

  Map<String, Classification> _detected = const {};
  Object? _detectedFor;
  int _detectedEdits = -1;
  int _editsVersion = 0;

  late final CategoryStyles styles = CategoryStyles(
    widget.database,
    categories,
  );

  /// Colors for the current light or dark theme.
  IvyColors get c => context.ivy;

  Screen screen = Screen.overview;

  /// Screens to return to from Settings, Categories and the chart.
  final List<Screen> backStack = [];
  bool get onTab => screen.index <= Screen.accounts.index;
  String currency = 'CAD';
  ReportLine? reportLine;
  bool compactHeader = false;

  /// Which side new totals slide in from after a month change: -1 left
  /// (an earlier month), 1 right.
  int slideFrom = 1;
  Account? accountFilter;
  bool reviewOnly = false;

  String money(int cents, [String? code]) {
    return NumberFormat.simpleCurrency(name: code ?? currency)
        .format(cents / math.pow(10, currencyDigits(code ?? currency)));
  }

  /// A manual transaction's own row is its classification; bank
  /// transactions use the user's edit, then detection, then the import.
  /// The row itself decides on a tracked account, unless it is still
  /// [Entry.open].
  Classification classification(Entry entry) {
    final value = _classify(entry);
    final parts = splits[entry.id];
    return parts == null || !spending(value)
        ? value
        : Classification(
            value.kind,
            value.category,
            counterpart: value.counterpart,
            pair: value.pair,
            splits: parts,
          );
  }

  Classification _classify(Entry entry) =>
      edits[entry.id] ??
      detected[entry.id] ??
      ruleClassification(entry) ??
      learned[entry.id]?.value ??
      Classification(
        entry.kind,
        entry.suggestion == Kind.refund ? null : entry.category,
        counterpart: entry.counterpart,
        pair: entry.pair,
      );

  /// What totals count [entry] as: its [classification], except that paying a
  /// hidden or deleted card is spending, because the card's purchases aren't
  /// counted.
  Classification counted(Entry entry) {
    final value = classification(entry);
    return value.kind == Kind.cardPayment &&
            (value.counterpart == null ||
                excluded.contains(value.counterpart)) &&
            signedAmount(entry) < 0
        ? Classification(
            Kind.expense,
            null,
            counterpart: value.counterpart,
            pair: value.pair,
          )
        : value;
  }

  /// The type and category rules or past choices give a transaction that
  /// isn't saved yet.
  Classification? suggestFor(String name, Kind kind) {
    final probe = Entry(
      'new',
      const Account('', '', 0, Icons.abc, manualId: 'new'),
      today,
      name,
      1,
      kind,
    );
    return ruleClassification(probe) ??
        learnCategories([...entries, probe], edits)[probe.id]?.value;
  }

  bool needsReview(Entry entry) {
    final value = classification(entry);
    return value.kind == Kind.inflow ||
        (value.kind == Kind.expense && value.category == null) ||
        value.splits.any((split) => split.category == null) ||
        (entry.suggestion != null && !edits.containsKey(entry.id)) ||
        (detected.containsKey(entry.id) && !edits.containsKey(entry.id)) ||
        (learned.containsKey(entry.id) && !edits.containsKey(entry.id));
  }

  List<Account> get shownAccounts => [
    for (final account in activeAccounts)
      if (!excluded.contains(account.key)) account,
  ];

  List<Entry> get visibleMonth => entries
      .where(
        (entry) =>
            !excluded.contains(entry.account.key) &&
            period.contains(entry.date) &&
            entry.account.currency == currency,
      )
      .toList();

  MonthlyReport get monthReport => MonthlyReport(
    entries,
    period: period,
    currency: currency,
    excluded: excluded,
    classify: counted,
  );

  /// 1 when the last move pushed a page, -1 when it went back, 0 for tabs.
  int pageMove = 0;

  void navigate(Screen target, {ReportLine? line, Account? account}) {
    if (target == Screen.settings) unawaited(refreshBankAlerts());
    setState(() {
      pageMove = 0;
      // Leaving a pushed screen (or opening one) keeps a way back; tabs reset.
      if (!onTab || target.index > Screen.accounts.index) {
        backStack.add(screen);
        pageMove = 1;
      }
      screen = target;
      reportLine = line;
      accountFilter = account;
      if (account != null) currency = account.currency;
      reviewOnly = false;
    });
  }

  /// Pages slide in from the right and leave the way they came; tabs
  /// cross-fade.
  Widget pageTransition(Widget page) => AnimatedSwitcher(
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 380),
    reverseDuration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 260),
    switchInCurve: Curves.easeOutQuart,
    switchOutCurve: Curves.easeInCubic,
    layoutBuilder: (current, previous) =>
        Stack(fit: StackFit.expand, children: [...previous, ?current]),
    transitionBuilder: (child, animation) {
      final incoming = child.key == ValueKey(screen);
      // Pushing: the new page comes from the right, the old drifts left.
      // Going back: the reverse.
      final top = incoming == pageMove > 0;
      final dx = (incoming ? pageMove : -pageMove) * (top ? 0.25 : 0.08);
      return FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween(
            begin: Offset(dx, 0),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      );
    },
    child: KeyedSubtree(key: ValueKey(screen), child: page),
  );

  void goBack() {
    if (backStack.isEmpty) return;
    setState(() {
      pageMove = -1;
      screen = backStack.removeLast();
    });
  }

  /// Saves [value] for [entry]. A transfer or card payment also links the
  /// matching transaction on the other account; changing a linked
  /// transaction to anything else releases its partner.
  Future<void> saveEdit(Entry entry, Classification value) async {
    final before = classification(entry);
    var saved = value;
    Entry? linked;
    final linking =
        value.kind == Kind.transfer || value.kind == Kind.cardPayment;
    final db = widget.database;
    final toManual = activeAccounts.any(
      (a) => a.key == value.counterpart && a.manual,
    );
    setState(() {
      if (before.pair case final oldPair?
          when !linking || value.counterpart != before.counterpart) {
        final partner = edits[oldPair];
        if (partner?.pair == entry.id) edits.remove(oldPair);
        if (BudgetDb.rowId(oldPair) != null) db.deleteManual(oldPair);
      }
      if (linking && toManual) {
        // The manual side is created here and mirrors this transaction.
        final mirror = db.saveManual(
          id:
              BudgetDb.rowId(before.pair ?? '') != null &&
                  before.counterpart == value.counterpart
              ? before.pair
              : null,
          kind: value.kind,
          account: value.counterpart!,
          date: entry.date,
          name: entry.name,
          cents: entry.cents,
          outgoing: signedAmount(entry) > 0,
        );
        db.linkMirror(mirror, entry, outgoing: signedAmount(entry) > 0);
        saved = Classification(
          value.kind,
          null,
          counterpart: value.counterpart,
          pair: mirror,
        );
        manual = db.manualData;
      } else if (linking && value.counterpart != null) {
        final taken = {
          for (final MapEntry(:key, value: c) in edits.entries)
            if (c.pair != null && c.pair != entry.id) key,
        };
        linked = before.counterpart == value.counterpart && before.pair != null
            ? entries.where((e) => e.id == before.pair).firstOrNull
            : findPartner(entry, value.counterpart!, entries, taken: taken);
        if (linked case final partner?) {
          saved = Classification(
            value.kind,
            null,
            counterpart: value.counterpart,
            pair: partner.id,
          );
          edits[partner.id] = Classification(
            value.kind,
            null,
            counterpart: entry.account.key,
            pair: entry.id,
          );
        }
      }
      edits[entry.id] = saved;
      _editsVersion++;
    });
    await persistEdits();
    if (linked case final partner? when mounted) {
      showBankNotice('Also linked ${partner.name} on ${partner.account.name}.');
    }
    offerRule(entry, saved);
  }

  /// Offers a rule once the user has made the same choice for a merchant twice.
  void offerRule(Entry entry, Classification saved) {
    final pattern = ruleToOffer(entry, saved, entries, edits);
    if (pattern != null &&
        mounted &&
        matchRule(entry, rules) == null &&
        !rules.any((rule) => rule.pattern.toLowerCase() == pattern)) {
      final label = saved.kind == Kind.income
          ? 'Income'
          : saved.kind == Kind.refund
          ? 'refunds in ${saved.category}'
          : saved.category;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 8),
          content: Text('Always put “$pattern” in $label?'),
          action: SnackBarAction(
            label: 'Make rule',
            onPressed: () {
              widget.database.saveRule(
                null,
                pattern,
                saved.kind,
                saved.category,
              );
              setState(() => rules = widget.database.rules);
            },
          ),
        ),
      );
    }
  }

  Future<void> persistEdits() async {
    _editsVersion++;
    widget.database.saveEdits(edits);
  }

  @override
  Widget build(BuildContext context) {
    if (locked) return lockScreen();
    checkSubscriptions();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      updateHomeWidget();
      updateBillReminders();
      checkBudgets();
    });
    final background = c.glass ? Colors.transparent : c.canvas;
    final foreground = c.ink;
    return PopScope(
      canPop: backStack.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) goBack();
      },
      child: Privacy(
        masked: {
          if (hideBalance && !revealed) Secret.balance,
          if (hideIncome && !revealed) Secret.income,
        },
        onReveal: reveal,
        shown: {
          if (hideBalance && revealed) Secret.balance,
          if (hideIncome && revealed) Secret.income,
        },
        onHide: hideAgain,
        child: glassBackdrop(
          Scaffold(
            // Liquid Glass: pages scroll on under the frosted tab bar.
            extendBody: c.glass,
            backgroundColor: background,
            appBar: AppBar(
              backgroundColor: background,
              foregroundColor: foreground,
              surfaceTintColor: Colors.transparent,
              leading: backStack.isEmpty ? null : BackButton(onPressed: goBack),
              title: Text(
                switch (screen) {
                  Screen.settings => 'Settings',
                  Screen.categories => 'Categories',
                  Screen.chart => 'Spending by category',
                  Screen.transactions => 'Transactions',
                  Screen.accountSettings => 'Accounts',
                  Screen.tags => 'Tags',
                  Screen.rules => 'Rules',
                  Screen.planned => 'Planned payments',
                  Screen.budgets => 'Budgets',
                  Screen.reports => 'Reports',
                  Screen.safeToSpend => 'Safe to spend',
                  Screen.duplicates => 'Find duplicates',
                  _ => 'Margin',
                },
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: foreground,
                ),
              ),
              actions: [
                if (sampleMode && onTab)
                  const Padding(
                    padding: EdgeInsets.only(right: 4),
                    child: Chip(label: Text('Sample data')),
                  ),
                if (onTab)
                  IconButton(
                    tooltip: 'Reports',
                    icon: const Icon(Icons.bar_chart_rounded),
                    onPressed: () => navigate(Screen.reports),
                  ),
                if (onTab)
                  IconButton(
                    tooltip: 'Settings',
                    icon: const Icon(Icons.settings_outlined),
                    onPressed: () => navigate(Screen.settings),
                  ),
                const SizedBox(width: 8),
              ],
            ),
            body: SafeArea(
              bottom: !c.glass,
              child: pageTransition(switch (screen) {
                Screen.overview => overview(),
                Screen.chart => chart(),
                _ => ListView(
                  key: ValueKey(screen),
                  padding: EdgeInsets.fromLTRB(20, 12, 20, listEnd),
                  children: switch (screen) {
                    Screen.transactions => transactions(),
                    Screen.settings => [settings()],
                    Screen.categories => [categoryList()],
                    Screen.accountSettings => [accountSettings()],
                    Screen.tags => [tagList()],
                    Screen.rules => [ruleList()],
                    Screen.planned => plannedList(),
                    Screen.budgets => budgetList(),
                    Screen.reports => reportList(),
                    Screen.safeToSpend => safeToSpendPage(),
                    Screen.duplicates => [duplicateList()],
                    _ => accountList(),
                  },
                ),
              }),
            ),
            floatingActionButtonLocation: const TabBarButtonLocation(),
            floatingActionButton: !onTab || backStack.isNotEmpty
                ? null
                : AddButton(
                    actions: const [
                      (
                        label: 'Expense',
                        icon: Icons.north_east_rounded,
                        color: ivyRed,
                      ),
                      (
                        label: 'Income',
                        icon: Icons.south_west_rounded,
                        color: ivyGreen,
                      ),
                      (
                        label: 'Transfer',
                        icon: Icons.swap_horiz_rounded,
                        color: Color(0xff2f80ed),
                      ),
                    ],
                    onSelected: (index) => addManualTransaction(
                      kind: [Kind.expense, Kind.income, Kind.transfer][index],
                    ),
                  ),
            bottomNavigationBar: !onTab || backStack.isNotEmpty
                ? null
                : tabBar(
                    NavigationBar(
                      selectedIndex: screen.index,
                      onDestinationSelected: (index) {
                        backStack.clear();
                        navigate(Screen.values[index]);
                      },
                      destinations: const [
                        NavigationDestination(
                          icon: Icon(Icons.home_outlined),
                          selectedIcon: Icon(Icons.home_rounded),
                          label: 'Overview',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.account_balance_wallet_outlined),
                          selectedIcon: Icon(Icons.account_balance_wallet),
                          label: 'Accounts',
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  /// The tab bar as it is, or as a floating glass pane.
  Widget tabBar(Widget bar) => c.glass
      ? SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Glass(radius: tabBarHeight / 2, child: bar),
        )
      : bar;

  /// Space after the last row. Glass pages run on under the floating tab bar
  /// and the system bar, so it clears those too.
  double get listEnd => !c.glass
      ? 32
      : 32 +
            math.max(MediaQuery.paddingOf(context).bottom, 12) +
            (onTab && backStack.isEmpty ? tabBarHeight : 0);

  Widget glassBackdrop(Widget page) =>
      c.glass ? GlassBackdrop(child: page) : page;

  Widget title(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      text,
      style: TextStyle(fontSize: 28, fontWeight: FontWeight.w600, color: c.ink),
    ),
  );

  DateTime get earliestMonth {
    if (sampleMode) return DateTime(currentMonth.year, currentMonth.month - 2);
    if (entries.isEmpty) return currentMonth;
    return monthOf(entries.last.date, startDay);
  }

  /// Months back to the first transaction, plus last N days, all time and
  /// a custom range.
  Future<void> pickMonth() async {
    final months = [
      for (
        var option = currentMonth;
        !option.isBefore(earliestMonth);
        option = DateTime(option.year, option.month - 1)
      )
        option,
    ];
    final today = this.today;
    final presets = [
      Period.lastDays(30, today),
      Period.lastDays(90, today),
      Period.all,
    ];
    final picked = await showDialog<Object>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: const Text('Choose period'),
        children: [
          for (final (index, preset) in presets.indexed)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialog, preset),
              child: Text(['Last 30 days', 'Last 90 days', 'All time'][index]),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialog, 'custom'),
            child: const Text('Custom range…'),
          ),
          const Divider(),
          for (final option in months)
            Semantics(
              selected: customPeriod == null && option == month,
              child: SimpleDialogOption(
                onPressed: () => Navigator.pop(dialog, option),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        Period.month(option, startDay: startDay).label,
                      ),
                    ),
                    if (customPeriod == null && option == month)
                      Icon(
                        Icons.check,
                        color: Theme.of(context).colorScheme.primary,
                        size: 20,
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    if (picked == 'custom') {
      final range = await showDateRangePicker(
        context: context,
        firstDate: DateTime(earliestMonth.year - 1),
        lastDate: DateTime(today.year + 1, 12, 31),
        initialDateRange: period.isAll
            ? null
            : DateTimeRange(start: period.from, end: period.last),
      );
      if (range == null || !mounted) return;
      setState(() => customPeriod = Period.range(range.start, range.end));
      return;
    }
    setState(() {
      if (picked case final Period chosen) {
        customPeriod = chosen;
      } else {
        customPeriod = null;
        slideFrom = (picked as DateTime).isBefore(month) ? -1 : 1;
        month = picked;
      }
    });
  }

  Future<void> pickStartDay() async {
    final picked = await showDialog<int>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: const Text('Month starts on'),
        children: [
          for (var day = 1; day <= 28; day++)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialog, day),
              child: Row(
                children: [
                  Expanded(child: Text(dayLabel(day))),
                  if (day == startDay)
                    Icon(
                      Icons.check,
                      color: Theme.of(context).colorScheme.primary,
                      size: 20,
                    ),
                ],
              ),
            ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    widget.database.startDay = picked;
    setState(() {
      startDay = picked;
      month = currentMonth;
    });
  }

  /// Month and currency controls; [compactLine] fades in on the Overview
  /// header once the summary scrolls under it.
  Widget dateControls({String? compactLine}) {
    final motion = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);
    final foreground = c.ink;
    final row = Row(
      children: [
        IconButton(
          tooltip: 'Previous month',
          onPressed: customPeriod == null && month.isAfter(earliestMonth)
              ? () => setState(() {
                  slideFrom = -1;
                  month = DateTime(month.year, month.month - 1);
                })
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
                    ? const Offset(0, 0.25)
                    : Offset.zero,
                duration: motion,
                child: Semantics(
                  hint: 'Choose period',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: pickMonth,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.calendar_today_outlined, size: 17),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              period.label,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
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
                        style: TextStyle(
                          color: foreground,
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
          onPressed: customPeriod == null && month.isBefore(currentMonth)
              ? () => setState(() {
                  slideFrom = 1;
                  month = DateTime(month.year, month.month + 1);
                })
              : null,
          icon: const Icon(Icons.chevron_right),
        ),
        DropdownButton<String>(
          dropdownColor: c.card,
          underline: const SizedBox(),
          style: TextStyle(
            color: foreground,
            fontFamily: 'Raleway',
            fontWeight: FontWeight.w600,
          ),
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
    return IconTheme.merge(
      data: IconThemeData(color: foreground),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: foreground),
        child: row,
      ),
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
        metrics.pixels >
        MediaQuery.textScalerOf(context).scale(safe == null ? 120 : 230);
    if (compact != compactHeader) setState(() => compactHeader = compact);
    return false;
  }

  bool showOverviewCashFlow = false;

  Widget overview() {
    final report = monthReport;
    final payments = plannedSections();
    final safe = this.safe;
    final categories = report.categories;
    final balanceAccounts = activeAccounts
        .where(
          (account) =>
              account.currency == currency && !excluded.contains(account.key),
        )
        .toList();
    String? balanceTotal(AccountType type) {
      final matching = balanceAccounts.where((a) => a.type == type);
      if (matching.isEmpty) return null;
      return money(
        matching.fold<int>(0, (sum, account) => sum + account.balance),
      );
    }

    final recent = visibleMonth
        .where((entry) => !excluded.contains(entry.account.key))
        .take(5)
        .toList();
    final body = [
      if (safe != null) ...[
        SafeToSpendCard(
          label: safeLabel(safe),
          amount: safeAmount(safe, money),
          onTap: () => navigate(Screen.safeToSpend),
        ),
        const SizedBox(height: 12),
      ],
      OverviewSlides(
        showCashFlow: showOverviewCashFlow,
        onSelect: (show) => setState(() => showOverviewCashFlow = show),
        balances: BalanceSummary(
          chequing: balanceTotal(AccountType.chequing),
          savings: balanceTotal(AccountType.savings),
          credit: balanceTotal(AccountType.card),
          // Untracked accounts count at the balance they were imported with.
          imported: balanceAccounts.any(
            (a) => a.bankId != null && a.type != AccountType.other,
          ),
          importedOn: importedOn,
          onSetUp: () => navigate(Screen.accountSettings),
          onAccounts: () => navigate(Screen.accounts),
        ),
        // New period totals arrive from the side the month moved to.
        cashFlow: AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 320),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.topCenter,
            children: [...previous, ?current],
          ),
          transitionBuilder: (child, animation) {
            final incoming = child.key == ValueKey('${period.label}$currency');
            return FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween(
                  begin: Offset(0.08 * (incoming ? slideFrom : -slideFrom), 0),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            );
          },
          child: KeyedSubtree(
            key: ValueKey('${period.label}$currency'),
            child: CashFlowSummary(
              cashFlow: money(report.netCashFlow),
              income: money(report.income),
              spending: money(report.spending),
              unclassified: report.unclassified == 0
                  ? null
                  : money(report.unclassified),
              onIncome: () =>
                  navigate(Screen.transactions, line: ReportLine.income),
              onSpending: () =>
                  navigate(Screen.transactions, line: ReportLine.spending),
              onUnclassified: () =>
                  navigate(Screen.transactions, line: ReportLine.unclassified),
            ),
          ),
        ),
      ),
      if (sampleMode &&
          customPeriod == null &&
          currency == 'USD' &&
          month == DateTime(currentMonth.year, currentMonth.month - 2) &&
          !excluded.contains(accounts.last.name))
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            'Travel savings history starts on ${DateFormat.MMMd().format(DateTime(month.year, month.month, 7))}. Totals reflect the available history.',
          ),
        ),
      if (!sampleMode && historyError != null)
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Text(historyError!),
        ),
      if (!sampleMode) ...coverageNotes(),
      ...payments.now,
      const SizedBox(height: 24),
      sectionHeader(
        period.month == currentMonth ? 'Spending so far' : 'Spending breakdown',
      ),
      if (categories.isEmpty)
        const Text('No posted spending for the selected accounts.')
      else
        // The full category list lives on the chart page, one tap away.
        Pressable(child: spendingCard(report)),
      ...budgetSection(report),
      ?savingsCard(report),
      ...payments.later,
      const SizedBox(height: 12),
      recentActivity(recent),
      if (setUpMore() case final card?) ...[const SizedBox(height: 12), card],
    ];

    final edge = GlassBackdrop.top(context);
    final monthBar = Padding(
      padding: const EdgeInsets.only(right: 12),
      child: dateControls(compactLine: money(report.netCashFlow)),
    );
    return NotificationListener<Notification>(
      onNotification: updateCompactHeader,
      child: CustomScrollView(
        // Restores the scroll position after returning from a drill-down.
        key: const PageStorageKey('overview'),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            sliver: SliverToBoxAdapter(
              child: title(
                userName != null
                    ? 'Hi $userName'
                    : customPeriod == null
                    ? 'Monthly overview'
                    : 'Overview',
              ),
            ),
          ),
          PinnedHeaderSliver(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: c.glass ? null : c.canvas,
                // Content fades out behind the glass instead of showing
                // around its corners.
                gradient: c.glass
                    ? LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          edge,
                          edge.withValues(alpha: 0.9),
                          edge.withValues(alpha: 0),
                        ],
                        stops: const [0, 0.5, 1],
                      )
                    : null,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: c.glass
                    ? Glass(radius: 16, child: monthBar)
                    : Material(
                        color: c.card,
                        borderRadius: BorderRadius.circular(16),
                        elevation: compactHeader ? 2 : 0,
                        animationDuration:
                            MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 180),
                        child: monthBar,
                      ),
              ),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, listEnd),
            sliver: SliverList.list(children: body),
          ),
        ],
      ),
    );
  }

  /// Collapsed by default so the overview stays about totals; opens to the
  /// latest rows and a link to the full list.
  Widget recentActivity(List<Entry> recent) => collapsibleCard(
    key: 'recent-activity',
    title: 'Recent activity',
    subtitle: recent.isEmpty
        ? 'No activity in this period yet.'
        : recent.length == 1
        ? 'Latest transaction'
        : 'Latest ${recent.length} transactions',
    children: [
      for (final entry in recent) transactionTile(entry, showDate: true),
      seeAllTile(() => navigate(Screen.transactions)),
    ],
  );

  /// Offers what Overview hides while it is empty: planned payments and
  /// budgets. Null when both have something to show, or in sample mode.
  Widget? setUpMore() {
    if (sampleMode) return null;
    final addPlanned = shownPlanned.isEmpty;
    final addBudget = shownBudgets.isEmpty;
    if (!addPlanned && !addBudget) return null;
    Widget action(String label, IconData icon, VoidCallback onTap) => ListTile(
      leading: Icon(icon, color: c.ink),
      title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      trailing: Icon(Icons.chevron_right_rounded, color: c.muted),
      onTap: onTap,
    );
    return collapsibleCard(
      key: 'set-up-more',
      title: 'Set up more',
      subtitle: [
        if (addPlanned) 'Planned payments',
        if (addBudget) 'Budgets',
      ].join(' and '),
      children: [
        if (addPlanned)
          action(
            'Add planned payment',
            Icons.event_repeat_rounded,
            () => editPlanned(null),
          ),
        if (addBudget)
          action('Add budget', Icons.savings_outlined, () => editBudget(null)),
      ],
    );
  }

  /// A card that starts closed and remembers open or closed across tab
  /// switches under [key].
  Widget seeAllTile(VoidCallback onTap) => ListTile(
    title: const Text('See all', style: TextStyle(fontWeight: FontWeight.w600)),
    trailing: Icon(Icons.chevron_right_rounded, color: c.muted),
    onTap: onTap,
  );

  /// Stays open or closed as the user left it, across restarts too. [alert]
  /// shows [subtitle] in red.
  Widget collapsibleCard({
    required String key,
    required String title,
    required String subtitle,
    required List<Widget> children,
    bool alert = false,
  }) => Material(
    color: c.card,
    borderRadius: BorderRadius.circular(16),
    clipBehavior: Clip.antiAlias,
    child: ExpansionTile(
      key: PageStorageKey(key),
      initiallyExpanded: widget.database.setting('open.$key') != null,
      onExpansionChanged: (open) =>
          widget.database.setSetting('open.$key', open ? 'true' : null),
      shape: const Border(),
      collapsedShape: const Border(),
      iconColor: c.ink,
      collapsedIconColor: c.muted,
      tilePadding: const EdgeInsets.fromLTRB(20, 4, 16, 4),
      title: Text(
        title,
        style: TextStyle(
          color: c.ink,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(color: alert ? ivyRed : c.muted),
      ),
      children: children,
    ),
  );

  Widget sectionHeader(String text, {String? action, VoidCallback? onAction}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  color: c.ink,
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (action != null)
              TextButton(onPressed: onAction, child: Text(action)),
          ],
        ),
      );

  List<ChartSlice> slices(MonthlyReport report) => [
    for (final item in report.categories)
      ChartSlice(item.key, item.value, styles.of(item.key)),
  ];

  MonthlyReport reportFor(Period period) => MonthlyReport(
    entries,
    period: period,
    currency: currency,
    excluded: excluded,
    classify: counted,
  );

  /// The period's spending, how a month compares with usual day by day, and
  /// its largest categories. Opens the chart page.
  Widget spendingCard(MonthlyReport report) {
    final all = slices(report);
    final top = all.take(4).toList();
    final spent = report.spending;
    final pace = customPeriod == null
        ? spendingPace(month, today, firstDay, startDay, reportFor)
        : null;
    return Material(
      color: c.card,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => navigate(Screen.chart),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MoneyText(money(spent), size: 28),
              if (pace?.usualSoFar case final usual?)
                Text(
                  UsualSpending.compare(spent, usual, money),
                  style: TextStyle(color: c.muted, fontWeight: FontWeight.w600),
                ),
              const SizedBox(height: 12),
              if (pace != null) ...[
                PaceChart(
                  pace: pace,
                  label: month == currentMonth
                      ? 'This month'
                      : DateFormat.MMMM().format(month),
                  money: money,
                  budget: sampleMode
                      ? null
                      : shownBudgets.where((b) => b.total).firstOrNull?.cents,
                ),
                const SizedBox(height: 20),
              ],
              CategoryBar(
                top: top,
                rest: all
                    .skip(top.length)
                    .fold(0, (sum, s) => sum + math.max(0, s.amount)),
              ),
              const SizedBox(height: 12),
              for (final slice in top)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 8,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircleAvatar(
                            radius: 5,
                            backgroundColor: slice.style.color,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              slice.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      MoneyText(
                        '${money(slice.amount)} · ${slicePercent(slice, all)}%',
                        size: 14,
                        color: c.muted,
                        weight: FontWeight.w500,
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Flexible(
                    child: Text(
                      all.length > top.length
                          ? 'All ${all.length} categories'
                          : 'All categories',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: c.muted, size: 20),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The first day with a transaction in this currency on a shown account.
  DateTime? get firstDay => entries
      .where(
        (e) =>
            !e.pending &&
            e.account.currency == currency &&
            !excluded.contains(e.account.key),
      )
      .lastOrNull
      ?.date;

  Widget chart() {
    final report = monthReport;
    final first = customPeriod == null ? firstDay : null;
    final months = [
      if (first != null)
        for (var back = 5; back >= 0; back--)
          if (DateTime(month.year, month.month - back) case final earlier
              when !earlier.isBefore(monthOf(first, startDay)))
            (
              month: earlier,
              cents: reportFor(Period.month(earlier, startDay: startDay))
                  .spending,
            ),
    ];
    return SpendingChartPage(
      spent: report.spending,
      usual: first == null
          ? null
          : usualSpending(month, today, first, startDay, reportFor),
      months: months.length < 2
          ? null
          : MonthBars(
              months: months,
              selected: month,
              money: money,
              onMonth: (picked) => setState(() => month = picked),
            ),
      slices: slices(report),
      total: money(report.spending),
      money: money,
      period: Material(
        color: c.card,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.only(right: 12),
          child: dateControls(),
        ),
      ),
      onCategory: (name) =>
          navigate(Screen.transactions, line: ReportLine.category(name)),
    );
  }

  List<Widget> transactions() {
    final line = reportLine;
    final report = monthReport;
    final query = searchController.text.trim();
    // A search looks through every period and currency.
    final searching = query.isNotEmpty && line == null && accountFilter == null;
    final rows =
        (searching
                ? entries.where(
                    (entry) =>
                        !excluded.contains(entry.account.key) &&
                        matchesQuery(
                          query,
                          entry,
                          classification(entry),
                          tagsOf(entry).map((tag) => tag.name),
                        ),
                  )
                : line == null
                ? visibleMonth
                : report.contributors(line))
            .where(
              (entry) =>
                  (accountFilter == null ||
                      entry.account.key == accountFilter!.key) &&
                  (!reviewOnly || needsReview(entry)) &&
                  (tagFilter == null ||
                      (entryTags[entry.id]?.contains(tagFilter) ?? false)),
            )
            .toList();
    final heading =
        line?.category ??
        accountFilter?.name ??
        switch (line?.kind) {
          Kind.income => 'Income deposits',
          Kind.expense => 'Spending',
          Kind.inflow => 'Unclassified inflows',
          _ => 'Transactions',
        };
    return [
      // The app bar names the plain list; drill-downs get a banner.
      if (line != null || accountFilter != null) ...[
        drillHeader(heading, line, report),
        const SizedBox(height: 12),
      ],
      if (line == null && accountFilter == null) ...[
        TextField(
          controller: searchController,
          decoration: InputDecoration(
            hintText: 'Search all transactions',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(searchController.clear),
                  ),
            filled: true,
            fillColor: c.card,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
      ],
      if (searching)
        Text(
          '${rows.length} ${rows.length == 1 ? 'match' : 'matches'} in all '
          'periods and currencies',
          style: TextStyle(color: c.muted),
        )
      else
        Material(
          color: c.card,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.only(right: 12),
            child: dateControls(),
          ),
        ),
      const SizedBox(height: 8),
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
            for (final tag in tags.values)
              FilterChip(
                avatar: CircleAvatar(backgroundColor: tag.color, radius: 6),
                label: Text('#${tag.name}'),
                selected: tagFilter == tag.id,
                onSelected: (on) =>
                    setState(() => tagFilter = on ? tag.id : null),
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
      ...groupedByDay(rows, showTotals: !searching, only: {?line?.category}),
    ];
  }

  /// Colored banner for a category, total or account drill-down.
  Widget drillHeader(String heading, ReportLine? line, MonthlyReport report) {
    final style = line?.category == null ? null : styles.of(line!.category);
    final (color, icon, gradient) = switch (line?.kind) {
      _ when style != null => (style.color, style.icon, null),
      Kind.income => (ivyGreen, Icons.south_west_rounded, ivyGreenLight),
      Kind.expense => (c.inverse, Icons.north_east_rounded, null),
      Kind.inflow => (ivyPurple, Icons.rule_rounded, null),
      _ => (c.inverse, accountFilter?.icon ?? Icons.account_balance, null),
    };
    final text = onColor(color);
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 12, 20),
      decoration: BoxDecoration(
        color: color,
        gradient: gradient == null
            ? null
            : LinearGradient(colors: [color, gradient]),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: text),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  heading,
                  style: TextStyle(
                    color: text,
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (line?.category case final name?
                  when categories.contains(name))
                IconButton(
                  tooltip: 'Edit category',
                  color: text,
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => editCategory(name),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (line != null) ...[
            Text(
              'Posted total',
              style: TextStyle(
                color: text.withValues(alpha: 0.75),
                fontWeight: FontWeight.w600,
              ),
            ),
            MoneyText(
              money(report.total(line)),
              key: const Key('drill-total'),
              size: 36,
              color: text,
            ),
          ] else if (accountFilter case final filter?) ...[
            if (activeAccounts
                    .where((account) => account.key == filter.key)
                    .firstOrNull
                case final account?) ...[
              Text(
                account.bankId == null
                    ? 'Tracked balance'
                    : 'Last imported balance',
                style: TextStyle(
                  color: text.withValues(alpha: 0.75),
                  fontWeight: FontWeight.w600,
                ),
              ),
              MoneyText(
                money(account.balance, account.currency),
                size: 36,
                color: text,
              ),
              if (!sampleMode)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 8,
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: account.manual
                            ? addManualTransaction
                            : () => trackArchivedAccount(account),
                        icon: const Icon(Icons.add),
                        label: Text(
                          account.manual
                              ? 'Add transaction'
                              : 'Track this account',
                        ),
                      ),
                      if (account.manual)
                        FilledButton.tonalIcon(
                          onPressed: () => setBalance(account),
                          icon: const Icon(Icons.tune_rounded),
                          label: const Text('Set balance'),
                        ),
                    ],
                  ),
                ),
            ],
          ],
        ],
      ),
    );
  }

  /// Rows under friendly day headings (Today, Yesterday, weekday) with each
  /// day's posted total, so a day's activity reads at a glance.
  Iterable<Widget> groupedByDay(
    List<Entry> rows, {
    bool showTotals = true,
    Set<String> only = const {},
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
          .fold<int>(0, (sum, entry) => sum + shownCents(entry, only));
      final yesterday = DateTime(today.year, today.month, today.day - 1);
      final label = DateUtils.isSameDay(day, today)
          ? 'Today'
          : DateUtils.isSameDay(day, yesterday)
          ? 'Yesterday'
          : DateFormat('MMMM d').format(day);
      yield Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 8, left: 4, right: 4),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: c.ink,
                    ),
                  ),
                  Text(
                    DateFormat('EEEE').format(day),
                    style: TextStyle(color: c.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
            if (showTotals && group.any((entry) => !entry.pending))
              MoneyText(
                money(total, group.first.account.currency),
                size: 14,
                color: c.muted,
              ),
          ],
        ),
      );
      yield Material(
        color: c.card,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (final entry in group) transactionTile(entry, only: only),
          ],
        ),
      );
      start = end;
    }
  }

  /// Money in is positive, money out negative, as the bank recorded it.
  int signedCents(Entry entry) => signedAmount(entry);

  /// [signedCents], or only the part in the [only] categories when a list is
  /// limited to them, so its rows add up to its total.
  int shownCents(Entry entry, Set<String> only) {
    if (only.isEmpty) return signedCents(entry);
    final part = MonthlyReport.contribution(
      entry,
      counted(entry),
      ReportLine.spending,
      only: only,
    );
    return part == null ? signedCents(entry) : -part;
  }

  String accountName(String? key) =>
      activeAccounts.where((a) => a.key == key).firstOrNull?.name ??
      'an account not in Margin';

  /// Label, icon and color for an entry's classification.
  (String, IconData, Color) entryLook(Entry entry) {
    final value = classification(entry);
    final names = {
      for (final part in MonthlyReport.parts(entry, value)) part.category,
    }.join(' + ');
    final label = switch (value.kind) {
      Kind.expense => names,
      Kind.refund => 'Refund · $names',
      Kind.income => 'Income',
      Kind.transfer when value.counterpart != null =>
        signedCents(entry) < 0
            ? 'Transfer to ${accountName(value.counterpart)}'
            : 'Transfer from ${accountName(value.counterpart)}',
      Kind.transfer => 'Transfer',
      Kind.cardPayment when value.counterpart != null =>
        signedCents(entry) < 0
            ? 'Card payment · ${accountName(value.counterpart)}'
            : 'Card payment from ${accountName(value.counterpart)}',
      Kind.cardPayment => 'Card payment',
      Kind.inflow => 'Unclassified inflow',
      Kind.adjustment => 'Balance adjustment',
    };
    final (icon, color) = switch (value.kind) {
      Kind.cardPayment => (
        Icons.credit_score_outlined,
        const Color(0xff243b7a),
      ),
      Kind.income => (Icons.south_west_rounded, ivyGreen),
      Kind.refund => (Icons.undo_rounded, styles.of(value.category).color),
      Kind.transfer => (Icons.swap_horiz_rounded, const Color(0xff2f80ed)),
      Kind.inflow => (Icons.help_outline_rounded, ivyPurple),
      Kind.adjustment => (Icons.tune_rounded, const Color(0xff9b9ba8)),
      Kind.expense => (
        styles.of(value.category).icon,
        styles.of(value.category).color,
      ),
    };
    return (label, icon, color);
  }

  /// A transaction row: category badge, name, then what it is, the
  /// account, tags and whether it's pending; the amount on the right.
  /// [showDate] adds the date where no day heading gives it.
  /// [only] shows just the part in those categories.
  Widget transactionTile(
    Entry entry, {
    bool showDate = false,
    Set<String> only = const {},
  }) {
    final (label, icon, color) = entryLook(entry);
    final cents = shownCents(entry, only);
    final kind = classification(entry).kind;
    final incoming =
        cents > 0 &&
        kind != Kind.transfer &&
        kind != Kind.cardPayment &&
        kind != Kind.adjustment;
    final meta = TextStyle(color: c.muted, fontSize: 13);
    Text part(String text, [TextStyle? style]) => Text(
      text,
      style: style ?? meta,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
    );
    // (part, flex): status and date never shrink; the label keeps more
    // room than the account and tags.
    final details = <(Text, int)>[
      if (entry.pending)
        (
          part(
            'Pending',
            meta.copyWith(
              color: const Color(0xffb86e00),
              fontWeight: FontWeight.w600,
            ),
          ),
          0,
        ),
      if (showDate) (part(DateFormat.MMMd().format(entry.date)), 0),
      if (cents != signedCents(entry))
        (part('of ${money(entry.cents, entry.account.currency)}'), 0),
      (part(label), 3),
      (part(entry.account.name), 2),
      for (final tag in tagsOf(entry))
        (
          part(
            '#${tag.name}',
            meta.copyWith(color: tag.color, fontWeight: FontWeight.w600),
          ),
          1,
        ),
    ];
    return InkWell(
      onTap: () => editTransaction(entry),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: color,
              child: Icon(icon, color: onColor(color), size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: c.ink,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  // One line; the account and tags give way first.
                  Row(
                    children: [
                      for (final (index, (part, flex)) in details.indexed) ...[
                        if (index > 0) Text(' · ', style: meta),
                        if (flex == 0)
                          part
                        else
                          Flexible(flex: flex, child: part),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            MoneyText(
              money(cents, entry.account.currency),
              size: 16,
              color: incoming ? ivyGreen : c.ink,
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> accountList() => [
    title('Accounts'),
    AccountsPage(
      accounts: shownAccounts,
      hiddenCount: activeAccounts.length - shownAccounts.length,
      onManageAccounts: () => navigate(Screen.accountSettings),
      onAddAccount: addAccount,
      onOpenTransactions: () => navigate(Screen.transactions),
      thisMonth: accountMonthTotals(),
      cardDetails: widget.database.cardDetails,
      colors: accountColors(activeAccounts),
      importedOn: importedOn,
      today: today,
      onOpenAccount: (account) =>
          navigate(Screen.transactions, account: account),
    ),
  ];

  Widget accountSettings() => AccountSettingsPage(
    accounts: activeAccounts,
    hiddenKeys: excluded,
    onShow: (account, show) async {
      setState(() {
        show ? excluded.remove(account.key) : excluded.add(account.key);
        _editsVersion++; // detection skips hidden cards
      });
      widget.database.setHidden(account.key, !show);
    },
    onEdit: editAccount,
    onAdd: addAccount,
  );

  /// Asks for a balance in [currency], starting from [initial]; null when
  /// cancelled.
  Future<int?> askBalance({
    required String title,
    required String message,
    required String label,
    required String action,
    required String currency,
    required int initial,
  }) {
    final digits = currencyDigits(currency);
    var text = (initial / math.pow(10, digits)).toStringAsFixed(digits);
    String? error;
    return showDialog<int>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (dialog, update) => AlertDialog(
          title: Text(title),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(message),
              TextFormField(
                initialValue: text,
                decoration: InputDecoration(
                  labelText: '$label · $currency',
                  errorText: error,
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                onChanged: (value) => text = value,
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
                try {
                  // Accepts a pasted "$1,234.56".
                  final cleaned = text.replaceAll(RegExp(r'[\s,$]'), '');
                  Navigator.pop(dialog, minorUnits(cleaned, currency));
                } on FormatException {
                  update(() => error = 'Enter a balance as a number.');
                }
              },
              child: Text(action),
            ),
          ],
        ),
      ),
    );
  }

  /// Matches a tracked account to the bank with one balance adjustment. A
  /// credit card asks for the amount owed, as statements show it.
  Future<void> setBalance(Account account) async {
    final sign = account.isCard ? -1 : 1;
    final entered = await askBalance(
      title: 'Set ${account.name} balance',
      message:
          'Enter what your bank shows now. Margin adds an adjustment for the '
          'difference, which isn’t income or spending.'
          '${account.isCard ? ' Use a minus sign if the card owes you.' : ''}',
      label: account.isCard ? 'Amount owed' : 'Balance',
      action: 'Set balance',
      currency: account.currency,
      initial: sign * account.balance,
    );
    if (entered == null || !mounted) return;
    final db = widget.database;
    // An alert may have been saved while the dialog was open.
    final current = manual.accounts
        .where((a) => a.key == account.key)
        .firstOrNull;
    if (current == null) return;
    final difference = sign * entered - current.balance;
    if (difference == 0) {
      showBankNotice('${account.name} already matches.');
      return;
    }
    db.saveManual(
      kind: Kind.adjustment,
      account: account.key,
      date: today,
      name: 'Balance adjustment',
      cents: difference.abs(),
      outgoing: difference < 0,
    );
    setState(() => manual = db.manualData);
    showBankNotice(
      'Adjusted ${account.name} by ${money(difference, account.currency)}.',
    );
  }

  Future<void> trackArchivedAccount(Account account) async {
    final balance = await askBalance(
      title: 'Track ${account.name}',
      message:
          'Keep your imported history and add new transactions '
          'to this account. Set the balance before the new activity you plan to record.',
      label: 'Opening balance',
      action: 'Start tracking',
      currency: account.currency,
      initial: account.balance,
    );
    if (balance == null || !mounted) return;
    final db = widget.database;
    db.trackArchivedAccount(account, balance, reportingNow);
    setState(() {
      manual = db.manualData;
      accountFilter = manual.accounts
          .where((item) => item.key == account.key)
          .firstOrNull;
    });
  }

  /// Edits an account's name, type, color and icon, or deletes a manual
  /// one. Bank data is reread so every transaction shows the change.
  Future<void> editAccount(Account account) async {
    if (account.bankId == null && !account.manual) {
      showBankNotice('Sample accounts can’t be edited.');
      return;
    }
    final db = widget.database;
    final result = await showAccountEditor(
      context,
      account,
      shownColor: accountColors(activeAccounts)[account.key],
      card: db.cardDetails[account.key] ?? noCardDetails,
    );
    if (result == null || !mounted) return;
    if (!result.delete) db.saveCardDetails(account.key, result.card);
    if (account.manual) {
      if (result.delete) {
        final gone = db.deleteManualAccount(account.key);
        edits.removeWhere(
          (id, value) => gone.contains(id) || gone.contains(value.pair),
        );
        excluded.remove(account.key);
        await persistEdits();
        if (accountFilter?.key == account.key) accountFilter = null;
      } else {
        db.updateManualAccount(
          account.key,
          name: result.name ?? account.name,
          type: result.type,
          color: result.color.toARGB32(),
          icon: result.iconKey,
        );
      }
      setState(() {
        manual = db.manualData;
        planned = db.planned;
        if (bank.accounts.any((archived) => archived.key == account.key)) {
          accountOverrides
            ..clear()
            ..addAll(db.accountOverrides);
          bank = readBankData(
            db.snapshot,
            widget.reportingZone,
            overrides: accountOverrides,
            changes: db.importedChanges,
          );
        }
      });
      return;
    }
    accountOverrides[account.key] = {
      if (result.name != null &&
          result.name != (account.importedName ?? account.name))
        'name': result.name,
      'type': result.type.name,
      'color': result.color.toARGB32(),
      'icon': result.iconKey,
    };
    final saved = accountOverrides[account.key] as Map;
    db.saveAccountSettings(
      account.key,
      name: saved['name'] as String?,
      type: saved['type'] as String?,
      color: saved['color'] as int?,
      icon: saved['icon'] as String?,
    );
    final data = readBankData(
      db.snapshot,
      widget.reportingZone,
      overrides: accountOverrides,
      changes: db.importedChanges,
    );
    if (mounted) setState(() => bank = data);
  }

  /// Adds a manual account. Sample data is switched off first: sample and
  /// real data never mix.
  Future<void> addAccount({String? currencyHint}) async {
    if (sampleMode) {
      final sure = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Start using your own data?'),
          content: const Text(
            'Sample data will be hidden. Your accounts and bank history '
            'are kept separately from it.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Continue'),
            ),
          ],
        ),
      );
      if (sure != true || !mounted) return;
    }
    final result = await showAccountEditor(
      context,
      null,
      defaultCurrency:
          currencyHint ?? (sampleMode || currencies.isEmpty ? 'CAD' : currency),
    );
    if (result == null || !mounted) return;
    final key = widget.database.addManualAccount(
      name: result.name!,
      currency: result.currency!,
      type: result.type,
      color: result.color.toARGB32(),
      icon: result.iconKey,
      balance: result.balance,
      today: reportingNow,
    );
    widget.database.saveCardDetails(key, result.card);
    setState(() {
      manual = widget.database.manualData;
      setWorkspace(false);
    });
  }

  /// Posted money in and out this month (from the start day) per account, transfers
  /// left out, for the account cards.
  Map<String, ({int income, int expenses})> accountMonthTotals() {
    final now = Period.month(currentMonth, startDay: startDay);
    final totals = <String, ({int income, int expenses})>{};
    for (final entry in entries) {
      final kind = counted(entry).kind;
      if (entry.pending ||
          !now.contains(entry.date) ||
          kind == Kind.transfer ||
          kind == Kind.cardPayment ||
          kind == Kind.adjustment) {
        continue;
      }
      final cents = signedCents(entry);
      final current = totals[entry.account.key] ?? (income: 0, expenses: 0);
      totals[entry.account.key] = cents > 0
          ? (income: current.income + cents, expenses: current.expenses)
          : (income: current.income, expenses: current.expenses - cents);
    }
    return totals;
  }

  Widget settings() => SettingsPage(
    bankAlerts: widget.bankAlerts == null
        ? null
        : BankAlertsCard(
            status: alertStatus,
            error: alertError,
            onAccess: openAlertAccess,
            onAppInfo: openAppInfo,
            onSources: alertStatus == null ? null : chooseAlertSources,
            onRefresh: refreshBankAlerts,
            onReview: reviewBankAlert,
            onDismiss: dismissAlert,
            onRules: alertStatus == null ? null : manageBankAlertRules,
            onNotify: setAlertNotifications,
          ),
    onToggleSample: bank.accounts.isEmpty && manual.accounts.isEmpty
        ? null
        : () => setState(() => setWorkspace(!sampleMode)),
    onManageCategories: () => navigate(Screen.categories),
    onManageTags: () => navigate(Screen.tags),
    onManageRules: () => navigate(Screen.rules),
    onManagePlanned: sampleMode ? null : () => navigate(Screen.planned),
    onManageBudgets: sampleMode ? null : () => navigate(Screen.budgets),
    onDuplicates: sampleMode ? null : () => navigate(Screen.duplicates),
    duplicates: sampleMode ? 0 : duplicatePairs().length,
    onExport: sampleMode ? null : exportTransactions,
    onImport: sampleMode ? null : importCategories,
    onBackup: sampleMode ? null : backupData,
    onRestore: restoreData,
    undoRestore: switch (replacedAt) {
      final at? => formatWhen(at),
      null => null,
    },
    onUndoRestore: replacedAt == null ? null : undoRestore,
    reportingZone: widget.reportingZone?.name,
    startDay: startDay,
    onStartDay: pickStartDay,
    userName: userName,
    onName: editName,
    savingsGoal: switch (savingsGoal) {
      final goal? => '${money(goal)} a month',
      null => null,
    },
    savingsCurrency: currency,
    onSavingsGoal: editSavingsGoal,
    hideBalance: hideBalance,
    hideIncome: hideIncome,
    lockOn: lockOn,
    onLock: widget.appLock == null ? null : setLock,
    reminder: reminderTime?.format(context),
    onReminder: widget.reminder == null ? null : setReminder,
    billReminders: billReminders,
    onBillReminders: widget.reminder == null || sampleMode
        ? null
        : setBillReminders,
    budgetWarnings: budgetWarnings,
    onBudgetWarnings: widget.reminder == null || sampleMode
        ? null
        : setBudgetWarnings,
    autoBackupOn: backupStatus?.file != null,
    autoBackup: switch (backupStatus) {
      (file: _?, last: _, failed: true, encrypted: _) =>
        'Last backup failed. Turn off and on to choose the file again.',
      (file: final file?, :final last, failed: false, :final encrypted) => [
        file,
        if (encrypted) 'Encrypted',
        if (last != null) 'Saved ${formatWhen(last)}',
      ].join(' · '),
      _ => null,
    },
    onAutoBackup:
        widget.autoBackup == null || backupStatus == null || sampleMode
        ? null
        : setAutoBackup,
    onHideBalance: (on) {
      widget.database.setSetting('hideBalance', on ? 'true' : null);
      setState(() => hideBalance = on);
    },
    onHideIncome: (on) {
      widget.database.setSetting('hideIncome', on ? 'true' : null);
      setState(() => hideIncome = on);
    },
    themeMode: widget.themeMode,
    onThemeMode: widget.onThemeMode,
    onAccounts: () => navigate(Screen.accountSettings),
    onAppUpdates:
        widget.updates != null &&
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
      if (account.manual ||
          account.currency != currency ||
          excluded.contains(account.key)) {
        continue;
      }
      final first = firstByAccount[account.key];
      if (first != null &&
          period.contains(first) &&
          first.isAfter(period.from)) {
        yield Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            '${account.name} has imported activity from ${DateFormat.MMMd().format(first)} onward.',
          ),
        );
      }
    }
  }

  Widget categoryList() {
    final report = monthReport;
    final stats = <String, CategoryStats>{};
    for (final name in categories) {
      var spent = 0, refunds = 0;
      final rows = report.contributors(ReportLine.category(name));
      for (final entry in rows) {
        final amount = MonthlyReport.contribution(
          entry,
          counted(entry),
          ReportLine.category(name),
        )!;
        amount < 0 ? refunds -= amount : spent += amount;
      }
      stats[name] = CategoryStats(
        spent: spent,
        refunds: refunds,
        count: rows.length,
      );
    }
    return CategoriesPage(
      categories: categories,
      styleOf: styles.of,
      stats: stats,
      money: money,
      onOpen: (name) =>
          navigate(Screen.transactions, line: ReportLine.category(name)),
      onEdit: editCategory,
      onAdd: editCategory,
    );
  }

  /// Adds ([old] null), renames, restyles or deletes a category.
  Future<void> editCategory([String? old]) async {
    final result = await showCategoryEditor(
      context,
      name: old,
      style: styles.of(old ?? 'New category'),
      taken: styles.usedIcons(except: old),
    );
    if (!mounted || result == null) return;
    if (result.delete) {
      setState(() {
        categories.remove(old);
        for (final entry in entries) {
          final value = classification(entry);
          if (value.category == old && !entry.account.manual) {
            edits[entry.id] = Classification(value.kind, null);
          }
        }
        widget.database.renameCategoryEverywhere(old!, null);
        rules = widget.database.rules;
        planned = widget.database.planned;
        budgets = widget.database.budgets;
        manual = widget.database.manualData;
        splits = widget.database.splits;
        if (reportLine?.category == old) reportLine = null;
      });
      await persistEdits();
      await styles.remove(old!);
      widget.database.saveCategories(categories);
      return;
    }
    final name = result.name;
    if (name.isEmpty) return;
    if (name.toLowerCase() == 'uncategorized' ||
        categories.any(
          (existing) =>
              existing != old && existing.toLowerCase() == name.toLowerCase(),
        )) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choose a unique category name.')),
      );
      return;
    }
    await styles.save(name, result.style, previous: old);
    setState(() {
      if (old == null) {
        categories.add(name);
      } else if (name != old) {
        categories[categories.indexOf(old)] = name;
        for (final entry in entries) {
          final value = classification(entry);
          if (value.category == old && !entry.account.manual) {
            edits[entry.id] = Classification(value.kind, name);
          }
        }
        widget.database.renameCategoryEverywhere(old, name);
        rules = widget.database.rules;
        planned = widget.database.planned;
        budgets = widget.database.budgets;
        manual = widget.database.manualData;
        splits = widget.database.splits;
        if (reportLine?.category == old) {
          reportLine = ReportLine.category(name);
        }
      }
    });
    if (old != null && name != old) await persistEdits();
    widget.database.saveCategories(categories);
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

  /// The + button: adds to a shown account, or offers to add one when there
  /// are none.
  Future<void> addManualTransaction({Kind kind = Kind.expense}) async {
    final targets = [
      if (!sampleMode)
        for (final account in entryAccounts)
          if (!excluded.contains(account.key)) account,
    ];
    if (targets.isEmpty) {
      final add = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Add an account first'),
          content: const Text(
            'Transactions belong to an account, such as Cash.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Add account'),
            ),
          ],
        ),
      );
      if (add == true && mounted) await addAccount();
      return;
    }
    final result = await showManualEntrySheet(
      context,
      accounts: targets,
      categories: categories,
      tags: tags.values.toList(),
      onCreateTag: createTag,
      today: reportingNow,
      initialKind: kind,
      merchants: pastMerchants(
        entries.where((entry) => !excluded.contains(entry.account.key)),
        classification,
      ),
      initialAccount: targets
          .where((a) => a.key == accountFilter?.key)
          .firstOrNull,
    );
    if (result != null && mounted) saveManual(null, result);
  }

  /// Writes the sheet's result, whose accounts must be tracked already, and
  /// returns its id. A transfer from a bank account to a credit card is
  /// saved as a card payment.
  String writeManual(String? id, ManualEdit result) {
    bool isCard(String? key) =>
        manual.accounts.any((a) => a.key == key && a.isCard);
    final saved = widget.database.saveManual(
      id: id,
      kind:
          result.kind == Kind.transfer &&
              isCard(result.to) &&
              !isCard(result.account)
          ? Kind.cardPayment
          : result.kind,
      account: result.account,
      date: result.date!,
      name: result.name,
      cents: result.cents,
      outgoing: result.outgoing,
      category: result.category,
      to: result.to,
    );
    saveTags(saved, result.tags);
    saveSplits(saved, result.splits);
    return saved;
  }

  /// Saves the sheet's result.
  void saveManual(String? id, ManualEdit result) {
    final db = widget.database;
    if (result.delete) {
      db.deleteManual(id!);
      entryTags = db.entryTags;
    } else {
      ensureTracked([result.account, result.to]);
      final saved = writeManual(id, result);
      setState(() => manual = db.manualData);
      offerRuleFor(saved);
      return;
    }
    setState(() => manual = db.manualData);
  }

  /// [offerRule] for a tracked account's transaction just saved as [id].
  void offerRuleFor(String id) {
    final entry = manual.entries.where((e) => e.id == id).firstOrNull;
    // Without a description the name is only the category.
    if (entry != null && entry.name != entry.category) {
      offerRule(entry, Classification(entry.kind, entry.category));
    }
  }

  /// Manual transactions are fully editable; a manual transfer is edited
  /// from its sending side so From and To read naturally.
  Future<void> editManual(Entry entry) async {
    if (entry.pair case final pair? when BudgetDb.rowId(pair) == null) {
      return editMirror(entry, pair);
    }
    var target = entry;
    if ((entry.kind == Kind.transfer || entry.kind == Kind.cardPayment) &&
        !entry.outgoingTransfer) {
      target =
          manual.entries.where((e) => e.id == entry.pair).firstOrNull ?? entry;
    }
    if (target.open) {
      // Show what a rule or past choices made of it; saving confirms that.
      final value = classification(target);
      target = Entry(
        target.id,
        target.account,
        target.date,
        target.name,
        target.cents,
        value.kind,
        category: value.category,
      );
    }
    Future<ManualEdit?> show({Entry? entry, Entry? template}) =>
        showManualEntrySheet(
          context,
          accounts: [
            for (final account in entryAccounts)
              if (!excluded.contains(account.key) ||
                  account.key == target.account.key)
                account,
          ],
          categories: categories,
          tags: tags.values.toList(),
          onCreateTag: createTag,
          today: reportingNow,
          entry: entry,
          template: template,
          initialTags: {...?entryTags[target.id]},
          initialSplits: splits[target.id] ?? const [],
        );
    final result = await show(entry: target);
    if (result == null || !mounted) return;
    if (!result.duplicate) return saveManual(target.id, result);
    final copy = await show(template: target);
    if (copy != null && mounted) saveManual(null, copy);
  }

  /// The manual side of a transfer with a bank account follows the bank's
  /// amount and date; only its description can change. Removing it undoes
  /// the transfer on the bank side too.
  Future<void> editMirror(Entry entry, String bankId) async {
    var name = entry.name;
    final bank = entries.where((e) => e.id == bankId).firstOrNull;
    final result = await showDialog<({bool remove, String name})>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(
          entry.kind == Kind.cardPayment ? 'Card payment' : 'Transfer',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Created from ${bank?.name ?? 'a bank transaction'} on '
              '${accountName(entry.counterpart)}. The amount and date follow '
              'the bank.',
              style: TextStyle(color: c.muted),
            ),
            const SizedBox(height: 12),
            TextFormField(
              initialValue: name,
              decoration: const InputDecoration(labelText: 'Description'),
              onChanged: (value) => name = value.trim(),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, (remove: true, name: name)),
            child: const Text('Undo transfer'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, (remove: false, name: name)),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result == null || !mounted) return;
    final db = widget.database;
    if (result.remove) {
      db.deleteManual(entry.id);
      edits.remove(bankId);
      await persistEdits();
    } else if (result.name.isNotEmpty) {
      db.renameTransaction(entry.id, result.name);
    }
    setState(() => manual = db.manualData);
  }

  /// Shares every transaction as CSV. The file leaves the phone only
  /// where the user sends it.
  Future<void> backupData() async {
    final now = reportingNow;
    final json = jsonEncode(widget.database.backup(now));
    final dir = await getTemporaryDirectory();
    final day = DateFormat('yyyy-MM-dd').format(now);
    final file = File('${dir.path}/mybudget-backup-$day.json');
    await file.writeAsString(json);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/json')],
        subject: 'Margin backup',
      ),
    );
  }

  /// Replaces all data with a backup file after the user confirms.
  Future<void> restoreData() async {
    final picked = await FilePicker.pickFile();
    if (picked == null || !mounted) return;
    Object? data;
    final Map<String, List<Object?>> tables;
    try {
      data = jsonDecode(utf8.decode(await picked.readAsBytes()));
      if (data case {'app': 'mybudget', 'encrypted': true}
          when widget.autoBackup != null) {
        if (!mounted) return;
        final password = await askBackupPassword(context, creating: false);
        if (password == null) return;
        final opened = await widget.autoBackup!.decrypt(data as Map, password);
        if (opened == null) {
          if (mounted) {
            showBankNotice('Wrong password, or the backup is damaged.');
          }
          return;
        }
        data = jsonDecode(opened);
      }
      tables = widget.database.readBackup(data);
    } on FormatException catch (error) {
      showBankNotice(
        error.message.startsWith('This') || error.message.startsWith('The')
            ? error.message
            : 'That file isn’t a readable Margin backup.',
      );
      return;
    }
    if (!mounted) return;
    final count = tables['transactions']?.length ?? 0;
    final accountCount = tables['accounts']?.length ?? 0;
    final sure = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Replace all data?'),
        content: Text(
          'The backup has $count tracked transactions and $accountCount '
          'saved accounts, plus your categories, rules, edits, budgets and '
          'archived bank history. Everything in Margin’s budget is replaced, '
          'and Undo restore in Settings brings it back. '
          'Set up alert sources again on a new phone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Replace'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    try {
      widget.database.restore(data, DateTime.now());
    } on Object {
      showBankNotice('The backup couldn’t be restored. Nothing changed.');
      return;
    }
    // Rebuilds the wallet from the restored data, caches included.
    widget.onRestored?.call();
  }

  /// When the data Undo restore brings back was replaced. A restore rebuilds
  /// the wallet, so this never goes stale.
  late final DateTime? replacedAt = widget.database.replacedAt(DateTime.now());

  Future<void> undoRestore() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Undo restore?'),
        content: Text(
          'Margin goes back to your data from ${formatWhen(replacedAt!)}. '
          'Anything you added or changed since then is lost.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Undo restore'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    try {
      widget.database.undoRestore();
    } on Object {
      showBankNotice('The restore couldn’t be undone. Nothing changed.');
      return;
    }
    widget.onRestored?.call();
  }

  Future<void> exportTransactions([
    Iterable<Entry>? rows,
    String name = 'mybudget-transactions',
  ]) async {
    final csv = exportCsv(
      rows ?? entries,
      classification,
      (entry) => tagsOf(entry).map((tag) => tag.name),
    );
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$name.csv');
    await file.writeAsString(csv);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'text/csv')],
        subject: 'Margin transactions',
      ),
    );
  }

  /// Reads an edited export and applies its types and categories, after
  /// showing what will change.
  Future<void> importCategories() async {
    final picked = await FilePicker.pickFile();
    if (picked == null || !mounted) return;
    final List<Map<String, String>> rows;
    try {
      rows = parseCsv(utf8.decode(await picked.readAsBytes()));
    } on FormatException {
      showBankNotice('That file isn’t a readable CSV.');
      return;
    }
    if (rows.isNotEmpty && rows.first.containsKey('pattern')) {
      return importRules(rows);
    }
    final plan = planImport(rows, entries, classification, categories);
    if (!mounted) return;
    if (plan.changes.isEmpty) {
      showBankNotice(
        plan.skipped.isEmpty
            ? 'Nothing to change: the file matches Margin.'
            : 'Nothing applied. ${plan.skipped.length} rows couldn’t be used.',
      );
      return;
    }
    final sure = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('Apply ${plan.changes.length} changes?'),
        content: SingleChildScrollView(
          child: Text(
            [
              if (plan.newCategories.isNotEmpty)
                'New categories: ${plan.newCategories.join(', ')}.',
              for (final change in plan.changes.take(40))
                '${change.entry.name}: ${change.category ?? change.kind.name}',
              if (plan.changes.length > 40)
                '…and ${plan.changes.length - 40} more.',
              if (plan.skipped.isNotEmpty)
                '\nSkipped ${plan.skipped.length}:\n${plan.skipped.take(10).join('\n')}',
            ].join('\n'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    final db = widget.database;
    setState(() {
      categories.addAll(plan.newCategories);
      for (final change in plan.changes) {
        if (change.entry.account.manual) {
          db.setManualCategory(change.entry.id, change.category);
        } else {
          final before = classification(change.entry);
          if (before.pair case final pair?) {
            if (edits[pair]?.pair == change.entry.id) edits.remove(pair);
            if (BudgetDb.rowId(pair) != null) db.deleteManual(pair);
          }
          edits[change.entry.id] = Classification(change.kind, change.category);
          if (!spending(edits[change.entry.id]!)) {
            saveSplits(change.entry.id, const []);
          }
        }
      }
      manual = db.manualData;
    });
    db.saveCategories(categories);
    await persistEdits();
    showBankNotice('Applied ${plan.changes.length} changes.');
  }

  /// Adds rules from a CSV with pattern, type and category columns.
  Future<void> importRules(List<Map<String, String>> rows) async {
    final plan = planRules(rows, categories);
    if (plan.rules.isEmpty) {
      showBankNotice('No usable rules in that file.');
      return;
    }
    final sure = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('Add ${plan.rules.length} rules?'),
        content: SingleChildScrollView(
          child: Text(
            [
              if (plan.newCategories.isNotEmpty)
                'New categories: ${plan.newCategories.join(', ')}.',
              for (final rule in plan.rules)
                '“${rule.pattern}” → ${ruleLabel(rule)}',
              if (plan.skipped.isNotEmpty)
                '\nSkipped ${plan.skipped.length}:\n${plan.skipped.take(10).join('\n')}',
            ].join('\n'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    final db = widget.database;
    for (final rule in plan.rules) {
      db.saveRule(null, rule.pattern, rule.kind, rule.category);
    }
    setState(() {
      categories.addAll(plan.newCategories);
      rules = db.rules;
      _editsVersion++;
    });
    db.saveCategories(categories);
    showBankNotice('Added ${plan.rules.length} rules.');
  }

  Future<void> editTransaction(Entry entry) async {
    if (entry.account.manual) return editManual(entry);
    final original = classification(entry);
    var kind = original.kind;
    var category = original.category;
    var counterpart = original.counterpart;
    final suggestion = suggestedCategory(entry);
    final incoming = signedCents(entry) > 0;
    var pending = entry.pending;
    // A pending amount can still change or never post, so tracked accounts
    // wait until it posts.
    List<Account> others() => [
      for (final account in activeAccounts)
        if (account.key != entry.account.key &&
            account.currency == entry.account.currency &&
            !(pending && account.manual))
          account,
    ];
    List<Account> cards() => [
      for (final account in others())
        if (account.isCard && !excluded.contains(account.key)) account,
    ];
    // Accounts the picker offers for [kind]; null means not in MyBudget.
    List<Account?> options(Kind kind) => switch (kind) {
      Kind.cardPayment when !incoming => cards(),
      Kind.cardPayment => [...others().where((a) => !a.isCard), null],
      _ => [...others(), null],
    };
    void setPending(bool value) {
      pending = value;
      // Pending again: drop a tracked account that is no longer offered.
      if (!options(kind).any((a) => a?.key == counterpart)) counterpart = null;
    }

    final wasDetected =
        detected.containsKey(entry.id) && !edits.containsKey(entry.id);
    final selectedTags = {...?entryTags[entry.id]};
    final drafts = splitDrafts(
      splits[entry.id] ?? const [],
      entry.account.currency,
    );
    var parts = const <CategorySplit>[];
    String? problem;
    // Sample transactions aren't stored, so only their type can change.
    final bankEntry = sampleMode ? null : importedOriginal(entry.id);
    final currency = entry.account.currency;
    String amountOf(Entry entry) => splitDrafts([
      (category: null, cents: entry.cents),
    ], currency).single.text;
    var name = entry.name;
    var amountText = amountOf(entry);
    var date = entry.date;
    // Rebuilds the fields when the original fills them in.
    var resets = 0;
    final choice = await showModalBottomSheet<Classification>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => SafeArea(
          child: SingleChildScrollView(
            // Keeps the fields above the keyboard.
            padding: EdgeInsets.fromLTRB(
              24,
              0,
              24,
              24 + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: title(entry.name)),
                    if (bankEntry != null)
                      IconButton(
                        tooltip: 'Delete transaction',
                        icon: const Icon(Icons.delete_outline, color: ivyRed),
                        onPressed: () async {
                          final sure = await confirmDeleteImported(entry);
                          if (!sure || !context.mounted) return;
                          Navigator.pop(context);
                          await deleteImported(entry);
                        },
                      ),
                  ],
                ),
                Text(
                  '${entry.account.name} · ${DateFormat.yMMMd().format(entry.date)}',
                ),
                const SizedBox(height: 12),
                if (learned[entry.id] case final hint?
                    when !wasDetected && !edits.containsKey(entry.id))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Learned from ${hint.samples} transactions like this '
                      'you categorized. Save to confirm, or change it.',
                      style: TextStyle(color: c.muted),
                    ),
                  ),
                if (wasDetected)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Found automatically: the same amount moved between '
                      'your accounts. Save to confirm, or change it.',
                      style: TextStyle(color: c.muted),
                    ),
                  ),
                if (entry.suggestion != null && !edits.containsKey(entry.id))
                  ActionChip(
                    label: Text('Use suggested ${entry.suggestion!.name}'),
                    onPressed: () => update(() {
                      kind = entry.suggestion!;
                      category = kind == Kind.refund ? suggestion : null;
                    }),
                  ),
                if (bankEntry != null) ...[
                  TextFormField(
                    key: ValueKey('name-$resets'),
                    initialValue: name,
                    decoration: const InputDecoration(labelText: 'Description'),
                    onChanged: (value) => name = value.trim(),
                  ),
                  const SizedBox(height: 8),
                  AmountField(
                    key: ValueKey('amount-$resets'),
                    label: 'Amount',
                    initialValue: amountText,
                    currency: currency,
                    suffixText: currency,
                    onChanged: (value) => update(() => amountText = value),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.event_outlined),
                    title: Text(DateFormat.yMMMEd().format(date)),
                    trailing: const Text('Change'),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: date,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(today.year + 1, 12, 31),
                      );
                      if (picked != null) update(() => date = picked);
                    },
                  ),
                  if (bankEntry.pending)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Mark as posted'),
                      subtitle: const Text(
                        'Pending transactions aren’t counted in spending or '
                        'budgets.',
                      ),
                      value: !pending,
                      onChanged: (posted) => update(() => setPending(!posted)),
                    ),
                  if (pending != bankEntry.pending ||
                      name != bankEntry.name ||
                      typedAmount(amountText, currency) != bankEntry.cents ||
                      date != bankEntry.date)
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'From the bank: ${bankEntry.name}, '
                            '${money(bankEntry.cents, currency)}, '
                            '${DateFormat.yMMMd().format(bankEntry.date)}'
                            '${bankEntry.pending ? ', pending' : ''}',
                            style: TextStyle(color: c.muted),
                          ),
                        ),
                        TextButton(
                          onPressed: () => update(() {
                            name = bankEntry.name;
                            amountText = amountOf(bankEntry);
                            date = bankEntry.date;
                            setPending(bankEntry.pending);
                            resets++;
                          }),
                          child: const Text('Use original'),
                        ),
                      ],
                    ),
                ],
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
                    if (incoming
                        ? entry.account.isCard
                        : cards().isNotEmpty || kind == Kind.cardPayment)
                      const DropdownMenuItem(
                        value: Kind.cardPayment,
                        child: Text('Credit card payment'),
                      ),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    update(() {
                      kind = value;
                      final allowed = options(value);
                      if (!allowed.any((a) => a?.key == counterpart)) {
                        counterpart = allowed.firstOrNull?.key;
                      }
                    });
                  },
                ),
                if (kind == Kind.transfer || kind == Kind.cardPayment) ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String?>(
                    key: ValueKey('counterpart-$kind'),
                    initialValue:
                        options(kind).any((a) => a?.key == counterpart)
                        ? counterpart
                        : null,
                    decoration: InputDecoration(
                      labelText: incoming ? 'From account' : 'To account',
                      helperText: [
                        kind == Kind.cardPayment
                            ? 'Not counted as spending: the card’s purchases are.'
                            : 'Left out of income and spending.',
                        if (pending && manual.accounts.isNotEmpty)
                          'Tracked accounts are available once it posts.',
                      ].join(' '),
                      helperMaxLines: 3,
                    ),
                    items: [
                      for (final account in options(kind))
                        DropdownMenuItem(
                          value: account?.key,
                          child: Text(account?.name ?? 'Not in Margin'),
                        ),
                    ],
                    onChanged: (value) => update(() => counterpart = value),
                  ),
                ],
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
                  SplitEditor(
                    drafts: drafts,
                    categories: categories,
                    mainCategory: category,
                    total: typedAmount(amountText, currency) ?? entry.cents,
                    currency: currency,
                    onChanged: () => update(() {}),
                  ),
                ],
                const SizedBox(height: 16),
                TagPicker(
                  tags: tags.values.toList(),
                  selected: selectedTags,
                  onCreate: createTag,
                ),
                const SizedBox(height: 20),
                if (problem != null)
                  Text(problem!, style: const TextStyle(color: ivyRed)),
                FilledButton(
                  onPressed:
                      (kind == Kind.refund && category == null) ||
                          (kind == Kind.cardPayment &&
                              !incoming &&
                              counterpart == null)
                      ? null
                      : () {
                          final cents = typedAmount(amountText, currency);
                          if (name.isEmpty || cents == null || cents <= 0) {
                            update(
                              () => problem = 'Enter a description and amount.',
                            );
                            return;
                          }
                          if (kind == Kind.expense || kind == Kind.refund) {
                            final read = readSplits(drafts, cents, currency);
                            if (read.problem != null) {
                              update(() => problem = read.problem);
                              return;
                            }
                            parts = read.splits;
                          }
                          Navigator.pop(
                            context,
                            Classification(
                              kind,
                              kind == Kind.expense || kind == Kind.refund
                                  ? category
                                  : null,
                              counterpart:
                                  kind == Kind.transfer ||
                                      kind == Kind.cardPayment
                                  ? counterpart
                                  : null,
                            ),
                          );
                        },
                  child: const Text('Save transaction'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (choice != null && mounted) {
      saveTags(entry.id, selectedTags);
      saveSplits(entry.id, parts);
      var saved = entry;
      if (bankEntry != null) {
        final cents = typedAmount(amountText, currency)!;
        final change = (
          deleted: false,
          name: name == bankEntry.name ? null : name,
          cents: cents == bankEntry.cents ? null : cents,
          date: date == bankEntry.date ? null : date,
          posted: bankEntry.pending && !pending,
        );
        changeImported(
          entry.id,
          change ==
                  (
                    deleted: false,
                    name: null,
                    cents: null,
                    date: null,
                    posted: false,
                  )
              ? null
              : change,
        );
        saved = bank.entries.firstWhere((e) => e.id == entry.id);
      }
      await saveEdit(saved, choice);
    }
  }

  /// What the bank sent for imported transaction [id].
  Entry? importedOriginal(String id) => readBankData(
    widget.database.snapshot,
    widget.reportingZone,
  ).entries.where((entry) => entry.id == id).firstOrNull;

  /// Saves [change] (null for the original) and brings linked tracked sides in
  /// line.
  void changeImported(String id, ImportedChange? change) {
    final db = widget.database;
    db.setImportedChange(id, change);
    setState(() {
      bank = readBankData(
        db.snapshot,
        widget.reportingZone,
        overrides: accountOverrides,
        changes: db.importedChanges,
      );
      db.refreshMirrors(bank.entries);
      manual = db.manualData;
    });
  }

  Future<bool> confirmDeleteImported(Entry entry) async {
    final linked = BudgetDb.rowId(classification(entry).pair ?? '') != null;
    return await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: const Text('Delete this transaction?'),
            content: Text(
              'It leaves your lists and totals. The balance of '
              '${entry.account.name} stays the same, because it came from '
              'the bank.${linked ? ' The other side of the transfer is '
                        'deleted too, which changes that account’s '
                        'balance.' : ''}',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: const Text('Delete'),
              ),
            ],
          ),
        ) ??
        false;
  }

  /// Hides an imported transaction and offers Undo. Its edit, tags and splits
  /// stay saved for that.
  Future<void> deleteImported(Entry entry) async {
    final db = widget.database;
    final before = db.importedChanges[entry.id];
    final pair = classification(entry).pair ?? '';
    // The tracked side exists only because of this transaction.
    final putBack = BudgetDb.rowId(pair) == null
        ? null
        : db.deleteWithUndo(pair);
    // An imported other side stays a transfer, without this link.
    final partner = edits[pair];
    final unlink = partner?.pair == entry.id;
    if (unlink) {
      edits[pair] = Classification(
        partner!.kind,
        partner.category,
        counterpart: partner.counterpart,
      );
    }
    changeImported(entry.id, (
      deleted: true,
      name: before?.name,
      cents: before?.cents,
      date: before?.date,
      posted: before?.posted ?? false,
    ));
    reloadTracked();
    await persistEdits();
    if (!mounted) return;
    offerUndo('Deleted ${entry.name}.', () {
      try {
        putBack?.call();
      } on Object {
        showBankNotice('Couldn’t bring ${entry.name} back.');
        return;
      }
      if (unlink) edits[pair] = partner!;
      changeImported(entry.id, before);
      reloadTracked();
      unawaited(persistEdits());
    });
  }
}
