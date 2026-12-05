import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  static final NotificationService instance = NotificationService._init();
  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();

  NotificationService._init();

  Future<void> initialize() async {
    tz.initializeTimeZones();
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const settings = InitializationSettings(android: android);
    await _plugin.initialize(settings);
    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  Future<void> scheduleDoseReminder({
    required int id,
    required String medicineName,
    required String dosage,
    required String timeHHmm,
  }) async {
    final parts = timeHHmm.split(':');
    final hour = int.tryParse(parts[0].trim()) ?? 20;
    final minuteStr = parts.length > 1 ? parts[1].trim().split(' ').first : '0';
    final minute = int.tryParse(minuteStr) ?? 0;

    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (scheduled.isBefore(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }

    await _plugin.zonedSchedule(
      id,
      'Medication Due: $medicineName ($dosage)',
      'Tap to open MedTrack and log your dose.',
      scheduled,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'medtrack_doses',
          'Medication Reminders',
          channelDescription: 'Daily medication dose alerts',
          importance: Importance.max,
          priority: Priority.high,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
      UILocalNotificationDateInterpretation.absoluteTime,
    );
  }
}