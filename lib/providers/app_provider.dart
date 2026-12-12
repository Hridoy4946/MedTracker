import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/database_helper.dart';
import '../services/notification_service.dart';
import '../services/ocr_service.dart';
import '../theme/app_theme.dart';

class AppProvider extends ChangeNotifier {
  Map<String, dynamic>? currentUser;
  Map<String, dynamic>? linkedPatient;
  Map<String, dynamic>? linkedCaregiver;
  List<Map<String, dynamic>> todaySchedules = [];
  List<Map<String, dynamic>> selectedDateSchedules = [];
  List<Map<String, dynamic>> inventoryItems = [];
  List<DailyAdherenceMetric> weeklyAdherenceTrend = [];
  Map<int, bool> caregiverAlertPreferences = {};
  DateTime selectedScheduleDate = DateTime.now();
  bool isLoading = false;

  String _hashPassword(String input) => base64Encode(utf8.encode('medtracker:$input'));

  int get activePatientId {
    if (currentUser == null) return 0;
    if (currentUser!['role'] == 'Caregiver' && linkedPatient != null) {
      return linkedPatient!['id'] as int;
    }
    return currentUser!['id'] as int;
  }

  bool getCaregiverAlertEnabled(int patientId) {
    return caregiverAlertPreferences[patientId] ?? true;
  }

  Future<void> setCaregiverAlertEnabled(int patientId, bool enabled) async {
    caregiverAlertPreferences[patientId] = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('caregiver_alert_enabled_$patientId', enabled);
    notifyListeners();
  }

  Future<void> restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getInt('logged_in_user_id');
    if (userId != null) {
      final db = await DatabaseHelper.instance.database;
      final rows = await db.query('USERS', where: 'id = ?', whereArgs: [userId]);
      if (rows.isNotEmpty) {
        currentUser = rows.first;
        if (currentUser!['role'] == 'Caregiver') {
          linkedPatient = await DatabaseHelper.instance.getLinkedPatientForCaregiver(userId);
        } else {
          linkedPatient = null;
        }
        await refreshAllData();
      }
    }
    notifyListeners();
  }

  Future<String?> register({
    required String name,
    required String email,
    required String password,
    required String role,
    int? patientIdToLink,
  }) async {
    final db = await DatabaseHelper.instance.database;

    if (role == 'Caregiver' && patientIdToLink != null) {
      final patient = await DatabaseHelper.instance.getPatientById(patientIdToLink);
      if (patient == null) {
        return 'Patient ID #$patientIdToLink not found. Please verify the Patient ID with your patient.';
      }
    }

    try {
      final id = await db.insert('USERS', {
        'name': name.trim(),
        'email': email.trim().toLowerCase(),
        'password_hash': _hashPassword(password),
        'role': role,
        'created_at': DateTime.now().toIso8601String(),
      });

      if (role == 'Caregiver' && patientIdToLink != null) {
        await DatabaseHelper.instance.linkCaregiverToPatient(id, patientIdToLink);
      }
    } catch (e) {
      return 'Account with this email already exists.';
    }

    return await login(email: email, password: password);
  }

  Future<String?> login({required String email, required String password}) async {
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(
      'USERS',
      where: 'email = ? AND password_hash = ?',
      whereArgs: [email.trim().toLowerCase(), _hashPassword(password)],
    );
    if (rows.isEmpty) {
      return 'Invalid email or password.';
    }
    currentUser = rows.first;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('logged_in_user_id', currentUser!['id'] as int);

    if (currentUser!['role'] == 'Caregiver') {
      linkedPatient = await DatabaseHelper.instance.getLinkedPatientForCaregiver(currentUser!['id'] as int);
    } else {
      linkedPatient = null;
    }

    await refreshAllData();
    notifyListeners();
    return null;
  }

  Future<String?> linkPatientToCaregiver(int patientId) async {
    if (currentUser == null || currentUser!['role'] != 'Caregiver') {
      return 'Only caregiver accounts can link to a patient.';
    }
    final patient = await DatabaseHelper.instance.getPatientById(patientId);
    if (patient == null) {
      return 'Patient ID #$patientId not found. Verify the Patient ID with your patient.';
    }
    final caregiverId = currentUser!['id'] as int;
    await DatabaseHelper.instance.linkCaregiverToPatient(caregiverId, patientId);
    linkedPatient = patient;
    await refreshAllData();
    notifyListeners();
    return null;
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('logged_in_user_id');
    try {
      await NotificationService.instance.cancelAllNotifications();
    } catch (_) {}
    currentUser = null;
    linkedPatient = null;
    linkedCaregiver = null;
    todaySchedules = [];
    selectedDateSchedules = [];
    inventoryItems = [];
    weeklyAdherenceTrend = [];
    caregiverAlertPreferences.clear();
    notifyListeners();
  }

  Future<void> setSelectedScheduleDate(DateTime date) async {
    selectedScheduleDate = date;
    await _loadSelectedDateSchedules();
    notifyListeners();
  }

  Future<void> _loadSelectedDateSchedules() async {
    if (currentUser == null) return;
    final targetPatientId = activePatientId;
    final dateYmd = DateFormat('yyyy-MM-dd').format(selectedScheduleDate);
    selectedDateSchedules = await DatabaseHelper.instance.getDailySchedulesForDate(targetPatientId, dateYmd);
  }

  Future<void> refreshAllData() async {
    if (currentUser == null) return;
    final db = await DatabaseHelper.instance.database;
    final targetPatientId = activePatientId;
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());

    final prefs = await SharedPreferences.getInstance();
    final savedAlertPref = prefs.getBool('caregiver_alert_enabled_$targetPatientId');
    if (savedAlertPref != null) {
      caregiverAlertPreferences[targetPatientId] = savedAlertPref;
    }

    linkedCaregiver = await DatabaseHelper.instance.getLinkedCaregiverForPatient(targetPatientId);

    todaySchedules = await db.rawQuery('''
      SELECT s.id, s.medication_id, s.scheduled_time, s.status, s.taken_at,
             m.medicine_name, m.dosage, m.meal_timing
      FROM MEDICATION_SCHEDULES s
      JOIN MEDICATIONS m ON s.medication_id = m.id
      WHERE s.patient_id = ? AND s.scheduled_time LIKE ?
      ORDER BY s.scheduled_time ASC
    ''', [targetPatientId, '$today%']);

    await _loadSelectedDateSchedules();

    inventoryItems = await db.rawQuery('''
      SELECT i.id, i.medication_id, i.current_pill_count, i.low_stock_threshold, i.last_refill_date,
             m.medicine_name, m.dosage, m.frequency
      FROM INVENTORY i
      JOIN MEDICATIONS m ON i.medication_id = m.id
      WHERE i.patient_id = ?
      ORDER BY i.current_pill_count ASC
    ''', [targetPatientId]);

    weeklyAdherenceTrend = await DatabaseHelper.instance.getWeeklyAdherenceTrend(targetPatientId);

    notifyListeners();
  }

  int get totalDueToday => todaySchedules.length;
  int get totalTakenToday => todaySchedules.where((s) => s['status'] == 'Taken').length;
  double get complianceRate => totalDueToday == 0 ? 0.0 : totalTakenToday / totalDueToday;

  Future<void> markDoseStatus(int scheduleId, int medicationId, String newStatus) async {
    final db = await DatabaseHelper.instance.database;
    final nowStr = DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now());

    await db.transaction((txn) async {
      final current = await txn.query('MEDICATION_SCHEDULES', where: 'id = ?', whereArgs: [scheduleId]);
      final wasTaken = current.isNotEmpty && current.first['status'] == 'Taken';

      await txn.update(
        'MEDICATION_SCHEDULES',
        {'status': newStatus, 'taken_at': newStatus == 'Taken' ? nowStr : null},
        where: 'id = ?',
        whereArgs: [scheduleId],
      );

      if (newStatus == 'Taken' && !wasTaken) {
        await txn.rawUpdate('''
          UPDATE INVENTORY
          SET current_pill_count = MAX(0, current_pill_count - 1)
          WHERE medication_id = ?
        ''', [medicationId]);
        try {
          await NotificationService.instance.cancelNotification(scheduleId);
        } catch (_) {}
      } else if (newStatus == 'Pending' && wasTaken) {
        await txn.rawUpdate('''
          UPDATE INVENTORY
          SET current_pill_count = current_pill_count + 1
          WHERE medication_id = ?
        ''', [medicationId]);

        if (current.isNotEmpty) {
          final schedTime = current.first['scheduled_time'] as String;
          final timePart = schedTime.split(' ').last;
          final medRows = await txn.query('MEDICATIONS', where: 'id = ?', whereArgs: [medicationId]);
          if (medRows.isNotEmpty) {
            final medName = medRows.first['medicine_name'] as String;
            final dosage = medRows.first['dosage'] as String;
            try {
              await NotificationService.instance.scheduleDoseReminder(
                id: scheduleId,
                medicineName: medName,
                dosage: dosage,
                timeHHmm: timePart,
              );
            } catch (_) {}
          }
        }
      }
    });

    await refreshAllData();
  }

  Future<void> addScannedMedication({
    required String imagePath,
    required String rawText,
    required String medicineName,
    required String dosage,
    required String frequency,
    required String mealTiming,
    required String reminderTime,
    required int durationDays,
    required int initialPills,
  }) async {
    await addScannedMedications(
      imagePath: imagePath,
      rawText: rawText,
      items: [
        ParsedMedicationItem(
          medicineName: medicineName,
          dosage: dosage,
          frequency: frequency,
          mealTiming: mealTiming,
          durationDays: durationDays,
          initialPills: initialPills,
          reminderTime: reminderTime,
        ),
      ],
    );
  }

  Future<void> addScannedMedications({
    required String imagePath,
    required String rawText,
    required List<ParsedMedicationItem> items,
  }) async {
    if (currentUser == null || items.isEmpty) return;
    final db = await DatabaseHelper.instance.database;
    final patientId = activePatientId;
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final pendingReminders = <({int id, String medicineName, String dosage, String time})>[];

    await db.transaction((txn) async {
      final rxId = await txn.insert('PRESCRIPTIONS', {
        'patient_id': patientId,
        'image_url': imagePath,
        'scanned_text': rawText,
        'uploaded_at': DateTime.now().toIso8601String(),
      });

      for (final item in items) {
        final normalizedName = item.medicineName.trim();
        if (normalizedName.isEmpty) continue;

        final normalizedDosage = item.dosage.trim().isEmpty ? 'As prescribed' : item.dosage.trim();
        final normalizedFreq = item.frequency.trim().isEmpty ? 'Once Daily' : item.frequency.trim();
        final normalizedMeal = item.mealTiming.trim().isEmpty ? 'After Meal' : item.mealTiming.trim();

        final medId = await txn.insert('MEDICATIONS', {
          'prescription_id': rxId,
          'patient_id': patientId,
          'medicine_name': normalizedName,
          'dosage': normalizedDosage,
          'frequency': normalizedFreq,
          'meal_timing': normalizedMeal,
          'start_date': today,
          'duration_days': item.durationDays,
        });

        final times = _generateReminderTimes(normalizedFreq, item.reminderTime);
        for (final time in times) {
          final scheduleId = await txn.insert('MEDICATION_SCHEDULES', {
            'medication_id': medId,
            'patient_id': patientId,
            'scheduled_time': '$today $time',
            'status': 'Pending',
            'taken_at': null,
          });

          pendingReminders.add((
            id: scheduleId,
            medicineName: normalizedName,
            dosage: normalizedDosage,
            time: time,
          ));
        }

        await txn.insert('INVENTORY', {
          'patient_id': patientId,
          'medication_id': medId,
          'current_pill_count': item.initialPills,
          'low_stock_threshold': 10,
          'last_refill_date': today,
        });
      }
    });

    for (final reminder in pendingReminders) {
      try {
        await NotificationService.instance.scheduleDoseReminder(
          id: reminder.id,
          medicineName: reminder.medicineName,
          dosage: reminder.dosage,
          timeHHmm: reminder.time,
        );
      } catch (_) {
        // Ignore notification exceptions in headless/test environments
      }
    }

    await refreshAllData();
  }

  List<String> _generateReminderTimes(String frequency, String primaryTime) {
    final normalizedPrimary = AppTheme.normalizeTimeTo24Hour(primaryTime);
    final upper = frequency.toUpperCase();

    if (upper.contains('FOUR') || upper.contains('QID')) {
      final evening = (normalizedPrimary == '08:00' ||
              normalizedPrimary == '12:00' ||
              normalizedPrimary == '16:00')
          ? '20:00'
          : normalizedPrimary;
      return ['08:00', '12:00', '16:00', evening];
    } else if (upper.contains('THREE') || upper.contains('TDS') || upper.contains('TID')) {
      final evening = (normalizedPrimary == '08:00' || normalizedPrimary == '14:00')
          ? '20:00'
          : normalizedPrimary;
      return ['08:00', '14:00', evening];
    } else if (upper.contains('TWICE') || upper.contains('BD') || upper.contains('BID')) {
      final evening = normalizedPrimary == '08:00' ? '20:00' : normalizedPrimary;
      return ['08:00', evening];
    }
    return [normalizedPrimary];
  }

  Future<void> refillMedication(int inventoryId, int addedPills) async {
    final db = await DatabaseHelper.instance.database;
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    await db.rawUpdate('''
      UPDATE INVENTORY
      SET current_pill_count = current_pill_count + ?, last_refill_date = ?
      WHERE id = ?
    ''', [addedPills, today, inventoryId]);
    await refreshAllData();
  }
}