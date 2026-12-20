import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// The only repository MyBudget checks for Android builds.
const updateRepository = 'devasenan134/mybudget';
final latestReleaseUri = Uri.https(
  'api.github.com',
  '/repos/$updateRepository/releases/latest',
);
final releasesPageUri = Uri.https('github.com', '/$updateRepository/releases');

/// Secure-storage key of the access token older builds could save. It is
/// deleted on start; releases are public and need no credentials.
const legacyUpdateTokenKey = 'github.updates.token';

/// Hosts GitHub hands release downloads to. Anything else is refused.
const downloadHosts = {
  'objects.githubusercontent.com',
  'release-assets.githubusercontent.com',
};
const minApkBytes = 1 << 20;
const maxApkBytes = 200 << 20;
const _maxReleaseJsonBytes = 1 << 20;
const _maxRedirects = 3;
const _maxBuildCode = 2100000000; // Android's versionCode ceiling.
const _requestTimeout = Duration(seconds: 30);
const _chunkTimeout = Duration(seconds: 60);

final _assetName = RegExp(
  r'^MyBudget-android-arm64-build-([1-9][0-9]{0,9})\.apk$',
);
final _assetDigest = RegExp(r'^sha256:([0-9a-f]{64})$');
final _releaseTag = RegExp(r'^v([0-9]{1,4}\.[0-9]{1,4}\.[0-9]{1,4})$');
const _maxNotesLength = 2000;

/// A failure with a message that is safe to show and never contains secrets.
class UpdateException implements Exception {
  const UpdateException(this.message);
  final String message;

  @override
  String toString() => 'UpdateException';
}

const _offline = UpdateException(
  'Couldn’t reach GitHub. Check the connection and try again.',
);
const _badFormat = UpdateException(
  'GitHub returned release details MyBudget can’t read.',
);

/// The Android build attached to the latest published MyBudget release.
class ReleaseAsset {
  const ReleaseAsset({
    required this.id,
    required this.buildCode,
    required this.size,
    this.sha256,
    this.versionName,
    this.notes = '',
  });

  final int id;
  final int buildCode;
  final int size;

  /// Release name from the vX.Y.Z tag, when the tag follows that form.
  final String? versionName;

  /// Release notes, shortened for display.
  final String notes;

  String get label => versionName == null
      ? 'build $buildCode'
      : '$versionName (build $buildCode)';

  /// Lower-case hex digest, when GitHub reports one.
  final String? sha256;
}

/// Picks the single Android build from a latest-release response.
ReleaseAsset parseLatestRelease(Object? json) {
  if (json is! Map<String, dynamic> ||
      json['draft'] != false ||
      json['prerelease'] != false ||
      json['assets'] is! List) {
    throw _badFormat;
  }
  final matches = [
    for (final asset in json['assets'] as List)
      if (asset is Map<String, dynamic> &&
          asset['name'] is String &&
          _assetName.hasMatch(asset['name'] as String))
        asset,
  ];
  if (matches.isEmpty) {
    throw const UpdateException(
      'The latest release has no MyBudget Android build attached.',
    );
  }
  if (matches.length > 1) {
    throw const UpdateException(
      'The latest release has more than one Android build attached.',
    );
  }
  final asset = matches.single;
  final buildCode = int.parse(
    _assetName.firstMatch(asset['name'] as String)![1]!,
  );
  final id = asset['id'];
  final size = asset['size'];
  final digest = asset['digest'];
  if (buildCode > _maxBuildCode ||
      id is! int ||
      id <= 0 ||
      size is! int ||
      asset['state'] != 'uploaded') {
    throw _badFormat;
  }
  if (size < minApkBytes || size > maxApkBytes) {
    throw const UpdateException(
      'The Android build in the latest release has an unexpected size.',
    );
  }
  String? sha256;
  if (digest != null) {
    final match = digest is String ? _assetDigest.firstMatch(digest) : null;
    if (match == null) throw _badFormat;
    sha256 = match[1];
  }
  final tag = json['tag_name'];
  final body = json['body'];
  final notes = body is String ? body.trim() : '';
  return ReleaseAsset(
    id: id,
    buildCode: buildCode,
    size: size,
    sha256: sha256,
    versionName: tag is String ? (_releaseTag.firstMatch(tag)?[1]) : null,
    notes: notes.length > _maxNotesLength
        ? '${notes.substring(0, _maxNotesLength)}…'
        : notes,
  );
}

/// Accepts a redirect only to a GitHub download host over plain HTTPS.
Uri? safeDownloadRedirect(Uri from, String? location) {
  if (location == null) return null;
  final Uri target;
  try {
    target = from.resolve(location);
  } on FormatException {
    return null;
  }
  final ok =
      target.scheme == 'https' &&
      target.userInfo.isEmpty &&
      (!target.hasPort || target.port == 443) &&
      downloadHosts.contains(target.host.toLowerCase());
  return ok ? target : null;
}

/// Talks to the GitHub REST API for the fixed MyBudget repository.
class UpdateClient {
  UpdateClient(this._http);

  final http.Client _http;

  static const _apiHeaders = {
    'Accept': 'application/vnd.github+json',
    'X-GitHub-Api-Version': '2022-11-28',
  };

  Future<ReleaseAsset> latest() async {
    final request = http.Request('GET', latestReleaseUri)
      ..followRedirects = false
      ..headers.addAll(_apiHeaders);
    final http.StreamedResponse response;
    final List<int> body;
    try {
      response = await _http.send(request).timeout(_requestTimeout);
      if (response.statusCode != 200) {
        unawaited(response.stream.drain<void>().catchError((_) {}));
        throw _statusFailure(response);
      }
      body = await _readCapped(response.stream, _maxReleaseJsonBytes);
    } on UpdateException {
      rethrow;
    } on Exception {
      throw _offline;
    }
    try {
      return parseLatestRelease(jsonDecode(utf8.decode(body)));
    } on UpdateException {
      rethrow;
    } on FormatException {
      throw _badFormat;
    }
  }

  /// Streams [asset] into [target], following only safe redirects.
  ///
  /// No request carries credentials. A partial or oversized file is deleted.
  Future<void> download(
    ReleaseAsset asset,
    File target, {
    void Function(int received)? onProgress,
  }) async {
    var uri = Uri.https(
      'api.github.com',
      '/repos/$updateRepository/releases/assets/${asset.id}',
    );
    try {
      for (var hop = 0; ; hop++) {
        final request = http.Request('GET', uri)
          ..followRedirects = false
          ..headers['Accept'] = 'application/octet-stream';
        final response = await _http.send(request).timeout(_requestTimeout);
        if (response.isRedirect || _isRedirect(response.statusCode)) {
          unawaited(response.stream.drain<void>().catchError((_) {}));
          final next = safeDownloadRedirect(uri, response.headers['location']);
          if (next == null || hop >= _maxRedirects) {
            throw const UpdateException(
              'GitHub sent the download somewhere MyBudget doesn’t trust.',
            );
          }
          uri = next;
          continue;
        }
        if (response.statusCode != 200) {
          unawaited(response.stream.drain<void>().catchError((_) {}));
          throw _statusFailure(response);
        }
        final length = response.contentLength;
        if (length != null && length != asset.size) {
          unawaited(response.stream.drain<void>().catchError((_) {}));
          throw _sizeMismatch;
        }
        await _writeCapped(response.stream, target, asset.size, onProgress);
        return;
      }
    } on UpdateException {
      await _discard(target);
      rethrow;
    } on Exception {
      await _discard(target);
      throw _offline;
    }
  }
}

const _sizeMismatch = UpdateException(
  'The download size didn’t match the release. It was discarded.',
);

bool _isRedirect(int status) => status >= 300 && status < 400;

UpdateException _statusFailure(http.BaseResponse response) {
  final status = response.statusCode;
  if (status == 429 ||
      (status == 403 && response.headers['x-ratelimit-remaining'] == '0')) {
    return const UpdateException(
      'GitHub is limiting requests right now. Try again later.',
    );
  }
  return switch (status) {
    404 => const UpdateException('No published MyBudget release was found.'),
    _ when _isRedirect(status) => const UpdateException(
      'GitHub answered with an unexpected redirect.',
    ),
    _ => UpdateException(
      'GitHub returned an error (status $status). Try again later.',
    ),
  };
}

Future<List<int>> _readCapped(Stream<List<int>> stream, int limit) async {
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in stream.timeout(_chunkTimeout)) {
    bytes.add(chunk);
    if (bytes.length > limit) throw _badFormat;
  }
  return bytes.takeBytes();
}

Future<void> _writeCapped(
  Stream<List<int>> stream,
  File target,
  int expected,
  void Function(int received)? onProgress,
) async {
  final sink = target.openWrite();
  var received = 0;
  try {
    await for (final chunk in stream.timeout(_chunkTimeout)) {
      received += chunk.length;
      if (received > expected) throw _sizeMismatch;
      sink.add(chunk);
      onProgress?.call(received);
    }
  } finally {
    await sink.close();
  }
  if (received != expected) throw _sizeMismatch;
}

Future<void> _discard(File file) async {
  try {
    if (await file.exists()) await file.delete();
  } on FileSystemException {
    // Staging is cleared again before the next download.
  }
}

/// The installed build and the Android side of staging and installing.
class InstalledBuild {
  const InstalledBuild(this.versionName, this.buildCode);
  final String versionName;
  final int buildCode;
}

enum InstallOutcome { started, needsPermission }

class AppUpdatePlatform {
  const AppUpdatePlatform();

  static const _channel = MethodChannel('mybudget/app_updates');

  Future<InstalledBuild> installedBuild() async {
    final info = await _channel.invokeMapMethod<String, Object?>(
      'installedBuild',
    );
    return InstalledBuild(
      info?['versionName'] as String? ?? '',
      info?['versionCode'] as int? ?? 0,
    );
  }

  /// Empties the update cache folder and returns its path.
  Future<String> prepareStaging() async =>
      (await _channel.invokeMethod<String>('prepareStaging'))!;

  Future<void> openInstallSettings() =>
      _channel.invokeMethod<void>('openInstallSettings');

  /// Verifies the staged APK on the device, then opens the system installer.
  Future<InstallOutcome> install(ReleaseAsset asset) async {
    try {
      await _channel.invokeMethod<void>('install', {
        'versionCode': asset.buildCode,
        'sha256': asset.sha256,
      });
      return InstallOutcome.started;
    } on PlatformException catch (failure) {
      if (failure.code == 'permission') return InstallOutcome.needsPermission;
      throw UpdateException(switch (failure.code) {
        'digest' =>
          'The download didn’t match the checksum GitHub published. '
              'It was discarded.',
        'package' => 'The download isn’t a MyBudget build.',
        'version' =>
          'The build number inside the APK doesn’t match its release file '
              'name.',
        'signature' =>
          'The update is signed with a different key than this app, so '
              'Android would refuse it.',
        'installer' => 'No app installer is available on this phone.',
        _ => 'The downloaded file isn’t a valid Android app.',
      });
    }
  }
}

/// Checks for a newer build when the app starts, at most every few hours.
class UpdateChecker {
  UpdateChecker(
    this.client,
    this.preferences, {
    this.platform = const AppUpdatePlatform(),
  });

  final UpdateClient client;
  final SharedPreferences preferences;
  final AppUpdatePlatform platform;

  static const _lastCheckKey = 'updates.lastCheck';
  static const _dismissedKey = 'updates.dismissedBuild';
  static const checkEvery = Duration(hours: 6);

  /// A newer build the person hasn't dismissed, or null. Never throws.
  Future<ReleaseAsset?> checkOnStart(DateTime now) async {
    final last = preferences.getInt(_lastCheckKey);
    if (last != null &&
        now.difference(DateTime.fromMillisecondsSinceEpoch(last)) <
            checkEvery) {
      return null;
    }
    try {
      final installed = await platform.installedBuild();
      final latest = await client.latest();
      await preferences.setInt(_lastCheckKey, now.millisecondsSinceEpoch);
      final dismissed = preferences.getInt(_dismissedKey);
      return latest.buildCode > installed.buildCode &&
              latest.buildCode != dismissed
          ? latest
          : null;
    } on UpdateException {
      return null;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Stops the start-up prompt for [asset]; a later build prompts again.
  Future<void> dismiss(ReleaseAsset asset) =>
      preferences.setInt(_dismissedKey, asset.buildCode);
}
