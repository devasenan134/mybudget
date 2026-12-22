import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_updates.dart';

/// Asks whether to install [update], found when the app started.
///
/// Opens App updates and starts the download on Update; Later hides the
/// prompt until a newer build appears.
Future<void> showUpdatePrompt(
  BuildContext context,
  ReleaseAsset update,
  UpdateChecker checker,
) async {
  final accepted = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text('MyBudget ${update.versionName ?? 'update'} is available'),
      scrollable: true,
      content: Text(
        update.notes.isEmpty
            ? 'Build ${update.buildCode} is ready to install.'
            : update.notes,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog, false),
          child: const Text('Later'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialog, true),
          child: const Text('Update'),
        ),
      ],
    ),
  );
  if (accepted == false) await checker.dismiss(update);
  if (accepted != true || !context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => AppUpdatesPage(
        client: checker.client,
        platform: checker.platform,
        update: update,
      ),
    ),
  );
}

/// Accounts > App updates: checks MyBudget's public releases for a newer
/// Android build and hands a verified download to the system installer.
class AppUpdatesPage extends StatefulWidget {
  const AppUpdatesPage({
    super.key,
    this.client,
    this.platform = const AppUpdatePlatform(),
    this.update,
  });

  /// Shared client, or null to create one for this page.
  final UpdateClient? client;
  final AppUpdatePlatform platform;

  /// A build found by the start-up check; its download starts immediately.
  final ReleaseAsset? update;

  @override
  State<AppUpdatesPage> createState() => _AppUpdatesPageState();
}

class _AppUpdatesPageState extends State<AppUpdatesPage> {
  http.Client? _ownHttp;
  late final UpdateClient _updates =
      widget.client ?? UpdateClient(_ownHttp = http.Client());
  InstalledBuild? _installed;
  bool _busy = true;
  String? _status;
  String? _error;
  ReleaseAsset? _available;
  double? _progress;
  bool _needsPermission = false;

  @override
  void initState() {
    super.initState();
    _available = widget.update;
    _load();
  }

  @override
  void dispose() {
    _ownHttp?.close();
    super.dispose();
  }

  Future<void> _load() async {
    InstalledBuild? installed;
    try {
      installed = await widget.platform.installedBuild();
    } on PlatformException {
      installed = null;
    } on MissingPluginException {
      installed = null;
    }
    if (!mounted) return;
    setState(() {
      _installed = installed;
      _busy = false;
    });
    if (_available != null) await _downloadAndInstall();
  }

  void _show({String? status, String? error}) => setState(() {
    _status = status;
    _error = error;
  });

  Future<void> _check() async {
    final installed = _installed;
    if (_busy || installed == null) return;
    setState(() {
      _busy = true;
      _available = null;
      _needsPermission = false;
      _progress = null;
    });
    _show(status: 'Checking for updates…');
    try {
      final latest = await _updates.latest();
      if (!mounted) return;
      if (latest.buildCode > installed.buildCode) {
        setState(() => _available = latest);
        _show(status: 'MyBudget ${latest.label} is available.');
      } else {
        _show(status: 'MyBudget is up to date.');
      }
    } on UpdateException catch (failure) {
      if (mounted) _show(error: failure.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _downloadAndInstall() async {
    final update = _available;
    if (_busy || update == null) return;
    setState(() {
      _busy = true;
      _needsPermission = false;
      _progress = 0;
    });
    _show(status: 'Downloading ${update.label}…');
    try {
      final String folder;
      try {
        folder = await widget.platform.prepareStaging();
      } on PlatformException {
        throw const UpdateException('Couldn’t prepare space for the download.');
      }
      final partial = File('$folder/update.apk.part');
      await _updates.download(
        update,
        partial,
        onProgress: (received) {
          if (mounted) setState(() => _progress = received / update.size);
        },
      );
      await partial.rename('$folder/update.apk');
      if (!mounted) return;
      _show(status: 'Checking the download…');
      await _install(update);
    } on UpdateException catch (failure) {
      if (mounted) _show(error: failure.message);
    } on FileSystemException {
      if (mounted) _show(error: 'Couldn’t save the download on this phone.');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = null;
        });
      }
    }
  }

  Future<void> _install(ReleaseAsset update) async {
    final outcome = await widget.platform.install(update);
    if (!mounted) return;
    if (outcome == InstallOutcome.needsPermission) {
      setState(() => _needsPermission = true);
      _show(
        status:
            'Allow MyBudget to install apps, then come back and tap Install.',
      );
    } else {
      _show(status: 'Android’s installer is open. Follow its prompts.');
    }
  }

  Future<void> _retryInstall() async {
    final update = _available;
    if (_busy || update == null) return;
    setState(() => _busy = true);
    try {
      await _install(update);
    } on UpdateException catch (failure) {
      if (mounted) _show(error: failure.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openSettings() async {
    try {
      await widget.platform.openInstallSettings();
    } on PlatformException {
      _show(error: 'Couldn’t open Android settings.');
    }
  }

  Future<void> _openReleases() async {
    if (!await launchUrl(
          releasesPageUri,
          mode: LaunchMode.externalApplication,
        ) &&
        mounted) {
      _show(error: 'Couldn’t open the browser.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final installed = _installed;
    final available = _available;
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'App updates',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            Card(
              child: ListTile(
                leading: Icon(
                  Icons.phone_android,
                  color: Theme.of(context).colorScheme.primary,
                ),
                title: const Text('Installed version'),
                subtitle: Text(
                  installed == null
                      ? 'Unavailable'
                      : '${installed.versionName} · build ${installed.buildCode}',
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Updates',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'MyBudget checks for a new version when it opens, at '
                      'most every 6 hours. Android asks before installing.',
                    ),
                    if (_status case final status?) ...[
                      const SizedBox(height: 8),
                      Text(status),
                    ],
                    if (_error case final error?) ...[
                      const SizedBox(height: 8),
                      Text(
                        error,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                    if (_progress case final progress?) ...[
                      const SizedBox(height: 12),
                      LinearProgressIndicator(
                        value: progress,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ],
                    if (available != null && available.notes.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        'What’s new',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      Text(available.notes),
                    ],
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        FilledButton.tonalIcon(
                          icon: const Icon(Icons.refresh),
                          onPressed: _busy || installed == null ? null : _check,
                          label: const Text('Check for update'),
                        ),
                        if (available != null && !_needsPermission)
                          FilledButton.icon(
                            icon: const Icon(Icons.download),
                            onPressed: _busy ? null : _downloadAndInstall,
                            label: Text('Install ${available.label}'),
                          ),
                        if (_needsPermission) ...[
                          FilledButton(
                            onPressed: _openSettings,
                            child: const Text('Allow installs'),
                          ),
                          TextButton(
                            onPressed: _busy ? null : _retryInstall,
                            child: const Text('Install'),
                          ),
                        ],
                        OutlinedButton.icon(
                          icon: const Icon(Icons.open_in_new),
                          onPressed: _openReleases,
                          label: const Text('Open Releases'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
