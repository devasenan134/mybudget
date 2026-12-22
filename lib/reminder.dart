import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:material_ui/material_ui.dart' show TimeOfDay;
import 'package:timezone/timezone.dart' as tz;

/// The daily "review your transactions" notification.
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
      title: 'MyBudget',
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

  Future<void> cancel() async {
    await _android();
    await _plugin.cancel(id: _id);
  }
}
