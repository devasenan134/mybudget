import 'package:material_ui/material_ui.dart';

import 'accounts_page.dart';
import 'period.dart' show dayLabel;
import 'appearance.dart';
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
    final accent = Theme.of(context).colorScheme.primary;
    Widget link(
      IconData icon,
      String title,
      VoidCallback? onTap, {
      String? subtitle,
    }) => ListTile(
      leading: Icon(icon, color: accent),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle),
      trailing: onTap == null ? null : const Icon(Icons.chevron_right),
      onTap: onTap,
    );
    Widget toggle(
      IconData icon,
      String title,
      bool value,
      ValueChanged<bool>? onChanged, {
      String? subtitle,
    }) => SwitchListTile(
      secondary: Icon(icon, color: accent),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle),
      value: value,
      onChanged: onChanged,
    );
    // A heading and one card of related rows; nothing when it has none.
    List<Widget> group(String heading, List<Widget> rows) => [
      if (rows.isNotEmpty) ...[
        _Heading(heading),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(children: rows),
        ),
      ],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (connection != null) ...[const _Heading('Bank sync'), connection!],
        ...group('Accounts and categories', [
          if (onAccounts != null)
            link(
              Icons.account_balance_outlined,
              'Accounts',
              onAccounts,
              subtitle: 'Show, hide, rename and set card type',
            ),
          link(
            Icons.category_outlined,
            'Manage categories',
            onManageCategories,
            subtitle: 'Add or rename spending categories',
          ),
          if (onManageRules != null)
            link(
              Icons.rule,
              'Rules',
              onManageRules,
              subtitle: 'Categorize bank transactions by description',
            ),
          if (onManageTags != null)
            link(
              Icons.sell_outlined,
              'Manage tags',
              onManageTags,
              subtitle: 'Label transactions across categories',
            ),
        ]),
        ...group('Planning', [
          if (onManagePlanned != null)
            link(
              Icons.event_repeat,
              'Planned payments',
              onManagePlanned,
              subtitle: 'Bills, paydays and subscriptions',
            ),
          if (onManageBudgets != null)
            link(
              Icons.savings_outlined,
              'Budgets',
              onManageBudgets,
              subtitle: 'Monthly limits by category or for all spending',
            ),
          link(
            Icons.flag_outlined,
            'Savings goal · $savingsCurrency',
            onSavingsGoal,
            subtitle: savingsGoal ?? 'Not set',
          ),
          if (onStartDay != null)
            link(
              Icons.event_outlined,
              'Month starts on',
              onStartDay,
              subtitle: startDay == 1
                  ? 'The 1st (calendar months)'
                  : 'The ${dayLabel(startDay)}, e.g. your payday',
            ),
        ]),
        ...group('Privacy and security', [
          toggle(
            Icons.visibility_off_outlined,
            'Hide balances',
            hideBalance,
            onHideBalance,
            subtitle: 'Tap a hidden amount to show it',
          ),
          toggle(
            Icons.visibility_off_outlined,
            'Hide income',
            hideIncome,
            onHideIncome,
          ),
          if (onLock != null)
            toggle(
              Icons.lock_outline,
              'App lock',
              lockOn,
              onLock,
              subtitle: 'Fingerprint or phone PIN after a minute away',
            ),
        ]),
        ...group('Appearance', [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Row(
              children: [
                Icon(Icons.contrast, color: accent),
                const SizedBox(width: 16),
                Expanded(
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
          const AppearanceRows(),
        ]),
        ...group('General', [
          link(
            Icons.waving_hand_outlined,
            'Your name',
            onName,
            subtitle: userName ?? 'Not set',
          ),
          if (onReminder != null)
            toggle(
              Icons.notifications_outlined,
              'Daily reminder',
              reminder != null,
              onReminder,
              subtitle: reminder == null
                  ? 'A nudge to check your transactions'
                  : 'Every day at $reminder',
            ),
          if (reportingZone != null)
            link(
              Icons.public,
              'Reporting time zone',
              null,
              subtitle: reportingZone,
            ),
        ]),
        ...group('Data', [
          if (onExport != null)
            link(
              Icons.ios_share,
              'Export transactions',
              onExport,
              subtitle: 'Share a CSV file with types and categories',
            ),
          if (onImport != null)
            link(
              Icons.file_open_outlined,
              'Import categories',
              onImport,
              subtitle: 'Apply types and categories from an edited CSV',
            ),
          if (onBackup != null)
            link(
              Icons.backup_outlined,
              'Back up data',
              onBackup,
              subtitle: 'Share everything as one file. It isn’t encrypted.',
            ),
          if (onRestore != null)
            link(
              Icons.settings_backup_restore,
              'Restore from backup',
              onRestore,
              subtitle: 'Replace all data with a backup file',
            ),
        ]),
        ...group('App', [
          if (onAppUpdates != null)
            link(
              Icons.system_update_outlined,
              'App updates',
              onAppUpdates,
              subtitle: 'Check for a newer Margin release',
            ),
        ]),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    // Closer to its own rows than to the group above.
    padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: TextStyle(color: context.ivy.muted, fontWeight: FontWeight.w600),
      ),
    ),
  );
}
