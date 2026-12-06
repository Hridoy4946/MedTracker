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

  group('Caregiver Patient Linking Unit & Widget Tests', () {
    test('Caregiver registration fails with non-existent Patient ID', () async {
      final provider = AppProvider();
      final ts = DateTime.now().microsecondsSinceEpoch;
      final error = await provider.register(
        name: 'Caregiver Sarah Fail',
        email: 'sarah.fail_$ts@email.com',
        password: 'password123',
        role: 'Caregiver',
        patientIdToLink: 9999,
      );

      expect(error, contains('Patient ID #9999 not found'));
      expect(provider.currentUser, isNull);
    });

    test('Caregiver links successfully to an existing Patient ID', () async {
      final provider = AppProvider();
      final ts = DateTime.now().microsecondsSinceEpoch;

      // Register Patient first
      final patientErr = await provider.register(
        name: 'Patient John Pass',
        email: 'john.pass_$ts@email.com',
        password: 'password123',
        role: 'Patient',
      );
      expect(patientErr, isNull);
      final patientId = provider.currentUser!['id'] as int;

      await provider.logout();

      // Register Caregiver with patientId
      final caregiverErr = await provider.register(
        name: 'Caregiver Sarah Pass',
        email: 'sarah.pass_$ts@email.com',
        password: 'password123',
        role: 'Caregiver',
        patientIdToLink: patientId,
      );

      expect(caregiverErr, isNull);
      expect(provider.currentUser!['role'], equals('Caregiver'));
      expect(provider.linkedPatient, isNotNull);
      expect(provider.linkedPatient!['id'], equals(patientId));
      expect(provider.linkedPatient!['name'], equals('Patient John Pass'));
      expect(provider.activePatientId, equals(patientId));
    });

    testWidgets('HomeScreen renders Caregiver Linked Patient Profile cleanly without overflow', (WidgetTester tester) async {
      final provider = AppProvider();
      provider.currentUser = {
        'id': 10,
        'name': 'Caregiver Dr. Sarah Jenkins',
        'email': 'sarah@example.com',
        'role': 'Caregiver',
      };
      provider.linkedPatient = {
        'id': 1,
        'name': 'Patient Alexander Morgan',
        'email': 'alex.morgan@email.com',
        'role': 'Patient',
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

      expect(find.textContaining('LINKED PATIENT PROFILE'), findsOneWidget);
      expect(find.textContaining('Patient Alexander Morgan'), findsWidgets);
      expect(tester.takeException(), isNull);

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
    });
  });
}