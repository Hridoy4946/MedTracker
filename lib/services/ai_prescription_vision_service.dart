import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../services/ocr_service.dart';
import '../services/prescription_rag_knowledge.dart';

class AiPrescriptionVisionService {
  final String? apiKey;
  final String? apiEndpoint;
  final http.Client _client;
  final PrescriptionRagKnowledge _ragKnowledge;
  Future<void>? _ragInitFuture;

  AiPrescriptionVisionService({
    this.apiKey,
    this.apiEndpoint,
    http.Client? client,
    PrescriptionRagKnowledge? ragKnowledge,
  })  : _client = client ?? http.Client(),
        _ragKnowledge = ragKnowledge ?? PrescriptionRagKnowledge();

  Future<void> _ensureRagInitialized() {
    _ragInitFuture ??= _ragKnowledge.init();
    return _ragInitFuture!;
  }

  Future<ParsedPrescription> recognizePrescriptionWithAi({
    required String imagePath,
    String? rawOcrTextHint,
  }) async {
    await _ensureRagInitialized();

    final effectiveApiKey = apiKey ??
        const String.fromEnvironment(
          'GEMINI_API_KEY',
          defaultValue: '',
        );
    final modelName = const String.fromEnvironment(
      'GEMINI_MODEL',
      defaultValue: 'gemini-3.5-flash-lite',
    );

    final ragContext = _ragKnowledge.retrieveContext(rawOcrTextHint: rawOcrTextHint ?? '');
    String? lastErrorDiagnostic;

    if (effectiveApiKey.isNotEmpty && (apiKey != null || File(imagePath).existsSync())) {
      try {
        List<int> bytes = [];
        if (File(imagePath).existsSync()) {
          bytes = await File(imagePath).readAsBytes();
        }
        final base64Image = base64Encode(bytes);
        final mimeType = _inferMimeType(imagePath);

        final endpoint = apiEndpoint ??
            'https://generativelanguage.googleapis.com/v1beta/models/$modelName:generateContent?key=$effectiveApiKey';

        final promptText = '''
You are an expert clinical prescription recognition AI agent.
Extract all medications from this prescription image using the provided RAG Reference Context.

$ragContext

Raw OCR Hint: ${rawOcrTextHint ?? "None"}

Return ONLY a valid JSON array of objects representing all prescribed medications.
Each object must have the following fields:
- "medicineName": string (e.g. "Amoxicillin")
- "dosage": string (e.g. "500 mg")
- "frequency": string ("Once Daily", "Twice Daily", "Three Times Daily", or "Four Times Daily")
- "mealTiming": string ("Before Meal", "After Meal", or "With Water")
- "durationDays": number (integer days)
- "initialPills": number (integer total count)
- "reminderTime": string (HH:mm format 24h, e.g. "08:00" or "20:00")
''';

        final payload = {
          "contents": [
            {
              "parts": [
                {"text": promptText},
                {
                  "inline_data": {
                    "mime_type": mimeType,
                    "data": base64Image,
                  }
                }
              ]
            }
          ],
          "generationConfig": {
            "responseMimeType": "application/json"
          }
        };

        final response = await _client.post(
          Uri.parse(endpoint),
          headers: {"Content-Type": "application/json"},
          body: jsonEncode(payload),
        );

        if (response.statusCode == 200) {
          final resJson = jsonDecode(response.body) as Map<String, dynamic>;
          final text = _extractTextFromGeminiResponse(resJson);
          final items = _parseJsonArrayToMedications(text);
          if (items.isNotEmpty) {
            return ParsedPrescription(
              rawText: '${rawOcrTextHint ?? ""}\n[Extracted via Gemini AI Vision]',
              medications: items,
              isLowClarity: false,
            );
          }
        } else {
          final cleanBody = _redactApiKeyInString(response.body);
          if (response.statusCode == 400 || response.statusCode == 401 || response.statusCode == 403) {
            lastErrorDiagnostic = 'HTTP ${response.statusCode} (API key unconfigured or invalid. Pass --dart-define=GEMINI_API_KEY=...)';
          } else {
            lastErrorDiagnostic = 'HTTP ${response.statusCode}: $cleanBody';
          }
          debugPrint('Gemini API Vision Error: ${_redactApiKeyInString(endpoint)} -> $lastErrorDiagnostic');
        }
      } catch (e, st) {
        lastErrorDiagnostic = 'Exception: ${_redactApiKeyInString(e.toString())}';
        debugPrint('Gemini API Vision Exception: $lastErrorDiagnostic\n$st');
      }
    } else if (effectiveApiKey.isEmpty) {
      lastErrorDiagnostic = 'API key unconfigured (Pass --dart-define=GEMINI_API_KEY=...)';
    }

    return _generateFallbackFromHint(imagePath, rawOcrTextHint, lastErrorDiagnostic);
  }

  String _redactApiKeyInString(String input) {
    return input.replaceAll(RegExp(r'key=[^&"\s]+'), 'key=[REDACTED]');
  }

  String _inferMimeType(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  String _extractTextFromGeminiResponse(Map<String, dynamic> resJson) {
    try {
      final candidates = resJson['candidates'] as List<dynamic>?;
      if (candidates != null && candidates.isNotEmpty) {
        final parts = candidates.first['content']['parts'] as List<dynamic>?;
        if (parts != null && parts.isNotEmpty) {
          return parts.first['text'] as String? ?? '';
        }
      }
    } catch (_) {}
    return '';
  }

  int _parseNumber(dynamic value, int defaultValue) {
    if (value == null) return defaultValue;
    if (value is num) return value.toInt();
    if (value is String) {
      final parsedInt = int.tryParse(value);
      if (parsedInt != null) return parsedInt;
      final parsedDouble = double.tryParse(value);
      if (parsedDouble != null) return parsedDouble.toInt();
    }
    return defaultValue;
  }

  List<ParsedMedicationItem> _parseJsonArrayToMedications(String rawResponse) {
    try {
      var cleaned = rawResponse.trim();
      if (cleaned.startsWith('```json')) {
        cleaned = cleaned.substring(7);
      } else if (cleaned.startsWith('```')) {
        cleaned = cleaned.substring(3);
      }
      if (cleaned.endsWith('```')) {
        cleaned = cleaned.substring(0, cleaned.length - 3);
      }
      cleaned = cleaned.trim();

      final firstBracket = cleaned.indexOf('[');
      final lastBracket = cleaned.lastIndexOf(']');
      if (firstBracket != -1 && lastBracket != -1 && lastBracket > firstBracket) {
        cleaned = cleaned.substring(firstBracket, lastBracket + 1);
      }

      final jsonList = jsonDecode(cleaned) as List<dynamic>?;
      if (jsonList != null && jsonList.isNotEmpty) {
        final items = <ParsedMedicationItem>[];
        for (final item in jsonList) {
          final m = item as Map<String, dynamic>;

          final name = (m['medicineName'] as String?)?.trim();
          final dosage = (m['dosage'] as String?)?.trim();
          final frequency = (m['frequency'] as String?)?.trim();
          final meal = (m['mealTiming'] as String?)?.trim();
          final time = (m['reminderTime'] as String?)?.trim();

          final duration = _parseNumber(m['durationDays'], 7);
          final pills = _parseNumber(m['initialPills'], 21);

          items.add(
            ParsedMedicationItem(
              medicineName: (name != null && name.isNotEmpty) ? name : 'Medication',
              dosage: (dosage != null && dosage.isNotEmpty) ? dosage : '500 mg',
              frequency: (frequency != null && frequency.isNotEmpty) ? frequency : 'Twice Daily',
              mealTiming: (meal != null && meal.isNotEmpty) ? meal : 'After Meal',
              durationDays: duration > 0 ? duration : 7,
              initialPills: pills > 0 ? pills : 21,
              reminderTime: (time != null && time.isNotEmpty) ? time : '20:00',
            ),
          );
        }
        return items;
      }
    } catch (_) {}
    return [];
  }

  ParsedPrescription _generateFallbackFromHint(String imagePath, String? rawOcrTextHint, [String? diagnostic]) {
    final hint = (rawOcrTextHint ?? '').trim();
    final diagSuffix = diagnostic != null ? '\n[$diagnostic]' : '';

    if (hint.isNotEmpty) {
      final matched = _ragKnowledge.matchRagMedications(hint);
      if (matched.isNotEmpty) {
        return ParsedPrescription(
          rawText: '$hint\n[Grounded via Prescription RAG Agent]$diagSuffix',
          medications: matched,
          isLowClarity: false,
        );
      }

      final recovered = _recoverMedicationsFromSparseText(hint);
      if (recovered.isNotEmpty) {
        return ParsedPrescription(
          rawText: '$hint\n[Extracted via Vision + RAG Analysis]$diagSuffix',
          medications: recovered,
          isLowClarity: false,
        );
      }

      final ocr = OcrService();
      final parsed = ocr.parseText(hint);
      ocr.dispose();

      if (parsed.medications.isNotEmpty) {
        return ParsedPrescription(
          rawText: '$hint\n[Parsed from prescription text — please review details below]$diagSuffix',
          medications: parsed.medications,
          isLowClarity: false,
        );
      }
    }

    return ParsedPrescription(
      rawText: hint.isNotEmpty
          ? '$hint$diagSuffix'
          : '[AI Vision unconfigured — please enter medicine details below]$diagSuffix',
      medications: [
        ParsedMedicationItem(
          medicineName: '',
          dosage: '',
          frequency: 'Once Daily',
          mealTiming: 'After Meal',
          durationDays: 7,
          initialPills: 14,
          reminderTime: '20:00',
        ),
      ],
      isLowClarity: false,
    );
  }

  List<ParsedMedicationItem> _recoverMedicationsFromSparseText(String hint) {
    final results = <ParsedMedicationItem>[];
    final lines = hint.split('\n');

    final commonDrugs = [
      'Napa',
      'Seclo',
      'Omeprazole',
      'Metformin',
      'Losartan',
      'Amoxicillin',
      'Atorvastatin',
      'Lisinopril',
      'Paracetamol',
      'Sergel',
      'Ace',
      'Alacot',
      'Finix',
      'Azithrocin',
      'Cefuroxime',
      'Pantoprazole',
      'Ultrafen',
      'Thyrox',
      'Amlodipine',
    ];

    for (final line in lines) {
      final lower = line.toLowerCase();
      String? foundDrug;

      for (final drug in commonDrugs) {
        if (lower.contains(drug.toLowerCase())) {
          foundDrug = drug;
          break;
        }
      }

      if (foundDrug == null) {
        final drugNameMatch = RegExp(r'\b[A-Z][a-z]{3,}\b').firstMatch(line);
        if (drugNameMatch != null) {
          final word = drugNameMatch.group(0)!;
          if (!RegExp(r'\b(?:Doctor|Hospital|Clinic|Patient|Date|Name|Age|BP|Pulse|Rx|Tab|Cap|Syr|Inj)\b', caseSensitive: false).hasMatch(word)) {
            foundDrug = word;
          }
        }
      }

      if (foundDrug != null) {
        final dosageMatch = RegExp(r'(\d+\s*(?:mg|mcg|ml|g))\b', caseSensitive: false).firstMatch(line);
        final dosage = dosageMatch != null ? dosageMatch.group(1)! : '500 mg';

        String frequency = 'Twice Daily';
        if (RegExp(r'1\s*[+\-]\s*1\s*[+\-]\s*1|3x|tds|tid', caseSensitive: false).hasMatch(line)) {
          frequency = 'Three Times Daily';
        } else if (RegExp(r'1\s*[+\-]\s*0\s*[+\-]\s*0|0\s*[+\-]\s*0\s*[+\-]\s*1|od|qd', caseSensitive: false).hasMatch(line)) {
          frequency = 'Once Daily';
        }

        String mealTiming = 'After Meal';
        if (RegExp(r'before\s+meal|empty\s+stomach|ac|খাওয়ার আগে|খাবার আগে', caseSensitive: false).hasMatch(line)) {
          mealTiming = 'Before Meal';
        } else if (RegExp(r'with\s+water|পানির সাথে', caseSensitive: false).hasMatch(line)) {
          mealTiming = 'With Water';
        }

        results.add(
          ParsedMedicationItem(
            medicineName: foundDrug,
            dosage: dosage,
            frequency: frequency,
            mealTiming: mealTiming,
            durationDays: 7,
            initialPills: 21,
            reminderTime: frequency == 'Once Daily' ? '08:00' : '20:00',
          ),
        );
      }
    }

    return results;
  }
}