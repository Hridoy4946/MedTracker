import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:medtrack/main.dart';
import 'package:medtrack/providers/app_provider.dart';
import 'package:medtrack/screens/home_screen.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('MedTrackerApp smoke test', (WidgetTester tester) async {
    final provider = AppProvider();

    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: const MedTrackerApp(),
      ),
    );

    expect(find.text('MedTracker'), findsWidgets);
  });

  testWidgets('HomeScreen responsive layout test without overflow', (WidgetTester tester) async {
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

    expect(find.textContaining('Hello, Alex Morgan'), findsOneWidget);
    expect(find.text('Metformin'), findsOneWidget);
    expect(tester.takeException(), isNull);

    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  });
}