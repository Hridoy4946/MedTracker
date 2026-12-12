import 'package:intl/intl.dart';
import '../services/database_helper.dart';
import '../theme/app_theme.dart';

class AiChatMessage {
  final String text;
  final bool isUser;
  final DateTime timestamp;

  AiChatMessage({
    required this.text,
    required this.isUser,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();
}

class AiAssistantService {
  static const String medicalDisclaimer =
      'ℹ️ Disclaimer: MedTracker AI Assistant organizes your schedule and stock. It does not replace professional medical diagnosis or doctor advice.';

  Future<String> askAssistant({
    required String query,
    required Map<String, dynamic> user,
    Map<String, dynamic>? linkedPatient,
    required double complianceRate,
    required int totalDueToday,
    required int totalTakenToday,
    required List<Map<String, dynamic>> schedules,
    required List<Map<String, dynamic>> inventoryItems,
    required List<DailyAdherenceMetric> weeklyTrend,
  }) async {
    final cleanQuery = query.trim().toLowerCase();
    final patientName = linkedPatient != null ? (linkedPatient['name'] as String) : (user['name'] as String? ?? 'Patient');
    final patientId = linkedPatient != null ? (linkedPatient['id'] as int) : (user['id'] as int? ?? 0);

    final pendingDoses = schedules.where((s) => s['status'] == 'Pending').toList();
    final lowStockItems = inventoryItems.where((i) {
      final count = i['current_pill_count'] as int;
      final threshold = i['low_stock_threshold'] as int;
      return count <= threshold;
    }).toList();

    double avgRate = 0.0;
    if (weeklyTrend.isNotEmpty) {
      final totalSum = weeklyTrend.fold<double>(0.0, (sum, item) => sum + item.rate);
      avgRate = totalSum / weeklyTrend.length;
    }

    if (cleanQuery.contains('remaining') || cleanQuery.contains('due') || cleanQuery.contains('pending')) {
      if (pendingDoses.isEmpty) {
        return 'Great news for $patientName! All scheduled doses for today are complete ($totalTakenToday of $totalDueToday taken).\n\n$medicalDisclaimer';
      }
      final doseList = pendingDoses.map((s) {
        final time24 = (s['scheduled_time'] as String).split(' ').last;
        final time12 = AppTheme.formatTime12Hour(time24);
        return '• ${s['medicine_name']} (${s['dosage']}) at $time12 - ${s['meal_timing']}';
      }).join('\n');
      return 'Here are the remaining pending doses for $patientName today:\n$doseList\n\n$medicalDisclaimer';
    }

    if (cleanQuery.contains('stock') || cleanQuery.contains('low') || cleanQuery.contains('refill') || cleanQuery.contains('cabinet')) {
      if (inventoryItems.isEmpty) {
        return '$patientName\'s medicine cabinet is currently empty. Scan a prescription to start tracking stock.\n\n$medicalDisclaimer';
      }
      if (lowStockItems.isEmpty) {
        final allStock = inventoryItems.map((i) => '• ${i['medicine_name']}: ${i['current_pill_count']} tablets left').join('\n');
        return 'All medications for $patientName are currently in stock:\n$allStock\n\n$medicalDisclaimer';
      }
      final lowList = lowStockItems.map((i) => '• ${i['medicine_name']} (${i['dosage']}): ${i['current_pill_count']} tablets left (Low stock threshold: ${i['low_stock_threshold']})').join('\n');
      return '⚠️ Low Stock Alert for $patientName:\n$lowList\n\nTap the "+15" refill button in your cabinet on Insights screen after refilling.\n\n$medicalDisclaimer';
    }

    if (cleanQuery.contains('adherence') || cleanQuery.contains('7-day') || cleanQuery.contains('trend') || cleanQuery.contains('compliance') || cleanQuery.contains('progress')) {
      final trendSummary = weeklyTrend.map((m) {
        final dt = DateTime.parse(m.date);
        final dayStr = DateFormat('EEE').format(dt);
        return '$dayStr: ${m.totalDue == 0 ? "No doses" : "${(m.rate * 100).round()}% (${m.totalTaken}/${m.totalDue})"}';
      }).join('\n');
      return '$patientName\'s Adherence Summary:\n• Today\'s Compliance: ${(complianceRate * 100).round()}%\n• 7-Day Average: ${(avgRate * 100).round()}%\n\nRecent 7-Day Trend:\n$trendSummary\n\n$medicalDisclaimer';
    }

    if (cleanQuery.contains('shorthand') || cleanQuery.contains('meal') || cleanQuery.contains('timing') || cleanQuery.contains('code') || cleanQuery.contains('abbreviation')) {
      return '''
Medical Shorthand & Meal Timing Guide:
• 1+0+1 / BD / BID: Twice Daily (Morning & Evening)
• 1+1+1 / TDS / TID: Three Times Daily (Morning, Afternoon, Evening)
• 1+0+0 / 0+0+1 / OD / QD: Once Daily
• AC / Before Meal / খালি পেটে: Take on an empty stomach before eating
• PC / After Meal / খাবার পর: Take after completing a meal
• With Water / পানির সাথে: Take with plenty of drinking water

$medicalDisclaimer''';
    }

    // Default intelligent patient context response
    final todayTakenCount = totalTakenToday;
    final todayDueCount = totalDueToday;
    final activeMedsCount = inventoryItems.length;

    return '''
Hello! I am $patientName's MedTracker AI Assistant (ID: #$patientId).

Current Adherence & Cabinet Snapshot:
• Active Cabinet Medications: $activeMedsCount items
• Today's Doses: $todayTakenCount of $todayDueCount taken (${(complianceRate * 100).round()}%)
• 7-Day Adherence Average: ${(avgRate * 100).round()}%
• Low Stock Alerts: ${lowStockItems.length} items

Feel free to ask about remaining doses, low-stock refills, 7-day adherence trends, or medical shorthand!

$medicalDisclaimer''';
  }
}