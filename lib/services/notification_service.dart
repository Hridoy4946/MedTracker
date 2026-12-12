import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  static final NotificationService instance = NotificationService._init();
  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();

  NotificationService._init();

  void _ensureTimezoneInitialized() {
    try {
      tz.initializeTimeZones();
    } catch (_) {}
  }

  Future<void> initialize() async {
    _ensureTimezoneInitialized();
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const settings = InitializationSettings(android: android);
    try {
      await _plugin.initialize(settings);

      final androidImpl = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (androidImpl != null) {
        await androidImpl.requestNotificationsPermission();
        await androidImpl.requestExactAlarmsPermission();
      }
    } catch (_) {}
  }

  Future<void> scheduleDoseReminder({
    required int id,
    required String medicineName,
    required String dosage,
    required String timeHHmm,
  }) async {
    _ensureTimezoneInitialized();
    final parts = timeHHmm.split(':');
    final hour = int.tryParse(parts[0].trim()) ?? 20;
    final minuteStr = parts.length > 1 ? parts[1].trim().split(' ').first : '0';
    final minute = int.tryParse(minuteStr) ?? 0;

    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);

    if (scheduled.isBefore(now)) {
      final diffMin = now.difference(scheduled).inMinutes;
      if (diffMin >= 0 && diffMin < 1440) {
        await showActiveDoseAlarm(
          id: id,
          medicineName: medicineName,
          dosage: dosage,
          timeHHmm: timeHHmm,
        );
        return;
      }
      scheduled = scheduled.add(const Duration(days: 1));
    }

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'medtracker_doses_alarm',
        'Medication Alarm Alerts',
        channelDescription: 'Alarm-style urgent daily medication alerts',
        importance: Importance.max,
        priority: Priority.max,
        playSound: true,
        enableVibration: true,
        ongoing: true,
        category: AndroidNotificationCategory.alarm,
      ),
    );

    try {
      await _plugin.zonedSchedule(
        id,
        '⏰ ALARM: Medication Due - $medicineName ($dosage)',
        'Dose is due! Tap to open MedTracker and mark as taken.',
        scheduled,
        details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    } catch (_) {
      try {
        await _plugin.zonedSchedule(
          id,
          '⏰ ALARM: Medication Due - $medicineName ($dosage)',
          'Dose is due! Tap to open MedTracker and mark as taken.',
          scheduled,
          details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
      } catch (_) {
        // Safe catch for headless unit test environments without platform plugin bindings
      }
    }
  }

  Future<void> showActiveDoseAlarm({
    required int id,
    required String medicineName,
    required String dosage,
    required String timeHHmm,
  }) async {
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'medtracker_doses_alarm',
        'Medication Alarm Alerts',
        channelDescription: 'Alarm-style urgent daily medication alerts',
        importance: Importance.max,
        priority: Priority.max,
        playSound: true,
        enableVibration: true,
        ongoing: true,
        category: AndroidNotificationCategory.alarm,
      ),
    );
    try {
      await _plugin.show(
        id,
        '⏰ ALARM: Medication Due - $medicineName ($dosage)',
        'Dose is currently pending! Tap to open MedTracker and mark as taken.',
        details,
      );
    } catch (_) {}
  }

  Future<void> showTestNotification({
    required String medicineName,
    required String dosage,
  }) async {
    await showActiveDoseAlarm(
      id: 99999,
      medicineName: medicineName,
      dosage: dosage,
      timeHHmm: '08:00',
    );
  }

  Future<void> cancelNotification(int id) async {
    try {
      await _plugin.cancel(id);
    } catch (_) {}
  }

  Future<void> cancelAllNotifications() async {
    try {
      await _plugin.cancelAll();
    } catch (_) {}
  }
}