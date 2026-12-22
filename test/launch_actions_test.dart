import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/android_extras.dart';
import 'package:mybudget/app_lock.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/wallet_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeLock extends AppLock {
  FakeLock(this.answers);
  final List<bool> answers;
  int asked = 0;

  @override
  Future<bool> get supported async => true;

  @override
  Future<bool> unlock(String reason) async => answers[asked++];
}

/// Android sending an "add" request, as a shortcut or the tile does.
Future<void> sendAdd(WidgetTester tester, String kind) =>
    tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      LaunchActions.channel.name,
      LaunchActions.channel.codec.encodeMethodCall(MethodCall('add', kind)),
      (_) {},
    );

void main() {
  late SharedPreferences preferences;
  late BudgetDb db;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    db = BudgetDb.memory(preferences);
    db.addManualAccount(
      name: 'Cash',
      currency: 'CAD',
      isCard: false,
      color: 0xff13b886,
      icon: 'cash',
      balance: 0,
      today: DateTime(2026, 12, 1),
    );
  });

  Kind selectedKind(WidgetTester tester) => tester
      .widget<SegmentedButton<Kind>>(find.byType(SegmentedButton<Kind>))
      .selected
      .single;

  testWidgets('a shortcut opens the new-transaction sheet with its type', (
    tester,
  ) async {
    await tester.pumpWidget(MyBudget(preferences: preferences, database: db));
    await tester.pumpAndSettle();
    await sendAdd(tester, 'income');
    await tester.pumpAndSettle();
    expect(selectedKind(tester), Kind.income);
  });

  testWidgets('a request while locked waits for the unlock', (tester) async {
    db.setSetting('lock', 'true');
    final lock = FakeLock([false, true]);
    await tester.pumpWidget(
      MyBudget(preferences: preferences, database: db, appLock: lock),
    );
    await tester.pumpAndSettle();
    await sendAdd(tester, 'transfer');
    await tester.pumpAndSettle();
    expect(find.byType(SegmentedButton<Kind>), findsNothing);
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(selectedKind(tester), Kind.transfer);
  });
}
