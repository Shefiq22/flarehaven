import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:flutter_timezone/flutter_timezone.dart';
import 'l10n.dart';

/// Monthly check-in reminders via local notifications (no server needed).
class Reminders {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static const _id = 42;

  static Future<void> init() async {
    if (_ready) return;
    try {
      tzdata.initializeTimeZones();
      var name = 'UTC';
      try {
        name = (await FlutterTimezone.getLocalTimezone()).identifier;
      } catch (_) {}
      try {
        tz.setLocalLocation(tz.getLocation(name));
      } catch (_) {
        tz.setLocalLocation(tz.UTC);
      }
      const android = AndroidInitializationSettings('@mipmap/ic_launcher');
      const ios = DarwinInitializationSettings(
          requestAlertPermission: true, requestBadgePermission: true, requestSoundPermission: true);
      await _plugin.initialize(
          settings: const InitializationSettings(android: android, iOS: ios));
      _ready = true;
    } catch (_) {}
  }

  /// Schedule (or cancel) a monthly reminder on the 1st at 10:00 local time.
  static Future<void> apply(bool on) async {
    await init();
    if (!_ready) return;
    try {
      await _plugin.cancel(id: _id);
      if (!on) return;
      final now = tz.TZDateTime.now(tz.local);
      var when = tz.TZDateTime(tz.local, now.year, now.month, 1, 10);
      if (!when.isAfter(now)) when = tz.TZDateTime(tz.local, now.year, now.month + 1, 1, 10);
      await _plugin.zonedSchedule(
        id: _id,
        title: S.t('appName'),
        body: S.t('monthlyReminder'),
        scheduledDate: when,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails('checkin', 'Check-ins', importance: Importance.defaultImportance),
          iOS: DarwinNotificationDetails()),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.dayOfMonthAndTime,
      );
    } catch (_) {}
  }
}
