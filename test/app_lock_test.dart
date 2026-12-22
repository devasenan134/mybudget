import 'package:flutter/widgets.dart' show AppLifecycleState, Scrollable;
import 'package:flutter_test/flutter_test.dart';
import 'package:mybudget/app_lock.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/main.dart';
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

void main() {
  late SharedPreferences preferences;
  late BudgetDb db;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    db = BudgetDb.memory(preferences);
  });

  testWidgets('a locked app opens only after the prompt succeeds', (
    tester,
  ) async {
    db.setSetting('lock', 'true');
    final lock = FakeLock([false, true]);
    await tester.pumpWidget(
      MyBudget(preferences: preferences, database: db, appLock: lock),
    );
    await tester.pumpAndSettle();
    expect(find.text('Margin is locked'), findsOneWidget);
    expect(find.text('Monthly overview'), findsNothing);
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(find.text('Monthly overview'), findsOneWidget);
    expect(lock.asked, 2);

    // A quick trip away, like the share sheet, doesn't lock again.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Margin is locked'), findsNothing);
  });

  testWidgets('turning the lock on asks first', (tester) async {
    final lock = FakeLock([false, true]);
    await tester.pumpWidget(
      MyBudget(preferences: preferences, database: db, appLock: lock),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('App lock'), 300);
    await Scrollable.ensureVisible(
      tester.element(find.text('App lock')),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('App lock'));
    await tester.pumpAndSettle();
    expect(lock.asked, 1);
    expect(db.setting('lock'), isNull);
    await tester.tap(find.text('App lock'));
    await tester.pumpAndSettle();
    expect(db.setting('lock'), 'true');
  });

  testWidgets('without a lock service the setting is hidden', (tester) async {
    await tester.pumpWidget(MyBudget(preferences: preferences, database: db));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Hide income'), 300);
    expect(find.text('App lock'), findsNothing);
  });
}
