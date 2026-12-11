import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:medtrack/providers/app_provider.dart';
import 'package:medtrack/screens/scan_screen.dart';
import 'package:medtrack/services/ai_prescription_vision_service.dart';
import 'package:medtrack/services/ocr_service.dart';
import 'package:medtrack/services/prescription_rag_knowledge.dart';

class _FakeOcrServiceLowClarity extends OcrService {
  @override
  Future<ParsedPrescription> scanPrescription(String imagePath) async {
    return parseText('~~~ ??? /// 12');
  }

  @override
  void dispose() {}
}

class _FakeOcrServiceClear extends OcrService {
  @override
  Future<ParsedPrescription> scanPrescription(String imagePath) async {
    return parseText('Tab. Metformin 500mg 1+0+1 after meal');
  }

  @override
  void dispose() {}
}

class _FakeHttpClient extends http.BaseClient {
  final int statusCode;
  final String body;

  _FakeHttpClient({this.statusCode = 200, required this.body});

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    return http.StreamedResponse(
      Stream.value(utf8.encode(body)),
      statusCode,
      headers: {'content-type': 'application/json'},
    );
  }
}

class _FakeAiVisionService extends AiPrescriptionVisionService {
  final bool shouldThrow;

  _FakeAiVisionService({this.shouldThrow = false});

  @override
  Future<ParsedPrescription> recognizePrescriptionWithAi({
    required String imagePath,
    String? rawOcrTextHint,
  }) async {
    if (shouldThrow) {
      throw Exception('Simulated AI Vision API failure');
    }
    return ParsedPrescription(
      rawText: 'Tab. Paracetamol 500mg 1+1+1 after meal [Gemini AI Vision]',
      medications: [
        ParsedMedicationItem(
          medicineName: 'Paracetamol',
          dosage: '500 mg',
          frequency: 'Three Times Daily',
          mealTiming: 'After Meal',
          durationDays: 5,
          initialPills: 15,
          reminderTime: '20:00',
        ),
      ],
      isLowClarity: false,
    );
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('PrescriptionRagKnowledge & Vision Service Unit Tests', () {
    test('PrescriptionRagKnowledge retrieves context and formats rules with clean newlines', () async {
      final rag = PrescriptionRagKnowledge();
      await rag.init();

      final contextText = rag.retrieveContext(rawOcrTextHint: 'Seclo 20mg 1+0+1');
      expect(contextText, contains('[RAG KNOWLEDGE BASE GROUNDING]'));
      expect(contextText, contains('Omeprazole'));
      expect(contextText, contains('1+0+1 / BD / BID = Twice Daily'));
      expect(contextText, contains('- ac / empty stomach /'));
      expect(contextText, contains('- pc / after meal /'));
    });

    test('Vision + RAG Agent parses HTTP 200 Gemini response with float & string numeric fields', () async {
      const mockGeminiResponseBody = '''
{
  "candidates": [
    {
      "content": {
        "parts": [
          {
            "text": "```json\\n[\\n  {\\n    \\"medicineName\\": \\"Cefuroxime\\",\\n    \\"dosage\\": \\"500 mg\\",\\n    \\"frequency\\": \\"Twice Daily\\",\\n    \\"mealTiming\\": \\"After Meal\\",\\n    \\"durationDays\\": 7.0,\\n    \\"initialPills\\": \\"14\\",\\n    \\"reminderTime\\": \\"20:00\\"\\n  }\\n]\\n```"
          }
        ]
      }
    }
  ]
}
''';

      final client = _FakeHttpClient(statusCode: 200, body: mockGeminiResponseBody);
      final service = AiPrescriptionVisionService(
        apiKey: 'test_key',
        client: client,
      );

      final parsed = await service.recognizePrescriptionWithAi(
        imagePath: 'sample_rx.jpg',
        rawOcrTextHint: 'Cefuroxime 500mg',
      );

      expect(parsed.isLowClarity, isFalse);
      expect(parsed.medications.length, equals(1));
      expect(parsed.medications.first.medicineName, equals('Cefuroxime'));
      expect(parsed.medications.first.dosage, equals('500 mg'));
      expect(parsed.medications.first.durationDays, equals(7));
      expect(parsed.medications.first.initialPills, equals(14));
    });

    test('HTTP 400 (API_KEY_INVALID) falls back cleanly with clear diagnostic in rawText', () async {
      final client = _FakeHttpClient(
        statusCode: 400,
        body: '{"error": {"code": 400, "message": "API key not valid. Please pass a valid API key.", "status": "INVALID_ARGUMENT"}}',
      );
      final service = AiPrescriptionVisionService(
        apiKey: 'invalid_key',
        client: client,
      );

      final parsed = await service.recognizePrescriptionWithAi(
        imagePath: 'sample_rx.jpg',
        rawOcrTextHint: 'Tab. Omeprazole 20mg 1+0+0 before meal',
      );

      expect(parsed.isLowClarity, isFalse);
      expect(parsed.medications.length, equals(1));
      expect(parsed.medications.first.medicineName, equals('Omeprazole'));
      expect(parsed.rawText, contains('HTTP 400'));
      expect(parsed.rawText, contains('API key unconfigured or invalid'));
    });
  });

  group('ScanScreen Two-Stage AI Vision Fallback Widget Tests', () {
    testWidgets('Clear OCR scan populates cards directly and does not show low-clarity warning',
        (WidgetTester tester) async {
      final provider = AppProvider();
      final ocr = _FakeOcrServiceClear();

      tester.view.physicalSize = const Size(412 * 2.6, 915 * 2.6);
      tester.view.devicePixelRatio = 2.6;

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider<AppProvider>.value(
            value: provider,
            child: ScanScreen(
              onSaved: () {},
              ocrService: ocr,
              imagePathProvider: (_) async => 'clear_rx.jpg',
            ),
          ),
        ),
      );

      await tester.tap(find.text('Upload & Crop from Gallery'));
      await tester.pumpAndSettle();

      expect(find.text('Metformin'), findsOneWidget);
      expect(find.text('⚠️ LOW CLARITY / MANUAL EDIT'), findsNothing);
      expect(tester.takeException(), isNull);

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
    });

    testWidgets('Low-clarity OCR scan triggers AI Vision fallback button and updates parsed cards',
        (WidgetTester tester) async {
      final provider = AppProvider();
      final ocr = _FakeOcrServiceLowClarity();
      final aiVision = _FakeAiVisionService();

      tester.view.physicalSize = const Size(412 * 2.6, 915 * 2.6);
      tester.view.devicePixelRatio = 2.6;

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider<AppProvider>.value(
            value: provider,
            child: ScanScreen(
              onSaved: () {},
              ocrService: ocr,
              aiVisionService: aiVision,
              imagePathProvider: (_) async => 'unclear_handwriting.jpg',
            ),
          ),
        ),
      );

      await tester.tap(find.text('Upload & Crop from Gallery'));
      await tester.pumpAndSettle();

      expect(find.text('⚠️ LOW CLARITY / MANUAL EDIT'), findsOneWidget);
      expect(find.text('Scan with AI Vision'), findsOneWidget);

      await tester.tap(find.text('Scan with AI Vision'));
      await tester.pumpAndSettle();

      expect(find.text('Paracetamol'), findsOneWidget);
      expect(find.text('⚠️ LOW CLARITY / MANUAL EDIT'), findsNothing);
      expect(tester.takeException(), isNull);

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
    });

    testWidgets('AI Vision Exception handles error gracefully with SnackBar notification',
        (WidgetTester tester) async {
      final provider = AppProvider();
      final ocr = _FakeOcrServiceLowClarity();
      final failingAiVision = _FakeAiVisionService(shouldThrow: true);

      tester.view.physicalSize = const Size(412 * 2.6, 915 * 2.6);
      tester.view.devicePixelRatio = 2.6;

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider<AppProvider>.value(
            value: provider,
            child: ScanScreen(
              onSaved: () {},
              ocrService: ocr,
              aiVisionService: failingAiVision,
              imagePathProvider: (_) async => 'corrupt_image.jpg',
            ),
          ),
        ),
      );

      await tester.tap(find.text('Upload & Crop from Gallery'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Scan with AI Vision'));
      await tester.pumpAndSettle();

      expect(find.text('AI Vision processing unavailable. Please edit medicines manually.'), findsOneWidget);
      expect(tester.takeException(), isNull);

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
    });
  });
}