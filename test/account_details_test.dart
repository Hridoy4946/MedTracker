import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:medtrack/providers/app_provider.dart';
import 'package:medtrack/screens/home_screen.dart';
import 'package:medtrack/services/database_helper.dart';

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

  group('Account Details Modal Sheet & Caregiver Alert Toggle Tests', () {
    test('Caregiver Alert Toggle per patientId updates state and persists', () async {
      final provider = AppProvider();
      final ts = DateTime.now().microsecondsSinceEpoch;

      final err = await provider.register(
        name: 'Patient Alert Test',
        email: 'alert_$ts@email.com',
        password: 'password123',
        role: 'Patient',
      );
      expect(err, isNull);
      final patientId = provider.activePatientId;

      expect(provider.getCaregiverAlertEnabled(patientId), isTrue);

      await provider.setCaregiverAlertEnabled(patientId, false);
      expect(provider.getCaregiverAlertEnabled(patientId), isFalse);

      await provider.refreshAllData();
      expect(provider.getCaregiverAlertEnabled(patientId), isFalse);
    });

    testWidgets('Tapping top avatar opens Account Details sheet with Patient ID and Linked Caregiver',
        (WidgetTester tester) async {
      final provider = AppProvider();
      provider.currentUser = {
        'id': 10,
        'name': 'Alex Morgan',
        'email': 'alex@example.com',
        'role': 'Patient',
      };
      provider.linkedCaregiver = {
        'id': 99,
        'name': 'Dr. Sarah Jenkins',
        'email': 'sarah@example.com',
        'role': 'Caregiver',
      };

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

      final avatarFinder = find.byTooltip('Account details');
      expect(avatarFinder, findsOneWidget);
      await tester.tap(avatarFinder);
      await tester.pumpAndSettle();

      expect(find.text('Account Details'), findsOneWidget);
      expect(find.text('alex@example.com'), findsOneWidget);
      expect(find.text('ID: #10'), findsOneWidget);
      expect(find.text('LINKED CAREGIVER'), findsOneWidget);
      expect(find.text('Dr. Sarah Jenkins'), findsOneWidget);
      expect(find.textContaining('Caregiver Alerts for Patient ID #10'), findsOneWidget);

      final switchTile = find.byType(SwitchListTile);
      expect(switchTile, findsOneWidget);
      await tester.tap(switchTile);
      await tester.pumpAndSettle();

      expect(provider.getCaregiverAlertEnabled(10), isFalse);
      expect(tester.takeException(), isNull);

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
    });
  });
}