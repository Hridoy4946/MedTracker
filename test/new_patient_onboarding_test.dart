import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:medtrack/providers/app_provider.dart';
import 'package:medtrack/services/database_helper.dart';
import 'package:medtrack/screens/home_screen.dart';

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

  group('New Patient Scan-First & Compliance Tests', () {
    test('Newly registered patient starts with empty plan and 0.0 compliance rate', () async {
      final provider = AppProvider();
      final ts = DateTime.now().microsecondsSinceEpoch;

      final registerErr = await provider.register(
        name: 'New Patient Alice',
        email: 'alice.onboarding_$ts@email.com',
        password: 'password123',
        role: 'Patient',
      );

      expect(registerErr, isNull);
      expect(provider.currentUser, isNotNull);
      expect(provider.todaySchedules, isEmpty);
      expect(provider.inventoryItems, isEmpty);
      expect(provider.totalDueToday, equals(0));
      expect(provider.complianceRate, equals(0.0));
    });

    testWidgets('HomeScreen renders Scan-First Onboarding Prompt Card and 0% compliance for new patients', (WidgetTester tester) async {
      final provider = AppProvider();
      provider.currentUser = {
        'id': 100,
        'name': 'New Patient Alice',
        'email': 'alice@example.com',
        'role': 'Patient',
      };
      provider.todaySchedules = [];
      provider.inventoryItems = [];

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

      expect(find.textContaining('GET STARTED WITH MEDTRACKER'), findsOneWidget);
      expect(find.textContaining('Scan your prescription to build your plan'), findsOneWidget);
      expect(find.text('Scan Prescription Now'), findsOneWidget);
      expect(find.text('0%'), findsOneWidget);
      expect(tester.takeException(), isNull);

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
    });
  });
}