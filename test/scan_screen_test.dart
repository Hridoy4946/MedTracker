import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:medtrack/providers/app_provider.dart';
import 'package:medtrack/screens/scan_screen.dart';
import 'package:medtrack/services/database_helper.dart';
import 'package:medtrack/services/ocr_service.dart';

class _FakeOcrService extends OcrService {
  final String? textToReturn;
  final bool shouldThrow;

  _FakeOcrService({this.textToReturn, this.shouldThrow = false});

  @override
  Future<ParsedPrescription> scanPrescription(String imagePath) async {
    if (shouldThrow) {
      throw Exception('Simulated OCR failure');
    }
    return parseText(textToReturn ?? '');
  }

  @override
  void dispose() {}
}

void main() {
  late Directory tempDbDir;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    tempDbDir = Directory.systemTemp.createTempSync('medtrack_scan_test_');
    await databaseFactoryFfi.setDatabasesPath(tempDbDir.path);
  });

  tearDownAll(() async {
    try {
      final db = await DatabaseHelper.instance.database;
      await db.close();
    } catch (_) {}
    try {
      if (tempDbDir.existsSync()) {
        tempDbDir.deleteSync(recursive: true);
      }
    } catch (_) {}
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('ScanScreen Unclear Handwriting 5-Second Pop-Up & Multi-Drug Save Tests', () {
    testWidgets('Shows 5-second manual-entry pop-up when handwritten OCR text is unclear',
        (WidgetTester tester) async {
      final provider = AppProvider();
      final fakeOcr = _FakeOcrService(textToReturn: '~~~ ??? /// 12');

      tester.view.physicalSize = const Size(412 * 2.6, 915 * 2.6);
      tester.view.devicePixelRatio = 2.6;

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider<AppProvider>.value(
            value: provider,
            child: ScanScreen(
              onSaved: () {},
              ocrService: fakeOcr,
              imagePathProvider: (_) async => 'unclear_handwriting.jpg',
            ),
          ),
        ),
      );

      await tester.tap(find.text('Upload & Crop from Gallery'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Verify low-clarity state and 5-second floating SnackBar pop-up
      expect(find.text('⚠️ LOW CLARITY / MANUAL EDIT'), findsOneWidget);
      expect(
        find.text('Handwritten prescription is unclear. Please add or edit medicines manually.'),
        findsOneWidget,
      );
      expect(find.text('Add Medicine Manually'), findsOneWidget);

      final snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(snackBar.duration, equals(const Duration(seconds: 5)));
      expect(snackBar.behavior, equals(SnackBarBehavior.floating));

      // Still visible at 4 seconds, dismissed after 5+ seconds
      await tester.pump(const Duration(seconds: 4));
      expect(
        find.text('Handwritten prescription is unclear. Please add or edit medicines manually.'),
        findsOneWidget,
      );

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(
        find.text('Handwritten prescription is unclear. Please add or edit medicines manually.'),
        findsNothing,
      );

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
    });

    testWidgets('Shows 5-second pop-up when OCR throws an exception', (WidgetTester tester) async {
      final provider = AppProvider();
      final fakeOcr = _FakeOcrService(shouldThrow: true);

      tester.view.physicalSize = const Size(412 * 2.6, 915 * 2.6);
      tester.view.devicePixelRatio = 2.6;

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider<AppProvider>.value(
            value: provider,
            child: ScanScreen(
              onSaved: () {},
              ocrService: fakeOcr,
              imagePathProvider: (_) async => 'corrupt_image.jpg',
            ),
          ),
        ),
      );

      await tester.tap(find.text('Capture & Crop Photo'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('⚠️ LOW CLARITY / MANUAL EDIT'), findsOneWidget);
      expect(
        find.text('Handwritten prescription is unclear. Please add or edit medicines manually.'),
        findsOneWidget,
      );
      final snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(snackBar.duration, equals(const Duration(seconds: 5)));

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
    });

    testWidgets('Parses multi-drug prescription, allows manual drug addition, and saves via AppProvider',
        (WidgetTester tester) async {
      final provider = AppProvider();
      final ts = DateTime.now().microsecondsSinceEpoch;
      final err = await tester.runAsync(() => provider.register(
            name: 'Test Patient Scan',
            email: 'scan.patient.$ts@email.com',
            password: 'password123',
            role: 'Patient',
          ));
      expect(err, isNull);

      final fakeOcr = _FakeOcrService(
        textToReturn: '''
Dr. Rahman MBBS
Name: Karim Age: 52
BP-130/80
(1) Tab. Losartan 50 mg 0+0+1
(2) Ts. Thyrox 50mcg 1+0+0 Before Meal
Ad: xray, Knee Cap
''',
      );

      bool savedCalled = false;
      tester.view.physicalSize = const Size(412 * 2.6, 915 * 2.6);
      tester.view.devicePixelRatio = 2.6;

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider<AppProvider>.value(
            value: provider,
            child: ScanScreen(
              onSaved: () => savedCalled = true,
              ocrService: fakeOcr,
              imagePathProvider: (_) async => 'tp_sample.jpg',
            ),
          ),
        ),
      );

      await tester.tap(find.text('Upload & Crop from Gallery'));
      await tester.pumpAndSettle();

      expect(find.text('Parsed Medications (2)'), findsOneWidget);
      expect(find.text('Losartan'), findsOneWidget);
      expect(find.text('8:00 PM'), findsOneWidget);

      final listScrollable = find.byType(Scrollable).first;

      // Scroll down to verify 2nd parsed medication and 12-hour morning time
      await tester.scrollUntilVisible(find.text('Thyrox'), 250, scrollable: listScrollable);
      expect(find.text('Thyrox'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('8:00 AM'), 250, scrollable: listScrollable);
      expect(find.text('8:00 AM'), findsOneWidget);

      // Scroll back up to Add Drug button and add a 3rd medicine manually
      await tester.scrollUntilVisible(find.text('Add Drug'), -250, scrollable: listScrollable);
      await tester.tap(find.text('Add Drug'));
      await tester.pumpAndSettle();
      expect(find.text('Parsed Medications (3)'), findsOneWidget);

      final saveButton = find.text('Save 3 medications to schedule & stock');
      await tester.scrollUntilVisible(saveButton, 250, scrollable: listScrollable);

      // Scroll slightly back if needed so Medication #3's Medicine name field is built and visible
      final med3NameField = find.widgetWithText(TextField, 'e.g. Paracetamol').last;
      await tester.scrollUntilVisible(
        med3NameField,
        -150,
        scrollable: listScrollable,
      );
      await tester.enterText(med3NameField, 'Napa');
      await tester.pump();

      await tester.scrollUntilVisible(saveButton, 250, scrollable: listScrollable);
      await tester.tap(saveButton);
      for (int i = 0; i < 20 && !savedCalled; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
      }
      await tester.pumpAndSettle();

      expect(savedCalled, isTrue);
      expect(provider.inventoryItems.length, equals(3));
      expect(provider.todaySchedules.length, equals(3));
      expect(provider.totalDueToday, equals(3));
      expect(provider.complianceRate, equals(0.0));

      // Verify reminder time is stored in 24-hour HH:mm format in schedule rows
      final scheduledTimes = provider.todaySchedules
          .map((row) => (row['scheduled_time'] as String).split(' ').last)
          .toList();
      expect(scheduledTimes, contains('08:00'));
      expect(scheduledTimes, contains('20:00'));

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
    });
  });
}
