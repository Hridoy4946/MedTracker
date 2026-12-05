import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

class ParsedPrescription {
  final String rawText;
  final String medicineName;
  final String dosage;
  final String frequency;
  final String mealTiming;

  ParsedPrescription({
    required this.rawText,
    required this.medicineName,
    required this.dosage,
    required this.frequency,
    required this.mealTiming,
  });
}

class OcrService {
  final TextRecognizer _recognizer = TextRecognizer(script: TextRecognitionScript.latin);

  Future<ParsedPrescription> scanPrescription(String imagePath) async {
    final inputImage = InputImage.fromFilePath(imagePath);
    final RecognizedText recognized = await _recognizer.processImage(inputImage);
    final raw = recognized.text.trim();
    return parseText(raw);
  }

  ParsedPrescription parseText(String raw) {
    final lines = raw.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    String medicine = '';
    String dosage = '500 mg';
    String frequency = 'Twice Daily';
    String mealTiming = 'After Meal';

    final dosageRegex = RegExp(r'(\d+\s*(?:mg|ml|mcg|g))', caseSensitive: false);
    for (final line in lines) {
      final lower = line.toLowerCase();
      if (lower.startsWith('rx') || dosageRegex.hasMatch(line)) {
        final cleaned = line.replaceAll(RegExp(r'^rx[:/\s]*', caseSensitive: false), '').trim();
        final match = dosageRegex.firstMatch(cleaned);
        if (match != null) {
          dosage = match.group(0)!;
          medicine = cleaned.substring(0, match.start).trim();
          if (medicine.isEmpty) medicine = cleaned;
        } else {
          medicine = cleaned;
        }
        break;
      }
    }

    if (medicine.isEmpty && lines.isNotEmpty) {
      medicine = lines.first;
    }

    final lowerAll = raw.toLowerCase();
    if (lowerAll.contains('every 6') || lowerAll.contains('three') || lowerAll.contains('tid')) {
      frequency = 'Three Times Daily';
    } else if (lowerAll.contains('once') || lowerAll.contains('od') || lowerAll.contains('daily')) {
      frequency = 'Once Daily';
    }

    if (lowerAll.contains('before meal') || lowerAll.contains('empty stomach')) {
      mealTiming = 'Before Meal';
    } else if (lowerAll.contains('with water')) {
      mealTiming = 'With Water';
    }

    return ParsedPrescription(
      rawText: raw,
      medicineName: medicine.isEmpty ? 'Ibuprofen' : medicine,
      dosage: dosage,
      frequency: frequency,
      mealTiming: mealTiming,
    );
  }

  void dispose() => _recognizer.close();
}