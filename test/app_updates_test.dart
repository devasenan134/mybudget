import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mybudget/app_updates.dart';
import 'package:shared_preferences/shared_preferences.dart';

const apkSize = 2 << 20;
final digest = 'a' * 64;

Map<String, dynamic> asset({
  String name = 'MyBudget-android-arm64-build-5006.apk',
  int id = 42,
  int size = apkSize,
  String state = 'uploaded',
  Object? digest,
}) => {'id': id, 'name': name, 'size': size, 'state': state, 'digest': ?digest};

Map<String, dynamic> release(List<Map<String, dynamic>> assets) => {
  'tag_name': 'v0.3.2',
  'body': 'SimpleFin sync fixes.',
  'draft': false,
  'prerelease': false,
  'assets': assets,
};

Matcher failsWith(String text) => throwsA(
  isA<UpdateException>().having((e) => e.message, 'message', contains(text)),
);

void main() {
  group('parseLatestRelease', () {
    test('reads the single Android build and its digest', () {
      final parsed = parseLatestRelease(
        release([
          asset(name: 'notes.txt', id: 1),
          asset(digest: 'sha256:$digest'),
        ]),
      );
      expect(parsed.id, 42);
      expect(parsed.buildCode, 5006);
      expect(parsed.size, apkSize);
      expect(parsed.sha256, digest);
      expect(parsed.versionName, '0.3.2');
      expect(parsed.notes, 'SimpleFin sync fixes.');
      expect(parsed.label, '0.3.2 (build 5006)');
    });

    test('tolerates odd tags and caps long notes', () {
      final parsed = parseLatestRelease({
        ...release([asset()]),
        'tag_name': 'nightly',
        'body': 'x' * 5000,
      });
      expect(parsed.versionName, isNull);
      expect(parsed.label, 'build 5006');
      expect(parsed.notes.length, 2001);
    });

    test('rejects names outside the exact convention', () {
      for (final name in [
        'MyBudget-android-arm64-build-0.apk',
        'MyBudget-android-arm64-build-05006.apk',
        'MyBudget-android-arm64-build-5006.apk.zip',
        'mybudget-android-arm64-build-5006.apk',
        'MyBudget-android-x86_64-build-5006.apk',
        'MyBudget-android-arm64-build-5006 .apk',
        '../MyBudget-android-arm64-build-5006.apk',
        'MyBudget-android-arm64-build-99999999999.apk',
      ]) {
        expect(
          () => parseLatestRelease(release([asset(name: name)])),
          throwsA(isA<UpdateException>()),
          reason: name,
        );
      }
    });

    test('rejects ambiguous, oversized, unfinished or malformed assets', () {
      expect(
        () => parseLatestRelease(
          release([
            asset(),
            asset(name: 'MyBudget-android-arm64-build-5007.apk'),
          ]),
        ),
        failsWith('more than one'),
      );
      expect(
        () => parseLatestRelease(release([asset(size: maxApkBytes + 1)])),
        failsWith('unexpected size'),
      );
      expect(
        () => parseLatestRelease(release([asset(size: 10)])),
        failsWith('unexpected size'),
      );
      expect(
        () => parseLatestRelease(release([asset(state: 'starter')])),
        throwsA(isA<UpdateException>()),
      );
      expect(
        () => parseLatestRelease(release([asset(digest: 'md5:abc')])),
        throwsA(isA<UpdateException>()),
      );
      expect(
        () => parseLatestRelease({
          ...release([asset()]),
          'prerelease': true,
        }),
        throwsA(isA<UpdateException>()),
      );
    });
  });

  group('safeDownloadRedirect', () {
    final from = Uri.parse(
      'https://api.github.com/repos/devasenan134/mybudget/releases/assets/42',
    );

    test('allows GitHub download hosts over HTTPS', () {
      expect(
        safeDownloadRedirect(
          from,
          'https://release-assets.githubusercontent.com/x?sig=1',
        )?.host,
        'release-assets.githubusercontent.com',
      );
    });

    test('refuses other hosts, schemes, ports and credentials', () {
      for (final location in [
        null,
        'http://objects.githubusercontent.com/x',
        'https://evil.example/x',
        'https://objects.githubusercontent.com.evil.example/x',
        'https://user:pass@objects.githubusercontent.com/x',
        'https://objects.githubusercontent.com:8443/x',
        '/repos/other/asset',
      ]) {
        expect(safeDownloadRedirect(from, location), isNull, reason: location);
      }
    });
  });

  group('UpdateClient', () {
    late Directory folder;
    setUp(() async => folder = await Directory.systemTemp.createTemp('mb'));
    tearDown(() => folder.delete(recursive: true));

    test('checks the fixed release endpoint without credentials', () async {
      late http.BaseRequest seen;
      final client = MockClient((request) async {
        seen = request;
        return http.Response(jsonEncode(release([asset()])), 200);
      });
      final latest = await UpdateClient(client).latest();
      expect(latest.buildCode, 5006);
      expect(seen.url, latestReleaseUri);
      expect(seen.headers.containsKey('Authorization'), isFalse);
      expect(seen.followRedirects, isFalse);
    });

    test('maps GitHub failures to fixed messages', () async {
      for (final (status, headers, text) in [
        (403, {'x-ratelimit-remaining': '0'}, 'limiting'),
        (429, <String, String>{}, 'limiting'),
        (500, <String, String>{}, 'status 500'),
        (404, <String, String>{}, 'No published'),
        (301, {'location': 'https://api.github.com/x'}, 'redirect'),
      ]) {
        final client = MockClient(
          (_) async => http.Response('', status, headers: headers),
        );
        await expectLater(UpdateClient(client).latest(), failsWith(text));
      }
      final offline = MockClient(
        (_) async => throw const SocketException('host lookup failed'),
      );
      await expectLater(
        UpdateClient(offline).latest(),
        failsWith('Couldn’t reach GitHub'),
      );
    });

    test('downloads through a safe redirect without credentials', () async {
      final requests = <http.BaseRequest>[];
      final client = MockClient.streaming((request, _) async {
        requests.add(request);
        if (request.url.host == 'api.github.com') {
          return http.StreamedResponse(
            const Stream.empty(),
            302,
            headers: {
              'location': 'https://objects.githubusercontent.com/blob?sig=x',
            },
          );
        }
        return http.StreamedResponse(
          Stream.fromIterable([List.filled(apkSize, 1)]),
          200,
          contentLength: apkSize,
        );
      });
      final target = File('${folder.path}/update.apk.part');
      final latest = parseLatestRelease(release([asset()]));
      var progress = 0;
      await UpdateClient(
        client,
      ).download(latest, target, onProgress: (received) => progress = received);
      expect(await target.length(), apkSize);
      expect(progress, apkSize);
      expect(
        requests.first.url.path,
        '/repos/devasenan134/mybudget/releases/assets/42',
      );
      expect(requests.last.url.host, 'objects.githubusercontent.com');
      expect(
        requests.every((r) => !r.headers.containsKey('Authorization')),
        isTrue,
      );
      expect(requests.every((r) => !r.followRedirects), isTrue);
    });

    test('refuses an untrusted redirect and leaves no file', () async {
      final client = MockClient.streaming(
        (_, _) async => http.StreamedResponse(
          const Stream.empty(),
          302,
          headers: {'location': 'https://evil.example/apk'},
        ),
      );
      final target = File('${folder.path}/update.apk.part');
      await expectLater(
        UpdateClient(client)
            .download(parseLatestRelease(release([asset()])), target),
        failsWith('doesn’t trust'),
      );
      expect(target.existsSync(), isFalse);
    });

    test('discards downloads larger or smaller than the release', () async {
      for (final bytes in [apkSize + 1, apkSize - 1]) {
        final client = MockClient.streaming(
          (_, _) async => http.StreamedResponse(
            Stream.fromIterable([List.filled(bytes, 1)]),
            200,
          ),
        );
        final target = File('${folder.path}/update.apk.part');
        await expectLater(
          UpdateClient(client)
              .download(parseLatestRelease(release([asset()])), target),
          failsWith('size'),
        );
        expect(target.existsSync(), isFalse);
      }
    });
  });

  group('UpdateChecker', () {
    final now = DateTime(2026, 12, 21, 9);

    Future<(UpdateChecker, List<int>)> checker({int build = 5009}) async {
      SharedPreferences.setMockInitialValues({});
      final calls = <int>[];
      final client = MockClient((_) async {
        calls.add(1);
        return http.Response(
          jsonEncode(
            release([asset(name: 'MyBudget-android-arm64-build-$build.apk')]),
          ),
          200,
        );
      });
      return (
        UpdateChecker(
          UpdateClient(client),
          await SharedPreferences.getInstance(),
          platform: const _Installed(5008),
        ),
        calls,
      );
    }

    test('offers a newer build once per interval', () async {
      final (updates, calls) = await checker();
      expect((await updates.checkOnStart(now))?.buildCode, 5009);
      expect(
        await updates.checkOnStart(now.add(const Duration(hours: 1))),
        isNull,
      );
      expect(calls, hasLength(1));
      expect(
        (await updates.checkOnStart(now.add(UpdateChecker.checkEvery)))
            ?.buildCode,
        5009,
      );
    });

    test('stays quiet for dismissed, equal or older builds', () async {
      final (updates, _) = await checker();
      final found = await updates.checkOnStart(now);
      await updates.dismiss(found!);
      expect(
        await updates.checkOnStart(now.add(UpdateChecker.checkEvery)),
        isNull,
      );
      final (current, _) = await checker(build: 5008);
      expect(await current.checkOnStart(now), isNull);
    });
  });
}

class _Installed extends AppUpdatePlatform {
  const _Installed(this.build);
  final int build;

  @override
  Future<InstalledBuild> installedBuild() async =>
      InstalledBuild('0.3.1', build);
}
