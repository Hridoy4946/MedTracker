import 'package:flutter_test/flutter_test.dart';
import 'package:medtrack/services/ocr_service.dart';
import 'package:medtrack/theme/app_theme.dart';

void main() {
  late OcrService ocrService;

  setUp(() {
    ocrService = OcrService();
  });

  group('OcrService Shorthand and Prescription Text Parsing Tests', () {
    test('Parses standard prescription line with dosage and frequency shorthand', () {
      const rawText = 'Tab. Amoxicillin 500mg 1+0+1 after meal';
      final parsed = ocrService.parseText(rawText);

      expect(parsed.medicineName, equals('Amoxicillin'));
      expect(parsed.dosage, equals('500mg'));
      expect(parsed.frequency, equals('Twice Daily'));
      expect(parsed.mealTiming, equals('After Meal'));
      expect(parsed.isLowClarity, isFalse);
    });

    test('Parses capsule line with once daily shorthand and before meal timing', () {
      const rawText = 'Cap. Omeprazole 20mg 1-0-0 empty stomach';
      final parsed = ocrService.parseText(rawText);

      expect(parsed.medicineName, equals('Omeprazole'));
      expect(parsed.dosage, equals('20mg'));
      expect(parsed.frequency, equals('Once Daily'));
      expect(parsed.mealTiming, equals('Before Meal'));
      expect(parsed.reminderTimeOrDefault, equals('08:00'));
      expect(parsed.isLowClarity, isFalse);
    });

    test('Filters clinic/doctor header noise and extracts drug details correctly', () {
      const rawText = '''
City General Hospital
Dr. A. Smith MBBS MD
Patient: Alex Morgan Date: 2026-12-06
BP: 120/80 Pulse: 72
Rx:
1. Metformin 850 mg TDS pc
''';
      final parsed = ocrService.parseText(rawText);

      expect(parsed.medicineName, equals('Metformin'));
      expect(parsed.dosage, equals('850 mg'));
      expect(parsed.frequency, equals('Three Times Daily'));
      expect(parsed.mealTiming, equals('After Meal'));
      expect(parsed.isLowClarity, isFalse);
    });

    test('Parses multi-drug mixed prescription while filtering vitals, diagnoses, and diagnostic advice', () {
      const rawText = '''
Dr. Rahman MBBS, FCPS
Name: Karim Age: 52 Date: 05/12/2026
HTN, Hypothyroidism, AKI/CKD
BP-130/80
Rx
(1) Tab. Losartan 50 mg 0+0+1
(2) Ts. Thyrox 50mcg 1+0+0 Before Meal
(3) Cap. Omeprazole 20 mg 1+0+1 Cap #21
Ad: xray, MRI, Knee Cap, physio
Signature: Dr. Rahman
''';
      final parsed = ocrService.parseText(rawText);

      expect(parsed.isLowClarity, isFalse);
      expect(parsed.medications.length, equals(3));

      expect(parsed.medications[0].medicineName, equals('Losartan'));
      expect(parsed.medications[0].dosage, equals('50 mg'));
      expect(parsed.medications[0].frequency, equals('Once Daily'));
      expect(parsed.medications[0].reminderTime, equals('20:00'));

      expect(parsed.medications[1].medicineName, equals('Thyrox'));
      expect(parsed.medications[1].dosage, equals('50mcg'));
      expect(parsed.medications[1].frequency, equals('Once Daily'));
      expect(parsed.medications[1].mealTiming, equals('Before Meal'));
      expect(parsed.medications[1].reminderTime, equals('08:00'));

      expect(parsed.medications[2].medicineName, equals('Omeprazole'));
      expect(parsed.medications[2].dosage, equals('20 mg'));
      expect(parsed.medications[2].frequency, equals('Twice Daily'));
      expect(parsed.medications[2].initialPills, equals(21));
    });

    test('Parses multi-line continuations and 3x a day without bleeding across adjacent drugs', () {
      const rawText = '''
1. Tab. Napa 500 mg
3x a day after meal for 5 days
2. Tab. Atorvastatin 10 mg
0+0+1
''';
      final parsed = ocrService.parseText(rawText);

      expect(parsed.isLowClarity, isFalse);
      expect(parsed.medications.length, equals(2));

      expect(parsed.medications[0].medicineName, equals('Napa'));
      expect(parsed.medications[0].dosage, equals('500 mg'));
      expect(parsed.medications[0].frequency, equals('Three Times Daily'));
      expect(parsed.medications[0].mealTiming, equals('After Meal'));
      expect(parsed.medications[0].durationDays, equals(5));
      expect(parsed.medications[0].initialPills, equals(15));

      expect(parsed.medications[1].medicineName, equals('Atorvastatin'));
      expect(parsed.medications[1].dosage, equals('10 mg'));
      expect(parsed.medications[1].frequency, equals('Once Daily'));
      expect(parsed.medications[1].reminderTime, equals('20:00'));
    });

    test('Supports Bangla meal timing cues alongside English drug names', () {
      const rawText = '''
1. Cap. Seclo 20 mg 1+0+1 খাবার আগে
2. Tab. Napa 500 mg 1+0+1 পানির সাথে
''';
      final parsed = ocrService.parseText(rawText);

      expect(parsed.isLowClarity, isFalse);
      expect(parsed.medications.length, equals(2));
      expect(parsed.medications[0].mealTiming, equals('Before Meal'));
      expect(parsed.medications[1].mealTiming, equals('With Water'));
    });

    test('Flags low clarity or empty raw text and provides sensible defaults', () {
      const rawText = '';
      final parsed = ocrService.parseText(rawText);

      expect(parsed.medicineName, equals('Ibuprofen'));
      expect(parsed.isLowClarity, isTrue);
    });

    test('Flags garbled or non-drug handwritten OCR text as low clarity', () {
      final garbled = ocrService.parseText('~~~ ??? /// 1234 @@@');
      expect(garbled.isLowClarity, isTrue);

      final vitalsOnly = ocrService.parseText('''
BP-130/80
Age: 45
Ad: xray, MRI, physio
''');
      expect(vitalsOnly.isLowClarity, isTrue);
    });

    test('Normalizes 12-hour and 24-hour reminder times cleanly', () {
      expect(AppTheme.normalizeTimeTo24Hour('8:00 PM'), equals('20:00'));
      expect(AppTheme.normalizeTimeTo24Hour('8:30 AM'), equals('08:30'));
      expect(AppTheme.normalizeTimeTo24Hour('12:00 AM'), equals('00:00'));
      expect(AppTheme.normalizeTimeTo24Hour('12:15 PM'), equals('12:15'));
      expect(AppTheme.formatTime12Hour('20:00'), equals('8:00 PM'));
      expect(AppTheme.formatTime12Hour('8:00 PM'), equals('8:00 PM'));
    });
  });
}

extension on ParsedPrescription {
  String get reminderTimeOrDefault =>
      medications.isNotEmpty ? medications.first.reminderTime : '20:00';
}
