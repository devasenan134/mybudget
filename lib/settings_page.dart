import 'package:material_ui/material_ui.dart';

import 'period.dart' show dayLabel;
import 'appearance.dart';
import 'ivy_style.dart';

/// Settings groups for bank alerts, accounts, data and app maintenance.
class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    this.bankAlerts,
    this.onToggleSample,
    required this.onManageCategories,
    this.onManageTags,
    this.onManageRules,
    this.onManagePlanned,
    this.onManageBudgets,
    this.onDuplicates,
    this.duplicates = 0,
    this.onExport,
    this.onImport,
    this.onBackup,
    this.onRestore,
    this.undoRestore,
    this.onUndoRestore,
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
    this.billReminders = false,
    this.onBillReminders,
    this.budgetWarnings = false,
    this.onBudgetWarnings,
    this.autoBackup,
    this.autoBackupOn = false,
    this.onAutoBackup,
    this.themeMode = ThemeMode.system,
    this.onThemeMode,
    this.onAccounts,
  });

  final ThemeMode themeMode;
  final ValueChanged<ThemeMode>? onThemeMode;

  /// Opens the account list; null hides it.
  final VoidCallback? onAccounts;

  /// Null hides bank alerts on platforms without a listener.
  final Widget? bankAlerts;
  final VoidCallback? onToggleSample;
  final VoidCallback onManageCategories;
  final VoidCallback? onManageTags;
  final VoidCallback? onManageRules;

  /// Null hides Planned payments (sample data).
  final VoidCallback? onManagePlanned;
  final VoidCallback? onManageBudgets;

  /// Opens Find duplicates, with [duplicates] pairs to check; null hides it.
  final VoidCallback? onDuplicates;
  final int duplicates;

  /// Share transactions as CSV, and read categories back from one.
  final VoidCallback? onExport;
  final VoidCallback? onImport;

  /// Share all data as one JSON file, and replace all data from one.
  final VoidCallback? onBackup;
  final VoidCallback? onRestore;

  /// When the replaced data was saved; [onUndoRestore] brings it back, and
  /// null hides it.
  final String? undoRestore;
  final VoidCallback? onUndoRestore;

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

  /// Null [onBillReminders] hides the switch.
  final bool billReminders;
  final ValueChanged<bool>? onBillReminders;

  /// Null [onBudgetWarnings] hides the switch.
  final bool budgetWarnings;
  final ValueChanged<bool>? onBudgetWarnings;

  /// What automatic backup last did; null [onAutoBackup] hides it.
  final String? autoBackup;
  final bool autoBackupOn;
  final ValueChanged<bool>? onAutoBackup;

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
        if (bankAlerts != null) ...[const _Heading('Bank alerts'), bankAlerts!],
        ...group('Accounts and categories', [
          if (onAccounts != null)
            link(
              Icons.account_balance_outlined,
              'Accounts',
              onAccounts,
              subtitle: 'Show, hide, rename and set account type',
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
              subtitle: 'Categorize transactions by description',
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
          if (onBillReminders != null)
            toggle(
              Icons.notification_important_outlined,
              'Bill reminders',
              billReminders,
              onBillReminders,
              subtitle:
                  'Around 9:00 the day before a planned expense or card '
                  'payment is due',
            ),
          if (onManageBudgets != null)
            link(
              Icons.savings_outlined,
              'Budgets',
              onManageBudgets,
              subtitle: 'Monthly limits by category or for all spending',
            ),
          if (onBudgetWarnings != null)
            toggle(
              Icons.warning_amber_outlined,
              'Budget warnings',
              budgetWarnings,
              onBudgetWarnings,
              subtitle: 'A notification when a budget reaches 80% and 100%',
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
          if (onToggleSample != null)
            link(Icons.science_outlined, 'Switch sample data', onToggleSample),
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
          if (onDuplicates != null)
            link(
              Icons.content_copy_outlined,
              'Find duplicates',
              onDuplicates,
              subtitle: duplicates == 0
                  ? 'Check for transactions saved twice'
                  : '$duplicates to check',
            ),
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
          if (onAutoBackup != null)
            toggle(
              Icons.cloud_sync_outlined,
              'Automatic backup',
              autoBackupOn,
              onAutoBackup,
              subtitle:
                  autoBackup ?? 'Keep one backup file up to date by itself',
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
          if (onUndoRestore != null)
            link(
              Icons.undo_rounded,
              'Undo restore',
              onUndoRestore,
              subtitle: 'Go back to your data from $undoRestore',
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
