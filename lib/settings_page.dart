import 'package:material_ui/material_ui.dart';

import 'accounts_page.dart';

const _accent = Color(0xff275c48);
const _subtle = Color(0xff5d6b64);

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
      margin: const EdgeInsets.only(bottom: 18),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('SimpleFin Bridge', style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            Semantics(
              liveRegion: true,
              child: AnimatedSwitcher(
                duration: motion,
                child: Row(
                  key: ValueKey(status),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(icon, size: 20, color: _accent),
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
                child: Text(line, style: const TextStyle(color: _subtle)),
              ),
            if (warning != null) ...[const SizedBox(height: 8), Text(warning!)],
            if (message != null) ...[
              const SizedBox(height: 8),
              Text(message!, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 10),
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
    this.onAppUpdates,
    this.reportingZone,
  });

  /// Null hides the bank section (no bank store, e.g. tests and demos).
  final Widget? connection;
  final VoidCallback onManageCategories;

  /// Null hides App updates (only Android builds update in-app).
  final VoidCallback? onAppUpdates;
  final String? reportingZone;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (connection != null) ...[const _Heading('Bank sync'), connection!],
        const _Heading('Budget'),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.category_outlined, color: _accent),
                title: const Text('Manage categories'),
                subtitle: const Text('Add or rename spending categories'),
                trailing: const Icon(Icons.chevron_right),
                onTap: onManageCategories,
              ),
              if (reportingZone != null)
                ListTile(
                  leading: const Icon(Icons.public, color: _accent),
                  title: const Text('Reporting time zone'),
                  subtitle: Text(reportingZone!),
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
                  leading: const Icon(
                    Icons.system_update_outlined,
                    color: _accent,
                  ),
                  title: const Text('App updates'),
                  subtitle: const Text('Check for a newer MyBudget release'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: onAppUpdates,
                ),
              ListTile(
                leading: const Icon(Icons.description_outlined, color: _accent),
                title: const Text('Open-source licenses'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: 'MyBudget',
                ),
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
        style: const TextStyle(color: _subtle, fontWeight: FontWeight.w700),
      ),
    ),
  );
}
