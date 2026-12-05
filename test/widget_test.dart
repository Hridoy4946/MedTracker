import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:medtrack/main.dart';
import 'package:medtrack/providers/app_provider.dart';
import 'package:medtrack/screens/home_screen.dart';

void main() {
  testWidgets('MedTrackApp smoke test', (WidgetTester tester) async {
    final provider = AppProvider();

    await tester.pumpWidget(
      ChangeNotifierProvider<AppProvider>.value(
        value: provider,
        child: const MedTrackApp(),
      ),
    );

    expect(find.text('MedTrack'), findsWidgets);
  });

  testWidgets('HomeScreen responsive layout test without overflow', (WidgetTester tester) async {
    final provider = AppProvider();
    provider.currentUser = {
      'id': 1,
      'name': 'Dr. Md. Moniruzzaman Hridoy (Caregiver Lead)',
      'email': 'hridoy@example.com',
      'role': 'Caregiver',
    };

    // Set a phone screen size (e.g. Pixel 8 Pro width 412x915)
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

    expect(find.textContaining('Dr. Md. Moniruzzaman'), findsOneWidget);
    expect(tester.takeException(), isNull);

    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  });
}