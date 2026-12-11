import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:medtrack/providers/app_provider.dart';
import 'package:medtrack/services/database_helper.dart';
import 'package:medtrack/services/pdf_export_service.dart';
import 'package:medtrack/screens/schedule_screen.dart';
import 'package:medtrack/screens/insights_screen.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.instance.close();
    final dbPath = p.join(await getDatabasesPath(), 'medtrack.db');
    await deleteDatabase(dbPath);
  });

  tearDown(() async {
    await DatabaseHelper.instance.close();
  });

  group('Milestone 3 Unit & Widget Tests', () {
    test('Multi-day historical schedule date filtering in AppProvider', () async {
      final provider = AppProvider();
      final ts = DateTime.now().microsecondsSinceEpoch;

      final err = await provider.register(
        name: 'Patient M3',
        email: 'm3_$ts@email.com',
        password: 'password123',
        role: 'Patient',
      );
      expect(err, isNull);

      final yesterday = DateTime.now().subtract(const Duration(days: 1));
      await provider.setSelectedScheduleDate(yesterday);

      expect(provider.selectedScheduleDate.day, equals(yesterday.day));
      expect(provider.selectedDateSchedules, isEmpty);
    });

    test('7-Day Adherence Trend calculation in AppProvider', () async {
      final provider = AppProvider();
      final ts = DateTime.now().microsecondsSinceEpoch;

      await provider.register(
        name: 'Patient Trend',
        email: 'trend_$ts@email.com',
        password: 'password123',
        role: 'Patient',
      );

      final trend = provider.weeklyAdherenceTrend;
      expect(trend.length, equals(7));
    });

    test('Doctor PDF report generation produces valid PDF bytes', () async {
      final user = {
        'id': 1,
        'name': 'Alex Morgan',
        'email': 'alex@example.com',
        'role': 'Patient',
      };
      final schedules = [
        {
          'id': 1,
          'medication_id': 10,
          'scheduled_time': '2026-12-06 20:00',
          'status': 'Taken',
          'medicine_name': 'Metformin',
          'dosage': '500 mg',
          'meal_timing': 'After Meal',
        },
      ];
      final inventoryItems = [
        {
          'id': 1,
          'medication_id': 10,
          'current_pill_count': 25,
          'low_stock_threshold': 10,
          'medicine_name': 'Metformin',
          'dosage': '500 mg',
          'frequency': 'Twice Daily',
        },
      ];
      final weeklyTrend = [
        DailyAdherenceMetric(date: '2026-12-06', totalDue: 2, totalTaken: 2, rate: 1.0),
      ];

      final bytes = await PdfExportService.buildPdfReport(
        user: user,
        complianceRate: 1.0,
        totalDueToday: 2,
        totalTakenToday: 2,
        schedules: schedules,
        inventoryItems: inventoryItems,
        weeklyTrend: weeklyTrend,
      );

      expect(bytes, isNotEmpty);
      expect(bytes.length, greaterThan(1000));
    });

    testWidgets('ScheduleScreen renders custom date picker and selected day view without overflow', (WidgetTester tester) async {
      final provider = AppProvider();
      provider.currentUser = {
        'id': 1,
        'name': 'Alex Morgan',
        'email': 'alex@example.com',
        'role': 'Patient',
      };

      tester.view.physicalSize = const Size(412 * 2.6, 915 * 2.6);
      tester.view.devicePixelRatio = 2.6;

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider<AppProvider>.value(
            value: provider,
            child: const ScheduleScreen(),
          ),
        ),
      );

      expect(find.text('Your daily rhythm'), findsOneWidget);
      expect(find.byTooltip('Pick date'), findsOneWidget);
      expect(tester.takeException(), isNull);

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
    });

    testWidgets('InsightsScreen renders 7-Day Adherence Trend and Export Doctor PDF button without overflow', (WidgetTester tester) async {
      final provider = AppProvider();
      provider.currentUser = {
        'id': 1,
        'name': 'Alex Morgan',
        'email': 'alex@example.com',
        'role': 'Patient',
      };
      provider.weeklyAdherenceTrend = [
        DailyAdherenceMetric(date: '2026-12-06', totalDue: 2, totalTaken: 2, rate: 1.0),
      ];

      tester.view.physicalSize = const Size(412 * 2.6, 915 * 2.6);
      tester.view.devicePixelRatio = 2.6;

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider<AppProvider>.value(
            value: provider,
            child: const InsightsScreen(),
          ),
        ),
      );

      expect(find.text('7-Day Adherence Trend'), findsOneWidget);

      final listScrollable = find.byType(Scrollable).first;
      final exportButton = find.text('Export Doctor PDF Report');
      await tester.scrollUntilVisible(exportButton, 250, scrollable: listScrollable);
      expect(exportButton, findsOneWidget);
      expect(tester.takeException(), isNull);

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
    });
  });
}