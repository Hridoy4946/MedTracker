import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

class ParsedMedicationItem {
  final String medicineName;
  final String dosage;
  final String frequency;
  final String mealTiming;
  final int durationDays;
  final int initialPills;
  final String reminderTime;

  ParsedMedicationItem({
    required this.medicineName,
    required this.dosage,
    required this.frequency,
    required this.mealTiming,
    this.durationDays = 7,
    this.initialPills = 20,
    this.reminderTime = '20:00',
  });
}

class ParsedPrescription {
  final String rawText;
  final List<ParsedMedicationItem> medications;
  final bool isLowClarity;

  ParsedPrescription({
    required this.rawText,
    required this.medications,
    this.isLowClarity = false,
  });

  String get medicineName => medications.isNotEmpty ? medications.first.medicineName : 'Ibuprofen';
  String get dosage => medications.isNotEmpty ? medications.first.dosage : '400 mg';
  String get frequency => medications.isNotEmpty ? medications.first.frequency : 'Twice Daily';
  String get mealTiming => medications.isNotEmpty ? medications.first.mealTiming : 'After Meal';
}

class _ParsedCandidate {
  final ParsedMedicationItem item;
  final bool hasExplicitDosage;

  _ParsedCandidate({
    required this.item,
    required this.hasExplicitDosage,
  });
}

class OcrService {
  final TextRecognizer _recognizer = TextRecognizer(script: TextRecognitionScript.latin);

  static final RegExp _dosageRegex = RegExp(
    r'(\d+(?:\.\d+)?(?:\s*/\s*\d+(?:\.\d+)?)?\s*(?:mg|mcg|ug|µg|gm|g|ml|iu|units|meq|%)(?![a-z]))',
    caseSensitive: false,
  );

  static final RegExp _medPrefixRegex = RegExp(
    r'^(?:rx[:/\s]*|(?:\(\d+\)|\d+[.)]|[•\-*])\s*)*(?:tab|tablet|tablets|cap|capsule|capsules|ts|tsp|syr|syrup|inj|injection|oint|ointment|susp|suspension|drops?|gel|cream|inhaler|spray)\.?\s+(?!#?\d+\b)',
    caseSensitive: false,
  );

  static final RegExp _numberedMedLineRegex = RegExp(
    r'^(?:\(\d+\)|\d+[.)])\s+[A-Za-z]{3,}',
  );

  static final RegExp _stripPrefixRegex = RegExp(
    r'^(?:rx[:/\s]*|(?:\(\d+\)|\d+[.)]|[•\-*])\s*|(?:tab|tablet|tablets|cap|capsule|capsules|ts|tsp|syr|syrup|inj|injection|oint|ointment|susp|suspension|drops?|gel|cream|inhaler|spray)\.?\s+)+',
    caseSensitive: false,
  );

  static final RegExp _shorthandFreqRegex = RegExp(
    r'\b([0-3](?:/2)?)\s*[+\-]\s*([0-3](?:/2)?)\s*[+\-]\s*([0-3](?:/2)?)(?:\s*[+\-]\s*([0-3](?:/2)?))?\b',
  );

  static final RegExp _noisePrefixRegex = RegExp(
    r'^(?:hospital|clinic|medical\s+college|diagnostic|pharmacy|chamber|center|centre|dr\.?|doctor|prof\.?|professor|assoc\.?|asst\.?|consultant|physician|dept\.?|department|reg\.?|bmdc|mbbs|fcps|md\b|ms\b|bds|ph\b|phone|mob|mobile|tel|email|web|www\.|http|patient|pt\.?|name|age|sex|gender|weight|wt|height|ht|date|dt|uhid|mrn|id|ref|address|addr|bp|blood\s+pressure|pulse|pr\b|hr\b|temp|temperature|spo2|rr\b|rbs|fbs|ppbs|hba1c|bmi|o/e|c/c|h/o|p/h|d/d|dx|diagnosis|complaints?|history|ad\b|adv\.?|advice|inv\.?|investigations?|lab|tests?|note|notes|follow[\s-]*up|review|next\s+visit|sign|signature|seal)(?:\s*[:.\-/]|\s|$)',
    caseSensitive: false,
  );

  static final RegExp _clinicDegreeAnywhereRegex = RegExp(
    r'\b(?:hospital|clinic|diagnostic|medical\s+center|medical\s+centre|mbbs|fcps|bmdc|signature)\b',
    caseSensitive: false,
  );

  static final RegExp _clinicalConditionOrAdvisoryRegex = RegExp(
    r'\b(?:htn|hypertension|hypothyroidism|hyperthyroidism|aki|ckd|dm|t2dm|diabetes|copd|asthma|ihd|cad|gerd|uti|x-?ray|xray|x\s+ray|mri|ct\s*scan|usg|ultrasound|ecg|echo|cbc|esr|crp|knee\s*cap|kneecap|physio|physiotherapy)\b',
    caseSensitive: false,
  );

  Future<ParsedPrescription> scanPrescription(String imagePath) async {
    final inputImage = InputImage.fromFilePath(imagePath);
    final RecognizedText recognized = await _recognizer.processImage(inputImage);
    final raw = recognized.text.trim();
    return parseText(raw);
  }

  ParsedPrescription parseText(String raw) {
    final trimmedRaw = raw.trim();
    if (trimmedRaw.isEmpty) {
      return _lowClarityFallback('');
    }

    final lines = _preprocessLines(trimmedRaw);
    if (lines.isEmpty) {
      return _lowClarityFallback(trimmedRaw);
    }

    final candidates = <_ParsedCandidate>[];

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (_isNoiseLine(line)) continue;

      final dosageMatch = _dosageRegex.firstMatch(line);
      final hasMedPrefix = _medPrefixRegex.hasMatch(line);
      final isNumberedMed = _numberedMedLineRegex.hasMatch(line);

      if (dosageMatch == null && !hasMedPrefix && !isNumberedMed) {
        continue;
      }

      String? dosage = dosageMatch?.group(0)?.trim();
      String rawMedPart = dosageMatch != null
          ? line.substring(0, dosageMatch.start).trim()
          : _stripTrailingInstructions(line);

      String medicine = _cleanMedicineName(rawMedPart);
      if (medicine.length < 2 && i > 0 && !_isNoiseLine(lines[i - 1])) {
        final prevCandidate = _cleanMedicineName(_stripTrailingInstructions(lines[i - 1]));
        if (RegExp(r'[A-Za-z]{3,}').hasMatch(prevCandidate) && !_dosageRegex.hasMatch(lines[i - 1])) {
          medicine = prevCandidate;
        }
      }

      // Skip if this looks like a pure quantity/instruction line (e.g., "Cap #21")
      if (medicine.isEmpty && !hasMedPrefix && dosageMatch == null) {
        continue;
      }

      String frequency = 'Once Daily';
      String mealTiming = 'After Meal';
      int durationDays = 14;
      int? explicitDuration;
      int? explicitPills;
      String reminderTime = candidates.isEmpty ? '08:00' : '20:00';
      bool hasExplicitFrequency = false;

      int consumedUntil = i;
      for (int j = i; j <= i + 2 && j < lines.length; j++) {
        final targetLine = lines[j];
        if (j > i) {
          if (_isNoiseLine(targetLine) || _startsNewMedication(targetLine)) {
            break;
          }
          if (dosage == null) {
            final contDosage = _dosageRegex.firstMatch(targetLine);
            if (contDosage != null) {
              dosage = contDosage.group(0)!.trim();
            }
          }
          consumedUntil = j;
        }

        final freqResult = _extractFrequencyAndTime(targetLine);
        if (freqResult != null) {
          frequency = freqResult.frequency;
          if (freqResult.reminderTime != null) {
            reminderTime = freqResult.reminderTime!;
          }
          hasExplicitFrequency = true;
        }

        final mealResult = _extractMealTiming(targetLine);
        if (mealResult != null) {
          mealTiming = mealResult;
        }

        final durResult = _extractDurationDays(targetLine);
        if (durResult != null) {
          explicitDuration = durResult;
          durationDays = durResult;
        }

        final qtyResult = _extractInitialPills(targetLine);
        if (qtyResult != null) {
          explicitPills = qtyResult;
        }
      }

      i = consumedUntil;

      // Require either a valid medicine name or explicit dosage+prefix; skip pure noise numbers
      final hasLetters = RegExp(r'[A-Za-z]{2,}').hasMatch(medicine);
      if (!hasLetters && dosage == null) {
        continue;
      }
      if (!hasLetters) {
        medicine = 'Medication ${candidates.length + 1}';
      }

      final dosesPerDay = _dosesPerDayFromFrequency(frequency);
      if (!hasExplicitFrequency) {
        frequency = 'Once Daily';
      }
      if (frequency == 'Twice Daily' || frequency == 'Three Times Daily' || frequency == 'Four Times Daily') {
        reminderTime = '20:00';
      }

      final resolvedPills = explicitPills ?? (explicitDuration != null ? (dosesPerDay * explicitDuration).clamp(1, 180) : 28);

      candidates.add(
        _ParsedCandidate(
          item: ParsedMedicationItem(
            medicineName: medicine,
            dosage: dosage ?? 'As prescribed',
            frequency: frequency,
            mealTiming: mealTiming,
            durationDays: durationDays,
            initialPills: resolvedPills,
            reminderTime: reminderTime,
          ),
          hasExplicitDosage: dosage != null,
        ),
      );
    }

    final isGarbled = _isGarbledText(trimmedRaw);
    final hasClearDrugAndDosage = candidates.any(
      (c) =>
          c.hasExplicitDosage &&
          RegExp(r'[A-Za-z]{3,}').hasMatch(c.item.medicineName) &&
          !c.item.medicineName.startsWith('Medication '),
    );

    if (candidates.isEmpty) {
      return _lowClarityFallback(trimmedRaw);
    }

    final isLowClarity = trimmedRaw.length < 6 || isGarbled || !hasClearDrugAndDosage;

    return ParsedPrescription(
      rawText: trimmedRaw,
      medications: candidates.map((c) => c.item).toList(),
      isLowClarity: isLowClarity,
    );
  }

  ParsedPrescription _lowClarityFallback(String rawText) {
    return ParsedPrescription(
      rawText: rawText,
      medications: [
        ParsedMedicationItem(
          medicineName: 'Ibuprofen',
          dosage: '400 mg',
          frequency: 'Twice Daily',
          mealTiming: 'After Meal',
          durationDays: 7,
          initialPills: 20,
          reminderTime: '20:00',
        ),
      ],
      isLowClarity: true,
    );
  }

  List<String> _preprocessLines(String raw) {
    final normalized = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final result = <String>[];

    for (final rawLine in normalized.split('\n')) {
      final line = rawLine.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (line.isEmpty) continue;

      // Split merged inline numbered drugs like "(1) Tab A 500mg (2) Cap B 20mg"
      final splitChunks = line.split(RegExp(r'(?<!^)(?=\(\d+\)\s*[A-Za-z])'));
      for (final chunk in splitChunks) {
        final trimmed = chunk.trim();
        if (trimmed.isNotEmpty) {
          result.add(trimmed);
        }
      }
    }
    return result;
  }

  bool _isNoiseLine(String line) {
    final lower = line.toLowerCase();
    if (RegExp(r'^r[x/]?[:.\s]*$', caseSensitive: false).hasMatch(line)) {
      return true;
    }

    // Must have at least 2 alphanumeric chars
    final alphaNumCount = RegExp(r'[A-Za-z0-9\u0980-\u09FF]').allMatches(line).length;
    if (alphaNumCount < 2) return true;

    final hasMedPrefix = _medPrefixRegex.hasMatch(line);
    if (!hasMedPrefix) {
      if (_noisePrefixRegex.hasMatch(line)) return true;
      if (_clinicDegreeAnywhereRegex.hasMatch(line)) return true;
      if (RegExp(r'\bbp\s*[-:]?\s*\d{2,3}\s*/\s*\d{2,3}', caseSensitive: false).hasMatch(line)) {
        return true;
      }
      if (RegExp(r'^\d{1,2}\s*[/-]\s*\d{1,2}\s*[/-]\s*\d{2,4}$').hasMatch(line)) {
        return true;
      }

      // Clinical diagnoses or non-drug advice lines without dosage or frequency shorthand
      final strippedListLeader = lower.replaceFirst(RegExp(r'^(?:\(\d+\)|\d+[.)]|[•\-*])\s*'), '');
      if (_clinicalConditionOrAdvisoryRegex.hasMatch(strippedListLeader) &&
          !_dosageRegex.hasMatch(line) &&
          !_shorthandFreqRegex.hasMatch(line)) {
        return true;
      }
    }

    return false;
  }

  bool _startsNewMedication(String line) {
    if (_medPrefixRegex.hasMatch(line) || _numberedMedLineRegex.hasMatch(line)) {
      return true;
    }
    final dosageMatch = _dosageRegex.firstMatch(line);
    if (dosageMatch != null) {
      final beforeDosage = _cleanMedicineName(line.substring(0, dosageMatch.start));
      if (RegExp(r'[A-Za-z]{3,}').hasMatch(beforeDosage)) {
        return true;
      }
    }
    return false;
  }

  String _stripTrailingInstructions(String line) {
    var result = line;
    final cutPatterns = [
      _shorthandFreqRegex,
      RegExp(
        r'\b(?:once|twice|thrice|daily|tds|tid|bid|bd|qid|od|hs|\d+\s*x(?:\s*a\s*day|\s*daily)?|\d+\s*times|before\s+meal|after\s+meal|empty\s+stomach|with\s+water|duration|qty|quantity|for\s+\d+\s*(?:days?|weeks?|months?)|x\s*\d+\s*(?:days?|d))\b',
        caseSensitive: false,
      ),
      RegExp(r'#\s*\d+'),
    ];
    for (final pattern in cutPatterns) {
      final m = pattern.firstMatch(result);
      if (m != null && m.start > 0) {
        result = result.substring(0, m.start);
      }
    }
    return result.trim();
  }

  String _cleanMedicineName(String raw) {
    var cleaned = raw.trim();
    cleaned = cleaned.replaceAll(_stripPrefixRegex, '');
    cleaned = cleaned.replaceAll(RegExp(r'[|~_{}\[\]]'), ' ');
    cleaned = cleaned.replaceAll(RegExp(r'^[:;,\-.\s]+|[:;,\-.\s]+$'), '');
    cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();
    return cleaned;
  }

  _FreqParseResult? _extractFrequencyAndTime(String line) {
    final shorthand = _shorthandFreqRegex.firstMatch(line);
    if (shorthand != null) {
      final s1 = _isNonZeroDose(shorthand.group(1)!);
      final s2 = _isNonZeroDose(shorthand.group(2)!);
      final s3 = _isNonZeroDose(shorthand.group(3)!);
      final s4 = shorthand.group(4) != null && _isNonZeroDose(shorthand.group(4)!);
      final count = [s1, s2, s3, s4].where((e) => e).length;

      if (count >= 4) {
        return const _FreqParseResult('Four Times Daily', '20:00');
      } else if (count == 3) {
        return const _FreqParseResult('Three Times Daily', '20:00');
      } else if (count == 2) {
        return const _FreqParseResult('Twice Daily', '20:00');
      } else if (count == 1) {
        if (s1) return const _FreqParseResult('Once Daily', '08:00');
        if (s2) return const _FreqParseResult('Once Daily', '14:00');
        return const _FreqParseResult('Once Daily', '20:00');
      }
    }

    final lower = line.toLowerCase();
    if (RegExp(r'\b(?:four\s+times|4\s*times|4\s*x(?:\s*a\s*day|\s*daily)?|qid|q6h)\b').hasMatch(lower)) {
      return const _FreqParseResult('Four Times Daily', '20:00');
    }
    if (RegExp(r'\b(?:three\s+times|thrice|3\s*times|3\s*x(?:\s*a\s*day|\s*daily)?|tds|tid|q8h)\b').hasMatch(lower)) {
      return const _FreqParseResult('Three Times Daily', '20:00');
    }
    if (RegExp(r'\b(?:twice|2\s*times|2\s*x(?:\s*a\s*day|\s*daily)?|bd|bid|q12h)\b').hasMatch(lower)) {
      return const _FreqParseResult('Twice Daily', '20:00');
    }
    if (RegExp(r'\b(?:once|1\s*time|1\s*x(?:\s*a\s*day|\s*daily)?|od|q24h|daily|every\s+day)\b').hasMatch(lower)) {
      if (RegExp(r'\b(?:morning|am)\b').hasMatch(lower)) {
        return const _FreqParseResult('Once Daily', '08:00');
      }
      if (RegExp(r'\b(?:night|bedtime|hs|evening|pm)\b').hasMatch(lower)) {
        return const _FreqParseResult('Once Daily', '20:00');
      }
      return const _FreqParseResult('Once Daily', null);
    }
    if (RegExp(r'\b(?:hs|at\s+night|bedtime|every\s+night)\b').hasMatch(lower)) {
      return const _FreqParseResult('Once Daily', '20:00');
    }
    return null;
  }

  bool _isNonZeroDose(String token) {
    if (token == '0') return false;
    return true;
  }

  String? _extractMealTiming(String line) {
    final lower = line.toLowerCase();
    if (RegExp(r'\b(?:before\s+meal|before\s+food|before\s+breakfast|before\s+lunch|before\s+dinner|empty\s+stomach|ac|khabar\s+age|khawar\s+age|khali\s+pete)\b')
            .hasMatch(lower) ||
        line.contains('খাওয়ার আগে') ||
        line.contains('খাবার আগে') ||
        line.contains('খালি পেটে')) {
      return 'Before Meal';
    }
    if (RegExp(r'\b(?:with\s+water|plenty\s+of\s+water|panir\s+sathe)\b').hasMatch(lower) ||
        line.contains('পানির সাথে') ||
        line.contains('জলের সাথে')) {
      return 'With Water';
    }
    if (RegExp(r'\b(?:after\s+meal|after\s+food|after\s+breakfast|after\s+lunch|after\s+dinner|with\s+meal|with\s+food|pc|khabar\s+por|khawar\s+por)\b')
            .hasMatch(lower) ||
        line.contains('খাওয়ার পর') ||
        line.contains('খাবার পর')) {
      return 'After Meal';
    }
    return null;
  }

  int? _extractDurationDays(String line) {
    final durLabel = RegExp(r'duration\s*[:\-]?\s*(\d+)\s*(?:days?|d\b)?', caseSensitive: false).firstMatch(line);
    if (durLabel != null) {
      return int.tryParse(durLabel.group(1)!);
    }
    final daysMatch = RegExp(r'(?:for|x|×)?\s*(\d+)\s*(?:days?|d\b|দিন)', caseSensitive: false).firstMatch(line);
    if (daysMatch != null) {
      final value = int.tryParse(daysMatch.group(1)!);
      if (value != null && value > 0 && value <= 365) {
        return value;
      }
    }
    final weeksMatch = RegExp(r'(\d+)\s*(?:weeks?|wks?)', caseSensitive: false).firstMatch(line);
    if (weeksMatch != null) {
      final value = int.tryParse(weeksMatch.group(1)!);
      if (value != null && value > 0) return value * 7;
    }
    final monthsMatch = RegExp(r'(\d+)\s*(?:months?|mos?)', caseSensitive: false).firstMatch(line);
    if (monthsMatch != null) {
      final value = int.tryParse(monthsMatch.group(1)!);
      if (value != null && value > 0) return value * 30;
    }
    return null;
  }

  int? _extractInitialPills(String line) {
    final labeledQty = RegExp(
      r'(?:qty|quantity|total|count|tablets|capsules|tabs?|caps?|nos?|pcs?)\s*[:#\-]+\s*(\d+)',
      caseSensitive: false,
    ).firstMatch(line);
    if (labeledQty != null) {
      return int.tryParse(labeledQty.group(1)!);
    }

    final suffixQty = RegExp(
      r'\b(\d+)\s*(?:tablets|capsules|tabs|caps|pills|nos|pcs)\b',
      caseSensitive: false,
    ).firstMatch(line);
    if (suffixQty != null) {
      return int.tryParse(suffixQty.group(1)!);
    }

    final hashQty = RegExp(r'#\s*(\d+)\b').firstMatch(line);
    if (hashQty != null) {
      return int.tryParse(hashQty.group(1)!);
    }

    return null;
  }

  int _dosesPerDayFromFrequency(String frequency) {
    switch (frequency) {
      case 'Four Times Daily':
        return 4;
      case 'Three Times Daily':
        return 3;
      case 'Twice Daily':
        return 2;
      default:
        return 1;
    }
  }

  bool _isGarbledText(String raw) {
    final noSpaces = raw.replaceAll(RegExp(r'\s+'), '');
    if (noSpaces.isEmpty) return true;
    final validChars = RegExp(r'[A-Za-z0-9\u0980-\u09FF]').allMatches(noSpaces).length;
    final ratio = validChars / noSpaces.length;
    return ratio < 0.50;
  }

  void dispose() => _recognizer.close();
}

class _FreqParseResult {
  final String frequency;
  final String? reminderTime;

  const _FreqParseResult(this.frequency, this.reminderTime);
}
