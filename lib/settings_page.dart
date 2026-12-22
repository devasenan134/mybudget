import 'package:material_ui/material_ui.dart';

import 'accounts_page.dart';
import 'period.dart' show dayLabel;
import 'ivy_style.dart';

/// SimpleFin status and controls. Holds no state; the wallet owns storage
/// and sync, so this must be rebuilt by the wallet to stay current.
class BankConnectionCard extends StatelessWidget {
  const BankConnectionCard({
    super.key,
    this.sampleMode = false,
    this.connected = false,
    this.importedAccounts = 0,
    this.syncing = false,
    this.loadingConnection = false,
    this.lastSync,
    this.lastImport,
    this.warning,
    this.message,
    this.onConnect,
    this.onRefresh,
    this.onReplaceToken,
    this.onDisconnect,
    this.onToggleSample,
  });

  final bool sampleMode;
  final bool connected;

  /// Bank accounts cached on this phone, whether or not they are shown.
  final int importedAccounts;
  final bool syncing;
  final bool loadingConnection;

  /// Last import with no reported problems.
  final DateTime? lastSync;

  /// Last time SimpleFin returned data, complete or not.
  final DateTime? lastImport;

  /// App-written description of problems in the saved import.
  final String? warning;

  /// The latest attempt's error, e.g. a failed refresh.
  final String? message;
  final VoidCallback? onConnect;
  final VoidCallback? onRefresh;
  final VoidCallback? onReplaceToken;
  final VoidCallback? onDisconnect;
  final VoidCallback? onToggleSample;

  @override
  Widget build(BuildContext context) {
    final motion = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220);

    final theme = Theme.of(context);
    final saved = importedAccounts > 0;
    final count = importedAccounts == 1
        ? '1 account imported'
        : '$importedAccounts accounts imported';
    final (icon, status) = switch ((syncing, connected)) {
      (true, _) => (Icons.sync, 'Checking SimpleFin…'),
      (false, false) when saved => (
        Icons.link_off,
        'Disconnected. Saved bank data stays on this phone; refreshing is off.',
      ),
      (false, false) => (
        Icons.add_link,
        'Connect for read-only bank balances and transactions.',
      ),
      (false, true) when warning != null => (
        Icons.warning_amber,
        '$count · some data missing',
      ),
      (false, true) when saved || lastImport != null => (
        Icons.check_circle_outline,
        count,
      ),
      (false, true) => (Icons.hourglass_empty, 'Waiting for the first import.'),
    };
    final details = [
      if (lastImport case final time?) 'Data received ${formatWhen(time)}',
      if (warning != null || (lastSync == null && lastImport != null))
        lastSync == null
            ? 'No complete sync yet'
            : 'Last complete sync ${formatWhen(lastSync!)}',
      if (lastImport == null && lastSync != null)
        'Last synced ${formatWhen(lastSync!)}',
    ];
    final busy = syncing || loadingConnection;
    return Card(
      margin: const EdgeInsets.only(bottom: 20),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('SimpleFin Bridge', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Semantics(
              liveRegion: true,
              child: AnimatedSwitcher(
                duration: motion,
                child: Row(
                  key: ValueKey(status),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      icon,
                      size: 20,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        status,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            for (final line in details)
              Padding(
                padding: const EdgeInsets.only(top: 4, left: 28),
                child: Text(line, style: TextStyle(color: context.ivy.muted)),
              ),
            if (warning != null) ...[const SizedBox(height: 8), Text(warning!)],
            if (message != null) ...[
              const SizedBox(height: 8),
              Text(message!, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (!connected)
                  FilledButton.icon(
                    icon: const Icon(Icons.add_link),
                    onPressed: busy ? null : onConnect,
                    label: const Text('Connect bank'),
                  )
                else ...[
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.refresh),
                    onPressed: syncing ? null : onRefresh,
                    label: const Text('Refresh'),
                  ),
                  TextButton(
                    onPressed: syncing ? null : onReplaceToken,
                    child: const Text('Replace token'),
                  ),
                  TextButton(
                    onPressed: syncing ? null : onDisconnect,
                    child: const Text('Disconnect'),
                  ),
                ],
                if (connected || saved)
                  TextButton(
                    onPressed: onToggleSample,
                    child: Text(
                      sampleMode ? 'Show bank data' : 'Show sample data',
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Settings: bank sync, data and app maintenance, grouped in plain sections.
class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    this.connection,
    required this.onManageCategories,
    this.onManageTags,
    this.onManageRules,
    this.onManagePlanned,
    this.onManageBudgets,
    this.onExport,
    this.onImport,
    this.onBackup,
    this.onRestore,
    this.onAppUpdates,
    this.reportingZone,
    this.startDay = 1,
    this.onStartDay,
    this.userName,
    this.onName,
    this.savingsGoal,
    this.savingsCurrency = 'CAD',
    this.onSavingsGoal,
    this.hideBalance = false,
    this.hideIncome = false,
    this.onHideBalance,
    this.onHideIncome,
    this.lockOn = false,
    this.onLock,
    this.reminder,
    this.onReminder,
    this.themeMode = ThemeMode.system,
    this.onThemeMode,
    this.onAccounts,
  });

  final ThemeMode themeMode;
  final ValueChanged<ThemeMode>? onThemeMode;

  /// Opens the account list; null hides it (no bank store).
  final VoidCallback? onAccounts;

  /// Null hides the bank section (no bank store, e.g. tests and demos).
  final Widget? connection;
  final VoidCallback onManageCategories;
  final VoidCallback? onManageTags;
  final VoidCallback? onManageRules;

  /// Null hides Planned payments (sample data).
  final VoidCallback? onManagePlanned;
  final VoidCallback? onManageBudgets;

  /// Share transactions as CSV, and read categories back from one.
  final VoidCallback? onExport;
  final VoidCallback? onImport;

  /// Share all data as one JSON file, and replace all data from one.
  final VoidCallback? onBackup;
  final VoidCallback? onRestore;

  /// Null hides App updates (only Android builds update in-app).
  final VoidCallback? onAppUpdates;
  final String? reportingZone;

  /// The day budget months start on; [onStartDay] changes it.
  final int startDay;
  final VoidCallback? onStartDay;

  final String? userName;
  final VoidCallback? onName;

  /// The selected currency's goal, formatted, or null when unset.
  final String? savingsGoal;
  final String savingsCurrency;
  final VoidCallback? onSavingsGoal;
  final bool hideBalance;
  final bool hideIncome;
  final ValueChanged<bool>? onHideBalance;
  final ValueChanged<bool>? onHideIncome;

  /// Null hides App lock.
  final bool lockOn;
  final ValueChanged<bool>? onLock;

  /// The reminder time, or null when off; null [onReminder] hides it.
  final String? reminder;
  final ValueChanged<bool>? onReminder;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (connection != null) ...[const _Heading('Bank sync'), connection!],
        const _Heading('Appearance'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Theme',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(
                        value: ThemeMode.system,
                        label: Text('System'),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        label: Text('Light'),
                      ),
                      ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
                    ],
                    selected: {themeMode},
                    showSelectedIcon: false,
                    onSelectionChanged: onThemeMode == null
                        ? null
                        : (picked) => onThemeMode!(picked.single),
                  ),
                ),
              ],
            ),
          ),
        ),
        const _Heading('Budget'),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              if (onAccounts != null)
                ListTile(
                  leading: Icon(
                    Icons.account_balance_outlined,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: const Text('Accounts'),
                  subtitle: const Text('Show, hide, rename and set card type'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: onAccounts,
                ),
              ListTile(
                leading: Icon(
                  Icons.category_outlined,
                  color: Theme.of(context).colorScheme.primary,
                ),
                title: const Text('Manage categories'),
                subtitle: const Text('Add or rename spending categories'),
                trailing: const Icon(Icons.chevron_right),
                onTap: onManageCategories,
              ),
              if (onManageRules != null)
                ListTile(
                  leading: Icon(
                    Icons.rule,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: const Text('Rules'),
                  subtitle: const Text(
                    'Categorize bank transactions by description',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: onManageRules,
                ),
              if (onManagePlanned != null)
                ListTile(
                  leading: Icon(
                    Icons.event_repeat,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: const Text('Planned payments'),
                  subtitle: const Text(
                    'Bills and paydays, and your balance after them',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: onManagePlanned,
                ),
              if (onManageBudgets != null)
                ListTile(
                  leading: Icon(
                    Icons.savings_outlined,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: const Text('Budgets'),
                  subtitle: const Text(
                    'Monthly limits by category or for all spending',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: onManageBudgets,
                ),
              if (onManageTags != null)
                ListTile(
                  leading: Icon(
                    Icons.sell_outlined,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: const Text('Manage tags'),
                  subtitle: const Text('Label transactions across categories'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: onManageTags,
                ),
              if (onExport != null)
                ListTile(
                  leading: Icon(
                    Icons.ios_share,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: const Text('Export transactions'),
                  subtitle: const Text(
                    'Share a CSV file with types and categories',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: onExport,
                ),
              if (onImport != null)
                ListTile(
                  leading: Icon(
                    Icons.file_open_outlined,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: const Text('Import categories'),
                  subtitle: const Text(
                    'Apply types and categories from an edited CSV',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: onImport,
                ),
              if (onBackup != null)
                ListTile(
                  leading: Icon(
                    Icons.backup_outlined,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: const Text('Back up data'),
                  subtitle: const Text(
                    'Share everything as one file. It isn’t encrypted.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: onBackup,
                ),
              if (onRestore != null)
                ListTile(
                  leading: Icon(
                    Icons.settings_backup_restore,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: const Text('Restore from backup'),
                  subtitle: const Text('Replace all data with a backup file'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: onRestore,
                ),
              if (onStartDay != null)
                ListTile(
                  leading: Icon(
                    Icons.event_outlined,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: const Text('Month starts on'),
                  subtitle: Text(
                    startDay == 1
                        ? 'The 1st (calendar months)'
                        : 'The ${dayLabel(startDay)}, e.g. your payday',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: onStartDay,
                ),
              if (reportingZone != null)
                ListTile(
                  leading: Icon(
                    Icons.public,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: const Text('Reporting time zone'),
                  subtitle: Text(reportingZone!),
                ),
            ],
          ),
        ),
        const _Heading('You'),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              ListTile(
                leading: Icon(
                  Icons.waving_hand_outlined,
                  color: Theme.of(context).colorScheme.primary,
                ),
                title: const Text('Your name'),
                subtitle: Text(userName ?? 'Not set'),
                trailing: const Icon(Icons.chevron_right),
                onTap: onName,
              ),
              ListTile(
                leading: Icon(
                  Icons.flag_outlined,
                  color: Theme.of(context).colorScheme.primary,
                ),
                title: Text('Savings goal · $savingsCurrency'),
                subtitle: Text(savingsGoal ?? 'Not set'),
                trailing: const Icon(Icons.chevron_right),
                onTap: onSavingsGoal,
              ),
              SwitchListTile(
                secondary: Icon(
                  Icons.visibility_off_outlined,
                  color: Theme.of(context).colorScheme.primary,
                ),
                title: const Text('Hide balances'),
                subtitle: const Text('Tap a hidden amount to show it'),
                value: hideBalance,
                onChanged: onHideBalance,
              ),
              SwitchListTile(
                secondary: Icon(
                  Icons.visibility_off_outlined,
                  color: Theme.of(context).colorScheme.primary,
                ),
                title: const Text('Hide income'),
                value: hideIncome,
                onChanged: onHideIncome,
              ),
              if (onLock != null)
                SwitchListTile(
                  secondary: Icon(
                    Icons.lock_outline,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: const Text('App lock'),
                  subtitle: const Text(
                    'Fingerprint or phone PIN after a minute away',
                  ),
                  value: lockOn,
                  onChanged: onLock,
                ),
              if (onReminder != null)
                SwitchListTile(
                  secondary: Icon(
                    Icons.notifications_outlined,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: const Text('Daily reminder'),
                  subtitle: Text(
                    reminder == null
                        ? 'A nudge to check your transactions'
                        : 'Every day at $reminder',
                  ),
                  value: reminder != null,
                  onChanged: onReminder,
                ),
            ],
          ),
        ),
        const _Heading('App'),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              if (onAppUpdates != null)
                ListTile(
                  leading: Icon(
                    Icons.system_update_outlined,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: const Text('App updates'),
                  subtitle: const Text('Check for a newer MyBudget release'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: onAppUpdates,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: TextStyle(color: context.ivy.muted, fontWeight: FontWeight.w600),
      ),
    ),
  );
}
