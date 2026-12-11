import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import '../services/ocr_service.dart';

class PrescriptionRagKnowledge {
  Map<String, dynamic>? _kbData;

  static const Map<String, dynamic> _defaultKbData = {
    "medications": [
      {
        "name": "Amoxicillin",
        "aliases": ["Amox", "Amoxicap", "Moxaclav"],
        "default_dosage": "500 mg",
        "default_frequency": "Three Times Daily",
        "default_meal_timing": "After Meal"
      },
      {
        "name": "Azithromycin",
        "aliases": ["Azith", "Azithrocin", "Zithromax"],
        "default_dosage": "500 mg",
        "default_frequency": "Once Daily",
        "default_meal_timing": "Before Meal"
      },
      {
        "name": "Atorvastatin",
        "aliases": ["Atorva", "Lipitor", "Atova"],
        "default_dosage": "20 mg",
        "default_frequency": "Once Daily",
        "default_meal_timing": "After Meal"
      },
      {
        "name": "Amlodipine",
        "aliases": ["Amlo", "Amlocal", "Norvasc"],
        "default_dosage": "5 mg",
        "default_frequency": "Once Daily",
        "default_meal_timing": "After Meal"
      },
      {
        "name": "Cefuroxime",
        "aliases": ["Cefu", "Cefur", "Kilbac"],
        "default_dosage": "500 mg",
        "default_frequency": "Twice Daily",
        "default_meal_timing": "After Meal"
      },
      {
        "name": "Losartan",
        "aliases": ["Losa", "Losar", "Cozaar"],
        "default_dosage": "50 mg",
        "default_frequency": "Once Daily",
        "default_meal_timing": "After Meal"
      },
      {
        "name": "Metformin",
        "aliases": ["Met", "Glucophage", "Comet"],
        "default_dosage": "500 mg",
        "default_frequency": "Twice Daily",
        "default_meal_timing": "After Meal"
      },
      {
        "name": "Napa",
        "aliases": ["Napa Extra", "Paracetamol", "Ace", "Pyrex"],
        "default_dosage": "500 mg",
        "default_frequency": "Three Times Daily",
        "default_meal_timing": "After Meal"
      },
      {
        "name": "Omeprazole",
        "aliases": ["Omez", "Seclo", "Losec"],
        "default_dosage": "20 mg",
        "default_frequency": "Twice Daily",
        "default_meal_timing": "Before Meal"
      },
      {
        "name": "Pantoprazole",
        "aliases": ["Panto", "Sergel", "Pantocid"],
        "default_dosage": "20 mg",
        "default_frequency": "Twice Daily",
        "default_meal_timing": "Before Meal"
      },
      {
        "name": "Thyrox",
        "aliases": ["Eltroxin", "Thyroxine", "Levothyroxine"],
        "default_dosage": "50 mcg",
        "default_frequency": "Once Daily",
        "default_meal_timing": "Before Meal"
      },
      {
        "name": "Ultrafen",
        "aliases": ["Ultrafen Plus", "Naproxen", "Aleve"],
        "default_dosage": "500 mg",
        "default_frequency": "Twice Daily",
        "default_meal_timing": "After Meal"
      }
    ],
    "shorthand": {
      "1+0+1": "Twice Daily",
      "1-0-1": "Twice Daily",
      "2+0+2": "Twice Daily",
      "BD": "Twice Daily",
      "BID": "Twice Daily",
      "1+1+1": "Three Times Daily",
      "1-1-1": "Three Times Daily",
      "3x": "Three Times Daily",
      "3x a day": "Three Times Daily",
      "TDS": "Three Times Daily",
      "TID": "Three Times Daily",
      "1+0+0": "Once Daily",
      "1-0-0": "Once Daily",
      "0+0+1": "Once Daily",
      "0-0-1": "Once Daily",
      "OD": "Once Daily",
      "QD": "Once Daily",
      "HS": "Once Daily"
    },
    "meal_timing": {
      "ac": "Before Meal",
      "empty stomach": "Before Meal",
      "before meal": "Before Meal",
      "khawar age": "Before Meal",
      "খাওয়ার আগে": "Before Meal",
      "খাবার আগে": "Before Meal",
      "খালি পেটে": "Before Meal",
      "pc": "After Meal",
      "after meal": "After Meal",
      "after food": "After Meal",
      "khawar por": "After Meal",
      "খাওয়ার পর": "After Meal",
      "খাবার পর": "After Meal",
      "with water": "With Water",
      "panir sathe": "With Water",
      "পানির সাথে": "With Water"
    }
  };

  Future<void> init() async {
    try {
      final jsonString = await rootBundle.loadString('assets/prescription_rag_kb.json');
      _kbData = jsonDecode(jsonString) as Map<String, dynamic>;
    } catch (_) {
      _kbData = _defaultKbData;
    }
  }

  Map<String, dynamic> get kbData => _kbData ?? _defaultKbData;

  String retrieveContext({required String rawOcrTextHint, String? queryText}) {
    final combined = '$rawOcrTextHint ${queryText ?? ''}'.toLowerCase();
    final data = kbData;
    final medications = data['medications'] as List<dynamic>? ?? [];

    final matchedMeds = <String>[];
    for (final m in medications) {
      final map = m as Map<String, dynamic>;
      final name = map['name'] as String;
      final aliases = (map['aliases'] as List<dynamic>? ?? []).map((e) => e.toString().toLowerCase()).toList();

      if (combined.contains(name.toLowerCase()) || aliases.any((a) => combined.contains(a))) {
        matchedMeds.add(
          '- $name (aliases: ${aliases.join(", ")}) -> Default: ${map["default_dosage"]}, ${map["default_frequency"]}, ${map["default_meal_timing"]}',
        );
      }
    }

    if (matchedMeds.isEmpty) {
      for (final m in medications.take(3)) {
        final map = m as Map<String, dynamic>;
        matchedMeds.add(
          '- ${map["name"]} -> Default: ${map["default_dosage"]}, ${map["default_frequency"]}, ${map["default_meal_timing"]}',
        );
      }
    }

    return '''
[RAG KNOWLEDGE BASE GROUNDING]
Matching Reference Medications:
${matchedMeds.join("\n")}

Shorthand Reference Rules:
- 1+0+1 / BD / BID = Twice Daily (20:00)
- 1+1+1 / TDS / TID = Three Times Daily (20:00)
- 1+0+0 / 0+0+1 / OD / QD = Once Daily (08:00 / 20:00)

Meal Timing Reference Rules:
- ac / empty stomach / খাওয়ার আগে / খালি পেটে = Before Meal
- pc / after meal / খাবার পর = After Meal
- with water / পানির সাথে = With Water
''';
  }

  List<ParsedMedicationItem> matchRagMedications(String text) {
    final lower = text.toLowerCase();
    final data = kbData;
    final medications = data['medications'] as List<dynamic>? ?? [];
    final results = <ParsedMedicationItem>[];

    for (final m in medications) {
      final map = m as Map<String, dynamic>;
      final name = map['name'] as String;
      final aliases = (map['aliases'] as List<dynamic>? ?? []).map((e) => e.toString().toLowerCase()).toList();

      if (lower.contains(name.toLowerCase()) || aliases.any((a) => lower.contains(a))) {
        final freq = map['default_frequency'] as String? ?? 'Twice Daily';
        final time = (freq == 'Once Daily') ? '08:00' : '20:00';
        results.add(
          ParsedMedicationItem(
            medicineName: name,
            dosage: map['default_dosage'] as String? ?? '500 mg',
            frequency: freq,
            mealTiming: map['default_meal_timing'] as String? ?? 'After Meal',
            durationDays: 7,
            initialPills: 21,
            reminderTime: time,
          ),
        );
      }
    }

    return results;
  }
}