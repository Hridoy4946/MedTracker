import 'dart:typed_data';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../services/database_helper.dart';
import '../theme/app_theme.dart';

class PdfExportService {
  static Future<Uint8List> buildPdfReport({
    required Map<String, dynamic> user,
    Map<String, dynamic>? linkedPatient,
    required double complianceRate,
    required int totalDueToday,
    required int totalTakenToday,
    required List<Map<String, dynamic>> schedules,
    required List<Map<String, dynamic>> inventoryItems,
    required List<DailyAdherenceMetric> weeklyTrend,
  }) async {
    final pdf = pw.Document();
    final patientName = linkedPatient != null ? linkedPatient['name'] as String : (user['name'] as String? ?? 'Patient');
    final patientEmail = linkedPatient != null ? linkedPatient['email'] as String : (user['email'] as String? ?? '');
    final patientId = linkedPatient != null ? linkedPatient['id'] as int : (user['id'] as int? ?? 0);
    final reportDateStr = DateFormat('MMMM d, yyyy - h:mm a').format(DateTime.now());

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context context) {
          return [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('MedTracker', style: pw.TextStyle(fontSize: 26, fontWeight: pw.FontWeight.bold, color: PdfColors.teal900)),
                    pw.Text('Smart Prescription & Medication Adherence Report', style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey700)),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text('Generated:', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
                    pw.Text(reportDateStr, style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 12),
            pw.Divider(color: PdfColors.teal700, thickness: 1.5),
            pw.SizedBox(height: 12),
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: PdfColors.grey100,
                borderRadius: pw.BorderRadius.circular(8),
                border: pw.Border.all(color: PdfColors.grey300),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('Patient Name: $patientName', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
                      pw.SizedBox(height: 4),
                      pw.Text('Email: $patientEmail', style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey800)),
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text('Patient ID: #$patientId', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: PdfColors.teal800)),
                      pw.SizedBox(height: 4),
                      pw.Text(linkedPatient != null ? 'Mode: Caregiver Managed' : 'Mode: Self Managed', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
                    ],
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 16),
            pw.Text('1. Adherence Summary & Weekly Trend', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: PdfColors.teal900)),
            pw.SizedBox(height: 8),
            pw.Row(
              children: [
                pw.Expanded(
                  child: pw.Container(
                    padding: const pw.EdgeInsets.all(10),
                    decoration: pw.BoxDecoration(color: PdfColors.teal50, borderRadius: pw.BorderRadius.circular(6)),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text('Today\'s Compliance Rate', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
                        pw.SizedBox(height: 2),
                        pw.Text('${(complianceRate * 100).round()}%', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: PdfColors.teal800)),
                        pw.Text('$totalTakenToday of $totalDueToday doses taken', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey800)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 10),
            if (weeklyTrend.isNotEmpty)
              pw.TableHelper.fromTextArray(
                headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 10),
                headerDecoration: const pw.BoxDecoration(color: PdfColors.teal800),
                cellAlignment: pw.Alignment.centerLeft,
                headers: ['Date', 'Day', 'Doses Due', 'Doses Taken', 'Compliance'],
                data: weeklyTrend.map((m) {
                  final dt = DateTime.parse(m.date);
                  final dayStr = DateFormat('EEE').format(dt);
                  return [
                    m.date,
                    dayStr,
                    '${m.totalDue}',
                    '${m.totalTaken}',
                    '${(m.rate * 100).round()}%',
                  ];
                }).toList(),
              ),
            pw.SizedBox(height: 16),
            pw.Text('2. Active Prescriptions & Dose Schedules', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: PdfColors.teal900)),
            pw.SizedBox(height: 8),
            if (schedules.isEmpty)
              pw.Text('No active doses scheduled for today.', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700))
            else
              pw.TableHelper.fromTextArray(
                headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 10),
                headerDecoration: const pw.BoxDecoration(color: PdfColors.teal800),
                cellAlignment: pw.Alignment.centerLeft,
                headers: ['Medication', 'Dosage', 'Meal Timing', 'Scheduled Time', 'Status'],
                data: schedules.map((s) {
                  final time24 = (s['scheduled_time'] as String).split(' ').last;
                  final time12 = AppTheme.formatTime12Hour(time24);
                  return [
                    s['medicine_name'] as String,
                    s['dosage'] as String,
                    s['meal_timing'] as String,
                    time12,
                    s['status'] as String,
                  ];
                }).toList(),
              ),
            pw.SizedBox(height: 16),
            pw.Text('3. Medicine Cabinet & Inventory Stock', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: PdfColors.teal900)),
            pw.SizedBox(height: 8),
            if (inventoryItems.isEmpty)
              pw.Text('No inventory items logged.', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700))
            else
              pw.TableHelper.fromTextArray(
                headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 10),
                headerDecoration: const pw.BoxDecoration(color: PdfColors.teal800),
                cellAlignment: pw.Alignment.centerLeft,
                headers: ['Medication', 'Dosage', 'Frequency', 'Tablets Left', 'Stock Status'],
                data: inventoryItems.map((i) {
                  final count = i['current_pill_count'] as int;
                  final threshold = i['low_stock_threshold'] as int;
                  final isLow = count <= threshold;
                  return [
                    i['medicine_name'] as String,
                    i['dosage'] as String,
                    i['frequency'] as String,
                    '$count tablets',
                    isLow ? 'LOW STOCK' : 'IN STOCK',
                  ];
                }).toList(),
              ),
            pw.SizedBox(height: 24),
            pw.Divider(color: PdfColors.grey400),
            pw.Center(
              child: pw.Text(
                'Confidential Medical Document — Generated by MedTracker Smart Prescription System',
                style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
              ),
            ),
          ];
        },
      ),
    );

    return pdf.save();
  }

  static Future<void> exportAndShareReport({
    required Map<String, dynamic> user,
    Map<String, dynamic>? linkedPatient,
    required double complianceRate,
    required int totalDueToday,
    required int totalTakenToday,
    required List<Map<String, dynamic>> schedules,
    required List<Map<String, dynamic>> inventoryItems,
    required List<DailyAdherenceMetric> weeklyTrend,
  }) async {
    final pdfBytes = await buildPdfReport(
      user: user,
      linkedPatient: linkedPatient,
      complianceRate: complianceRate,
      totalDueToday: totalDueToday,
      totalTakenToday: totalTakenToday,
      schedules: schedules,
      inventoryItems: inventoryItems,
      weeklyTrend: weeklyTrend,
    );

    final patientName = linkedPatient != null ? linkedPatient['name'] as String : (user['name'] as String? ?? 'Patient');
    final fileName = 'MedTracker_Report_${patientName.replaceAll(' ', '_')}.pdf';

    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdfBytes,
      name: fileName,
    );
  }
}