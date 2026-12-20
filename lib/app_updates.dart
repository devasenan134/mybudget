import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

/// The only repository MyBudget checks for Android builds.
const updateRepository = 'devasenan134/mybudget';
final latestReleaseUri = Uri.https(
  'api.github.com',
  '/repos/$updateRepository/releases/latest',
);
final releasesPageUri = Uri.https('github.com', '/$updateRepository/releases');

/// Secure-storage key for the optional GitHub access token.
const updateTokenKey = 'github.updates.token';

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
final _fineGrainedToken = RegExp(r'^github_pat_[A-Za-z0-9_]{22,255}$');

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

bool isFineGrainedToken(String token) => _fineGrainedToken.hasMatch(token);

/// The Android build attached to the latest published MyBudget release.
class ReleaseAsset {
  const ReleaseAsset({
    required this.id,
    required this.buildCode,
    required this.size,
    this.sha256,
  });

  final int id;
  final int buildCode;
  final int size;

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
  return ReleaseAsset(id: id, buildCode: buildCode, size: size, sha256: sha256);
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

  Map<String, String> _headers(String token, String accept) => {
    'Accept': accept,
    'Authorization': 'Bearer $token',
    'X-GitHub-Api-Version': '2022-11-28',
  };

  Future<ReleaseAsset> latest(String token) async {
    final request = http.Request('GET', latestReleaseUri)
      ..followRedirects = false
      ..headers.addAll(_headers(token, 'application/vnd.github+json'));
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
  /// The token goes to api.github.com only; redirected requests carry no
  /// credentials. A partial or oversized file is deleted.
  Future<void> download(
    String token,
    ReleaseAsset asset,
    File target, {
    void Function(int received)? onProgress,
  }) async {
    var uri = Uri.https(
      'api.github.com',
      '/repos/$updateRepository/releases/assets/${asset.id}',
    );
    var headers = _headers(token, 'application/octet-stream');
    try {
      for (var hop = 0; ; hop++) {
        final request = http.Request('GET', uri)
          ..followRedirects = false
          ..headers.addAll(headers);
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
          headers = const {'Accept': 'application/octet-stream'};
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
    401 => const UpdateException(
      'GitHub didn’t accept the access token. Replace or remove it.',
    ),
    403 => const UpdateException(
      'The access token can’t read MyBudget releases. It needs read-only '
      'Contents access to the MyBudget repository.',
    ),
    404 => const UpdateException(
      'No published release was found, or the token can’t see the MyBudget '
      'repository.',
    ),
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
