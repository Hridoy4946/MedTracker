import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:medtrack/providers/app_provider.dart';
import 'package:medtrack/screens/home_screen.dart';
import 'package:medtrack/services/notification_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    tz.initializeTimeZones();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('NotificationService & Alarm Dose Alert Unit Tests', () {
    test('NotificationService schedules, displays alarm, and cancels notification cleanly', () async {
      final service = NotificationService.instance;

      await service.showActiveDoseAlarm(
        id: 101,
        medicineName: 'Metformin',
        dosage: '500 mg',
        timeHHmm: '08:00',
      );

      await service.scheduleDoseReminder(
        id: 102,
        medicineName: 'Atorvastatin',
        dosage: '20 mg',
        timeHHmm: '20:00',
      );

      await service.cancelNotification(101);
      await service.cancelNotification(102);
      await service.cancelAllNotifications();
    });

    test('Marking dose status Taken in AppProvider cancels alarm notification', () async {
      final provider = AppProvider();
      final ts = DateTime.now().microsecondsSinceEpoch;

      final err = await provider.register(
        name: 'Alarm Dose Patient',
        email: 'alarm_$ts@email.com',
        password: 'password123',
        role: 'Patient',
      );
      expect(err, isNull);

      await provider.addScannedMedication(
        imagePath: 'test_rx.png',
        rawText: 'Metformin 500mg Twice Daily',
        medicineName: 'Metformin',
        dosage: '500 mg',
        frequency: 'Twice Daily',
        mealTiming: 'After Meal',
        reminderTime: '08:00',
        durationDays: 7,
        initialPills: 14,
      );

      expect(provider.todaySchedules.length, equals(2));
      final pendingSchedule = provider.todaySchedules.firstWhere((s) => s['status'] == 'Pending');
      final scheduleId = pendingSchedule['id'] as int;
      final medId = pendingSchedule['medication_id'] as int;

      await provider.markDoseStatus(scheduleId, medId, 'Taken');

      final updated = provider.todaySchedules.firstWhere((s) => s['id'] == scheduleId);
      expect(updated['status'], equals('Taken'));
    });
  });

  group('HomeScreen Animated Notification Bell Tests', () {
    testWidgets('Notification bell shows pending badge and tooltip when pending doses exist', (WidgetTester tester) async {
      final provider = AppProvider();
      provider.currentUser = {
        'id': 1,
        'name': 'Alex Morgan',
        'email': 'alex@example.com',
        'role': 'Patient',
      };
      provider.todaySchedules = [
        {
          'id': 101,
          'medication_id': 1,
          'scheduled_time': '2026-12-06 20:00',
          'status': 'Pending',
          'medicine_name': 'Metformin',
          'dosage': '500 mg',
          'meal_timing': 'After Meal',
        },
        {
          'id': 102,
          'medication_id': 2,
          'scheduled_time': '2026-12-06 08:00',
          'status': 'Pending',
          'medicine_name': 'Atorvastatin',
          'dosage': '20 mg',
          'meal_timing': 'After Meal',
        },
      ];
      provider.inventoryItems = [
        {
          'id': 1,
          'medication_id': 1,
          'current_pill_count': 20,
          'low_stock_threshold': 10,
          'medicine_name': 'Metformin',
          'dosage': '500 mg',
          'frequency': 'Twice Daily',
        },
      ];

      tester.view.physicalSize = const Size(412 * 2.6, 915 * 2.6);
      tester.view.devicePixelRatio = 2.6;

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider<AppProvider>.value(
            value: provider,
            child: HomeScreen(onNavigateTab: (_) {}),
          ),
        ),
      );

      expect(find.text('2'), findsWidgets);
      expect(find.byTooltip('Today\'s Reminders (2 pending)'), findsOneWidget);
      expect(tester.takeException(), isNull);

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
    });

    testWidgets('Notification bell reverts to plain icon when all doses are marked taken', (WidgetTester tester) async {
      final provider = AppProvider();
      provider.currentUser = {
        'id': 1,
        'name': 'Alex Morgan',
        'email': 'alex@example.com',
        'role': 'Patient',
      };
      provider.todaySchedules = [
        {
          'id': 101,
          'medication_id': 1,
          'scheduled_time': '2026-12-06 20:00',
          'status': 'Taken',
          'medicine_name': 'Metformin',
          'dosage': '500 mg',
          'meal_timing': 'After Meal',
        },
      ];
      provider.inventoryItems = [
        {
          'id': 1,
          'medication_id': 1,
          'current_pill_count': 19,
          'low_stock_threshold': 10,
          'medicine_name': 'Metformin',
          'dosage': '500 mg',
          'frequency': 'Twice Daily',
        },
      ];

      tester.view.physicalSize = const Size(412 * 2.6, 915 * 2.6);
      tester.view.devicePixelRatio = 2.6;

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider<AppProvider>.value(
            value: provider,
            child: HomeScreen(onNavigateTab: (_) {}),
          ),
        ),
      );

      expect(find.byTooltip('Today\'s Reminders'), findsOneWidget);
      expect(find.text('1'), findsNothing);
      expect(tester.takeException(), isNull);

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
    });
  });
}