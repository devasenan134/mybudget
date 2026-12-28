import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:material_ui/material_ui.dart' show TimeOfDay;
import 'package:timezone/timezone.dart' as tz;

/// The daily "review your transactions" notification, bill reminders and
/// budget warnings.
class Reminder {
  Reminder(this.zone);

  /// Reminders fire at the chosen time in the reporting time zone.
  final tz.Location zone;
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  static const _id = 1;

  Future<AndroidFlutterLocalNotificationsPlugin?> _android() async {
    if (!_ready) {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_notification'),
        ),
      );
      _ready = true;
    }
    return _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
  }

  /// Asks for notification permission on Android 13 and later.
  Future<bool> allow() async =>
      await (await _android())?.requestNotificationsPermission() ?? false;

  /// Shows the reminder every day at [time], replacing any earlier one.
  /// Inexact, so no exact-alarm permission is needed; it may come a few
  /// minutes late.
  Future<void> schedule(TimeOfDay time) async {
    await _android();
    final now = tz.TZDateTime.now(zone);
    var next = tz.TZDateTime(
      zone,
      now.year,
      now.month,
      now.day,
      time.hour,
      time.minute,
    );
    if (!next.isAfter(now)) {
      next = tz.TZDateTime(
        zone,
        now.year,
        now.month,
        now.day + 1,
        time.hour,
        time.minute,
      );
    }
    await _plugin.zonedSchedule(
      id: _id,
      scheduledDate: next,
      title: 'Margin',
      body: 'Take a minute to check today’s transactions.',
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'daily_reminder',
          'Daily reminder',
          channelDescription: 'A daily nudge to review your transactions',
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  /// Bill reminders use [_firstBill] and the ids after it.
  static const _firstBill = 1000;

  /// Replaces every bill reminder: from 9:00 (Android may take up to an
  /// hour longer) the day before each due date in
  /// [bills]. Names only, since the lock screen may show them. An empty list
  /// removes them all.
  Future<void> scheduleBills(
    List<({DateTime due, List<String> names})> bills,
  ) async {
    await _android();
    // Only pending ones: one already on screen stays until it's read.
    for (final request in await _plugin.pendingNotificationRequests()) {
      if (request.id >= _firstBill) await _plugin.cancel(id: request.id);
    }
    final now = tz.TZDateTime.now(zone);
    for (final (index, (:due, :names)) in bills.indexed) {
      final at = tz.TZDateTime(zone, due.year, due.month, due.day - 1, 9);
      if (!at.isAfter(now)) continue;
      await _plugin.zonedSchedule(
        id: _firstBill + index,
        scheduledDate: at,
        title: 'Due tomorrow',
        body: names.join(', '),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'bill_reminders',
            'Bill reminders',
            channelDescription: 'The day before a planned payment is due',
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }

  /// Says now that budget [id] reached [level] percent, replacing its earlier
  /// warning. No amounts, since the lock screen may show it.
  Future<void> warnBudget(int id, String name, int level) async {
    await _android();
    await _plugin.show(
      id: 1000000 + id,
      title: level >= 100
          ? '$name budget is used up'
          : '$name budget is over 80% used',
      body: 'Open Margin to see this month’s spending.',
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'budget_warnings',
          'Budget warnings',
          channelDescription: 'When a budget reaches 80% or its limit',
        ),
      ),
    );
  }

  Future<void> cancel() async {
    await _android();
    await _plugin.cancel(id: _id);
  }
}
