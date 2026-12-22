import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mybudget/budget_db.dart';
import 'package:mybudget/main.dart';
import 'package:mybudget/reminder.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

class FakeReminder extends Reminder {
  FakeReminder({this.allowed = true}) : super(tz.UTC);
  final bool allowed;
  TimeOfDay? scheduled;
  int cancelled = 0;

  @override
  Future<bool> allow() async => allowed;

  @override
  Future<void> schedule(TimeOfDay time) async => scheduled = time;

  @override
  Future<void> cancel() async => cancelled++;
}

void main() {
  Future<BudgetDb> openSettings(WidgetTester tester, Reminder reminder) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final db = BudgetDb.memory(preferences);
    await tester.pumpWidget(
      MyBudget(preferences: preferences, database: db, reminder: reminder),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Daily reminder'), 300);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -200));
    await tester.pumpAndSettle();
    return db;
  }

  testWidgets('turning the reminder on picks a time and schedules it', (
    tester,
  ) async {
    final reminder = FakeReminder();
    final db = await openSettings(tester, reminder);
    await tester.tap(find.text('Daily reminder'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(reminder.scheduled, const TimeOfDay(hour: 20, minute: 0));
    expect(db.setting('reminder'), '20:00');
    expect(find.textContaining('Every day at'), findsOneWidget);

    await tester.tap(find.text('Daily reminder'));
    await tester.pumpAndSettle();
    expect(reminder.cancelled, 1);
    expect(db.setting('reminder'), isNull);
  });

  testWidgets('denied notifications leave the reminder off', (tester) async {
    final reminder = FakeReminder(allowed: false);
    final db = await openSettings(tester, reminder);
    await tester.tap(find.text('Daily reminder'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(reminder.scheduled, isNull);
    expect(db.setting('reminder'), isNull);
    expect(find.textContaining('Notifications are off'), findsOneWidget);
  });
}
