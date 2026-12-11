import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:medtrack/providers/app_provider.dart';
import 'package:medtrack/services/ai_assistant_service.dart';
import 'package:medtrack/services/database_helper.dart';
import 'package:medtrack/screens/insights_screen.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AiAssistantService Unit Tests', () {
    final service = AiAssistantService();
    final user = {
      'id': 1,
      'name': 'Alex Morgan',
      'email': 'alex@example.com',
      'role': 'Patient',
    };
    final schedules = [
      {
        'id': 101,
        'medication_id': 1,
        'scheduled_time': '2026-12-06 20:00',
        'status': 'Pending',
        'medicine_name': 'Metformin',
        'dosage': '500 mg',
        'meal_timing': 'After Meal',
      },
    ];
    final inventoryItems = [
      {
        'id': 1,
        'medication_id': 1,
        'current_pill_count': 5,
        'low_stock_threshold': 10,
        'medicine_name': 'Metformin',
        'dosage': '500 mg',
        'frequency': 'Twice Daily',
      },
    ];
    final weeklyTrend = [
      DailyAdherenceMetric(date: '2026-12-06', totalDue: 2, totalTaken: 1, rate: 0.5),
    ];

    test('Queries remaining pending doses with 12h time formatting', () async {
      final res = await service.askAssistant(
        query: 'What doses are remaining today?',
        user: user,
        complianceRate: 0.5,
        totalDueToday: 2,
        totalTakenToday: 1,
        schedules: schedules,
        inventoryItems: inventoryItems,
        weeklyTrend: weeklyTrend,
      );

      expect(res, contains('Metformin (500 mg) at 8:00 PM'));
      expect(res, contains('Disclaimer: MedTrack AI Assistant'));
    });

    test('Queries low stock medicines and alerts user', () async {
      final res = await service.askAssistant(
        query: 'Do I have any low stock medicines?',
        user: user,
        complianceRate: 0.5,
        totalDueToday: 2,
        totalTakenToday: 1,
        schedules: schedules,
        inventoryItems: inventoryItems,
        weeklyTrend: weeklyTrend,
      );

      expect(res, contains('Low Stock Alert for Alex Morgan'));
      expect(res, contains('Metformin (500 mg): 5 tablets left'));
      expect(res, contains('Disclaimer: MedTrack AI Assistant'));
    });

    test('Queries 7-day adherence summary', () async {
      final res = await service.askAssistant(
        query: 'Show my 7-day adherence summary',
        user: user,
        complianceRate: 0.5,
        totalDueToday: 2,
        totalTakenToday: 1,
        schedules: schedules,
        inventoryItems: inventoryItems,
        weeklyTrend: weeklyTrend,
      );

      expect(res, contains('Today\'s Compliance: 50%'));
      expect(res, contains('50% (1/2)'));
      expect(res, contains('Disclaimer: MedTrack AI Assistant'));
    });

    test('Queries shorthand and meal timing help', () async {
      final res = await service.askAssistant(
        query: 'Explain medical shorthand codes',
        user: user,
        complianceRate: 0.5,
        totalDueToday: 2,
        totalTakenToday: 1,
        schedules: schedules,
        inventoryItems: inventoryItems,
        weeklyTrend: weeklyTrend,
      );

      expect(res, contains('1+0+1 / BD / BID: Twice Daily'));
      expect(res, contains('AC / Before Meal'));
      expect(res, contains('PC / After Meal'));
    });
  });

  group('InsightsScreen AI Assistant Chat Widget Tests', () {
    testWidgets('Renders MedTrack AI Assistant chat section and handles prompt chips on 412x915 layout',
        (WidgetTester tester) async {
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
      ];
      provider.inventoryItems = [
        {
          'id': 1,
          'medication_id': 1,
          'current_pill_count': 4,
          'low_stock_threshold': 10,
          'medicine_name': 'Metformin',
          'dosage': '500 mg',
          'frequency': 'Twice Daily',
        },
      ];
      provider.weeklyAdherenceTrend = [
        DailyAdherenceMetric(date: '2026-12-06', totalDue: 1, totalTaken: 0, rate: 0.0),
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

      expect(find.text('MedTrack AI Assistant'), findsOneWidget);
      expect(find.text('READ-ONLY CONTEXT'), findsOneWidget);
      expect(find.text('Remaining doses today'), findsOneWidget);
      expect(find.text('Low-stock medicines'), findsOneWidget);

      // Tap quick prompt chip 'Remaining doses today'
      await tester.tap(find.text('Remaining doses today'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Metformin (500 mg) at 8:00 PM'), findsOneWidget);
      expect(tester.takeException(), isNull);

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
    });
  });
}