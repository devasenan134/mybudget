import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/app_updates.dart';
import 'package:mybudget/app_updates_page.dart';
import 'package:mybudget/bank_store.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/simplefin.dart';
import 'package:shared_preferences/shared_preferences.dart';

const token = 'github_pat_11AAAAAAA0abcdefghijklmnopqrstuvwxyz';
const apkSize = 1 << 20;

class FakePlatform extends AppUpdatePlatform {
  FakePlatform(this.folder);
  final Directory folder;
  InstallOutcome outcome = InstallOutcome.needsPermission;
  ReleaseAsset? installed;
  var settingsOpened = 0;

  @override
  Future<InstalledBuild> installedBuild() async =>
      const InstalledBuild('0.2.1', 5005);

  @override
  Future<String> prepareStaging() async => folder.path;

  @override
  Future<void> openInstallSettings() async => settingsOpened++;

  @override
  Future<InstallOutcome> install(ReleaseAsset asset) async {
    installed = asset;
    return outcome;
  }
}

http.Client github({int build = 5006}) =>
    MockClient.streaming((request, _) async {
      if (request.url.path.endsWith('/releases/latest')) {
        final body = jsonEncode({
          'draft': false,
          'prerelease': false,
          'assets': [
            {
              'id': 7,
              'name': 'MyBudget-android-arm64-build-$build.apk',
              'size': apkSize,
              'state': 'uploaded',
            },
          ],
        });
        return http.StreamedResponse(Stream.value(utf8.encode(body)), 200);
      }
      return http.StreamedResponse(
        Stream.value(List.filled(apkSize, 0)),
        200,
        contentLength: apkSize,
      );
    });

Future<void> addToken(WidgetTester tester, String value) async {
  await tester.tap(find.text('Add token'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), value);
  await tester.tap(find.text('Save'));
  await tester.pumpAndSettle();
}

void main() {
  late Directory folder;
  setUp(() async {
    folder = await Directory.systemTemp.createTemp('mb-page');
    FlutterSecureStorage.setMockInitialValues({});
  });
  tearDown(() => folder.delete(recursive: true));

  testWidgets('without a token only the browser fallback is offered', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AppUpdatesPage(
          storage: const FlutterSecureStorage(),
          client: github(),
          platform: FakePlatform(folder),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('0.2.1 · build 5005'), findsOneWidget);
    expect(find.text('Check for update'), findsNothing);
    expect(find.text('Open Releases'), findsOneWidget);

    await addToken(tester, 'ghp_${'a' * 36}');
    expect(find.textContaining('fine-grained token'), findsWidgets);
    expect(
      await const FlutterSecureStorage().read(key: updateTokenKey),
      isNull,
    );
  });

  testWidgets('a saved token finds the update and asks for install access', (
    tester,
  ) async {
    final platform = FakePlatform(folder);
    await tester.pumpWidget(
      MaterialApp(
        home: AppUpdatesPage(
          storage: const FlutterSecureStorage(),
          client: github(),
          platform: platform,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() => addToken(tester, token));
    await tester.pumpAndSettle();
    expect(await const FlutterSecureStorage().read(key: updateTokenKey), token);
    expect(find.text('Build 5006 is available.'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.text('Download and install build 5006'));
      for (var i = 0; i < 50 && platform.installed == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(platform.installed?.buildCode, 5006);
    expect(File('${folder.path}/update.apk').lengthSync(), apkSize);
    expect(File('${folder.path}/update.apk.part').existsSync(), isFalse);
    await tester.tap(find.text('Allow installs'));
    expect(platform.settingsOpened, 1);

    await tester.tap(find.text('Remove token'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(
      await const FlutterSecureStorage().read(key: updateTokenKey),
      isNull,
    );
    expect(find.text('Add token'), findsOneWidget);
    expect(find.textContaining('Download and install'), findsNothing);
  });

  testWidgets('an equal or older build reports up to date', (tester) async {
    FlutterSecureStorage.setMockInitialValues({updateTokenKey: token});
    await tester.pumpWidget(
      MaterialApp(
        home: AppUpdatesPage(
          storage: const FlutterSecureStorage(),
          client: github(build: 5005),
          platform: FakePlatform(folder),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('Check for update'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(find.text('MyBudget is up to date.'), findsOneWidget);
    expect(find.textContaining('Download and install'), findsNothing);
  });

  testWidgets('Accounts opens App updates', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      MyBudget(
        preferences: preferences,
        bankStore: BankStore(
          preferences,
          SimpleFin(MockClient((_) async => http.Response('', 500))),
          const FlutterSecureStorage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Accounts'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('App updates'), 200);
    await tester.tap(find.text('App updates'));
    await tester.pumpAndSettle();
    expect(find.text('GitHub access token'), findsOneWidget);
    expect(find.text('Open Releases'), findsOneWidget);
  });
}
