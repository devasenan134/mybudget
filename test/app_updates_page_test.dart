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

const apkSize = 1 << 20;

class FakePlatform extends AppUpdatePlatform {
  FakePlatform(this.folder);
  final Directory folder;
  InstallOutcome outcome = InstallOutcome.needsPermission;
  ReleaseAsset? installed;
  var settingsOpened = 0;

  @override
  Future<InstalledBuild> installedBuild() async =>
      const InstalledBuild('0.3.1', 5008);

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

UpdateClient github({int build = 5009}) => UpdateClient(
  MockClient.streaming((request, _) async {
    if (request.url.path.endsWith('/releases/latest')) {
      final body = jsonEncode({
        'tag_name': 'v0.3.2',
        'body': 'SimpleFin sync fixes.',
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
  }),
);

/// Lets real file and HTTP futures finish until [done] holds.
Future<void> settle(WidgetTester tester, bool Function() done) async {
  await tester.runAsync(() async {
    for (var i = 0; i < 100 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await tester.pump();
    }
  });
  await tester.pumpAndSettle();
}

void main() {
  late Directory folder;
  setUp(() async {
    folder = await Directory.systemTemp.createTemp('mb-page');
    FlutterSecureStorage.setMockInitialValues({});
  });
  tearDown(() => folder.delete(recursive: true));

  testWidgets('finds a newer build, downloads it and asks for install access', (
    tester,
  ) async {
    final platform = FakePlatform(folder);
    await tester.pumpWidget(
      MaterialApp(
        home: AppUpdatesPage(client: github(), platform: platform),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('0.3.1 · build 5008'), findsOneWidget);
    expect(find.text('Open Releases'), findsOneWidget);

    await tester.tap(find.text('Check for update'));
    await settle(
      tester,
      () => find.text('Install 0.3.2 (build 5009)').evaluate().isNotEmpty,
    );
    expect(find.text('SimpleFin sync fixes.'), findsOneWidget);

    await tester.tap(find.text('Install 0.3.2 (build 5009)'));
    await settle(tester, () => platform.installed != null);
    expect(platform.installed?.buildCode, 5009);
    expect(File('${folder.path}/update.apk').lengthSync(), apkSize);
    expect(File('${folder.path}/update.apk.part').existsSync(), isFalse);
    await tester.tap(find.text('Allow installs'));
    expect(platform.settingsOpened, 1);
  });

  testWidgets('an equal or older build reports up to date', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AppUpdatesPage(
          client: github(build: 5008),
          platform: FakePlatform(folder),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check for update'));
    await settle(
      tester,
      () => find.text('MyBudget is up to date.').evaluate().isNotEmpty,
    );
    expect(find.textContaining('Install 0.3.2'), findsNothing);
  });

  Future<(SharedPreferences, FakePlatform)> openWallet(
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final platform = FakePlatform(folder)..outcome = InstallOutcome.started;
    await tester.pumpWidget(
      MyBudget(
        preferences: preferences,
        bankStore: BankStore(
          preferences,
          SimpleFin(MockClient((_) async => http.Response('', 500))),
          const FlutterSecureStorage(),
        ),
        updates: UpdateChecker(github(), preferences, platform: platform),
      ),
    );
    await settle(
      tester,
      () => find.text('MyBudget 0.3.2 is available').evaluate().isNotEmpty,
    );
    return (preferences, platform);
  }

  testWidgets('start-up prompt installs on Update', (tester) async {
    final (_, platform) = await openWallet(tester);
    expect(find.text('SimpleFin sync fixes.'), findsOneWidget);
    await tester.tap(find.text('Update'));
    await settle(tester, () => platform.installed != null);
    expect(platform.installed?.buildCode, 5009);
    expect(
      find.text('Android’s installer is open. Follow its prompts.'),
      findsOneWidget,
    );
  });

  testWidgets('Later hides the prompt for that build', (tester) async {
    final (preferences, platform) = await openWallet(tester);
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    expect(find.text('MyBudget 0.3.2 is available'), findsNothing);
    expect(preferences.getInt('updates.dismissedBuild'), 5009);
    expect(platform.installed, isNull);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('App updates'), 200);
    await tester.ensureVisible(find.text('App updates'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('App updates'));
    await tester.pumpAndSettle();
    expect(find.text('Check for update'), findsOneWidget);
    expect(find.text('Open Releases'), findsOneWidget);
  });
}
