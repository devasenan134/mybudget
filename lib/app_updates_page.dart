import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_updates.dart';

const _ink = Color(0xff192f28);
const _green = Color(0xff275c48);
const _paper = Color(0xfff8f7f2);

/// Accounts > App updates: checks the MyBudget repository for a newer Android
/// build and hands a verified download to the system installer.
class AppUpdatesPage extends StatefulWidget {
  const AppUpdatesPage({
    super.key,
    required this.storage,
    this.client,
    this.platform = const AppUpdatePlatform(),
  });

  final FlutterSecureStorage storage;
  final http.Client? client;
  final AppUpdatePlatform platform;

  @override
  State<AppUpdatesPage> createState() => _AppUpdatesPageState();
}

class _AppUpdatesPageState extends State<AppUpdatesPage> {
  late final http.Client _http = widget.client ?? http.Client();
  late final UpdateClient _updates = UpdateClient(_http);
  InstalledBuild? _installed;
  bool _hasToken = false;
  bool _busy = true;
  String? _status;
  String? _error;
  ReleaseAsset? _available;
  double? _progress;
  bool _needsPermission = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    if (widget.client == null) _http.close();
    super.dispose();
  }

  Future<void> _load() async {
    InstalledBuild? installed;
    String? token;
    try {
      installed = await widget.platform.installedBuild();
    } on PlatformException {
      installed = null;
    } on MissingPluginException {
      installed = null;
    }
    try {
      token = await widget.storage.read(key: updateTokenKey);
    } on PlatformException {
      token = null;
    }
    if (!mounted) return;
    setState(() {
      _installed = installed;
      _hasToken = token != null;
      _busy = false;
    });
  }

  void _show({String? status, String? error}) => setState(() {
    _status = status;
    _error = error;
  });

  Future<String?> _token() async {
    try {
      return await widget.storage.read(key: updateTokenKey);
    } on PlatformException {
      _show(
        error: 'Couldn’t read the saved token. Remove it and add it again.',
      );
      return null;
    }
  }

  Future<void> _check() async {
    final installed = _installed;
    if (_busy || installed == null) return;
    final token = await _token();
    if (token == null) return;
    setState(() {
      _busy = true;
      _available = null;
      _needsPermission = false;
      _progress = null;
    });
    _show(status: 'Checking GitHub…');
    try {
      final asset = await _updates.latest(token);
      if (!mounted) return;
      if (asset.buildCode > installed.buildCode) {
        setState(() => _available = asset);
        _show(status: 'Build ${asset.buildCode} is available.');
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
    final asset = _available;
    if (_busy || asset == null) return;
    final token = await _token();
    if (token == null) return;
    setState(() {
      _busy = true;
      _needsPermission = false;
      _progress = 0;
    });
    _show(status: 'Downloading build ${asset.buildCode}…');
    try {
      final String folder;
      try {
        folder = await widget.platform.prepareStaging();
      } on PlatformException {
        throw const UpdateException('Couldn’t prepare space for the download.');
      }
      final partial = File('$folder/update.apk.part');
      await _updates.download(
        token,
        asset,
        partial,
        onProgress: (received) {
          if (mounted) setState(() => _progress = received / asset.size);
        },
      );
      await partial.rename('$folder/update.apk');
      if (!mounted) return;
      _show(status: 'Checking the download…');
      await _install(asset);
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

  Future<void> _install(ReleaseAsset asset) async {
    final outcome = await widget.platform.install(asset);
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
    final asset = _available;
    if (_busy || asset == null) return;
    setState(() => _busy = true);
    try {
      await _install(asset);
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

  Future<void> _addToken() async {
    var token = '';
    final entered = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('GitHub access token'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Create a fine-grained token limited to the MyBudget repository '
              'with read-only Contents access. MyBudget sends it only to '
              'api.github.com.',
            ),
            TextField(
              decoration: const InputDecoration(labelText: 'Token'),
              obscureText: true,
              enableSuggestions: false,
              enableIMEPersonalizedLearning: false,
              autocorrect: false,
              onChanged: (value) => token = value.trim(),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, token),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (entered == null || entered.isEmpty || !mounted) return;
    if (!isFineGrainedToken(entered)) {
      _show(
        error:
            'Use a fine-grained token. It starts with github_pat_. '
            'Classic tokens aren’t accepted.',
      );
      return;
    }
    try {
      await widget.storage.write(key: updateTokenKey, value: entered);
    } on PlatformException {
      _show(error: 'Couldn’t save the token on this phone.');
      return;
    }
    if (!mounted) return;
    setState(() => _hasToken = true);
    _show(status: 'Token saved.');
    await _check();
  }

  Future<void> _removeToken() async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Remove the access token?'),
        content: const Text(
          'MyBudget will stop checking GitHub. You can still open Releases '
          'in the browser.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (approved != true || !mounted) return;
    try {
      await widget.storage.delete(key: updateTokenKey);
    } on PlatformException {
      _show(error: 'Couldn’t remove the token. Try again.');
      return;
    }
    if (!mounted) return;
    setState(() {
      _hasToken = false;
      _available = null;
      _needsPermission = false;
    });
    _show(status: 'Token removed.');
  }

  @override
  Widget build(BuildContext context) {
    final installed = _installed;
    final available = _available;
    return Scaffold(
      backgroundColor: _paper,
      appBar: AppBar(
        backgroundColor: _paper,
        title: const Text(
          'App updates',
          style: TextStyle(fontWeight: FontWeight.w800, color: _ink),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
          children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.phone_android, color: _green),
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
                      'Check for updates',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    if (!_hasToken)
                      const Text(
                        'Add an access token to check from here, or open '
                        'Releases in the browser.',
                      ),
                    if (_status case final status?) ...[
                      const SizedBox(height: 6),
                      Text(status),
                    ],
                    if (_error case final error?) ...[
                      const SizedBox(height: 6),
                      Text(
                        error,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                    if (_progress case final progress?) ...[
                      const SizedBox(height: 10),
                      LinearProgressIndicator(value: progress, color: _green),
                    ],
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        if (_hasToken)
                          FilledButton.tonalIcon(
                            icon: const Icon(Icons.refresh),
                            onPressed: _busy || installed == null
                                ? null
                                : _check,
                            label: const Text('Check for update'),
                          ),
                        if (available != null && !_needsPermission)
                          FilledButton.icon(
                            icon: const Icon(Icons.download),
                            onPressed: _busy ? null : _downloadAndInstall,
                            label: Text(
                              'Download and install build '
                              '${available.buildCode}',
                            ),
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
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'GitHub access token',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _hasToken
                          ? 'A token is saved in this phone’s secure storage.'
                          : 'Optional. A fine-grained, read-only Contents '
                                'token for the MyBudget repository only.',
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: [
                        TextButton(
                          onPressed: _busy ? null : _addToken,
                          child: Text(
                            _hasToken ? 'Replace token' : 'Add token',
                          ),
                        ),
                        if (_hasToken)
                          TextButton(
                            onPressed: _busy ? null : _removeToken,
                            child: const Text('Remove token'),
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
