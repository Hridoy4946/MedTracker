import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/database_helper.dart';
import '../services/notification_service.dart';

class AppProvider extends ChangeNotifier {
  Map<String, dynamic>? currentUser;
  List<Map<String, dynamic>> todaySchedules = [];
  List<Map<String, dynamic>> inventoryItems = [];
  bool isLoading = false;

  String _hashPassword(String input) => base64Encode(utf8.encode('medtrack:$input'));

  Future<void> restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getInt('logged_in_user_id');
    if (userId != null) {
      final db = await DatabaseHelper.instance.database;
      final rows = await db.query('USERS', where: 'id = ?', whereArgs: [userId]);
      if (rows.isNotEmpty) {
        currentUser = rows.first;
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
  }) async {
    final db = await DatabaseHelper.instance.database;
    try {
      final id = await db.insert('USERS', {
        'name': name.trim(),
        'email': email.trim().toLowerCase(),
        'password_hash': _hashPassword(password),
        'role': role,
        'created_at': DateTime.now().toIso8601String(),
      });
      await DatabaseHelper.instance.seedDemoDataForPatient(id);
      return await login(email: email, password: password);
    } catch (e) {
      return 'Account with this email already exists.';
    }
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
    await DatabaseHelper.instance.seedDemoDataForPatient(currentUser!['id'] as int);
    await refreshAllData();
    notifyListeners();
    return null;
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('logged_in_user_id');
    currentUser = null;
    todaySchedules = [];
    inventoryItems = [];
    notifyListeners();
  }

  Future<void> refreshAllData() async {
    if (currentUser == null) return;
    final db = await DatabaseHelper.instance.database;
    final userId = currentUser!['id'] as int;
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());

    todaySchedules = await db.rawQuery('''
      SELECT s.id, s.medication_id, s.scheduled_time, s.status, s.taken_at,
             m.medicine_name, m.dosage, m.meal_timing
      FROM MEDICATION_SCHEDULES s
      JOIN MEDICATIONS m ON s.medication_id = m.id
      WHERE s.patient_id = ? AND s.scheduled_time LIKE ?
      ORDER BY s.scheduled_time ASC
    ''', [userId, '$today%']);

    inventoryItems = await db.rawQuery('''
      SELECT i.id, i.medication_id, i.current_pill_count, i.low_stock_threshold, i.last_refill_date,
             m.medicine_name, m.dosage, m.frequency
      FROM INVENTORY i
      JOIN MEDICATIONS m ON i.medication_id = m.id
      WHERE i.patient_id = ?
      ORDER BY i.current_pill_count ASC
    ''', [userId]);

    notifyListeners();
  }

  int get totalDueToday => todaySchedules.length;
  int get totalTakenToday => todaySchedules.where((s) => s['status'] == 'Taken').length;
  double get complianceRate => totalDueToday == 0 ? 1.0 : totalTakenToday / totalDueToday;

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
    if (currentUser == null) return;
    final db = await DatabaseHelper.instance.database;
    final patientId = currentUser!['id'] as int;
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());

    int scheduleId = 100;
    await db.transaction((txn) async {
      final rxId = await txn.insert('PRESCRIPTIONS', {
        'patient_id': patientId,
        'image_url': imagePath,
        'scanned_text': rawText,
        'uploaded_at': DateTime.now().toIso8601String(),
      });

      final medId = await txn.insert('MEDICATIONS', {
        'prescription_id': rxId,
        'patient_id': patientId,
        'medicine_name': medicineName,
        'dosage': dosage,
        'frequency': frequency,
        'meal_timing': mealTiming,
        'start_date': today,
        'duration_days': durationDays,
      });

      scheduleId = await txn.insert('MEDICATION_SCHEDULES', {
        'medication_id': medId,
        'patient_id': patientId,
        'scheduled_time': '$today $reminderTime',
        'status': 'Pending',
        'taken_at': null,
      });

      await txn.insert('INVENTORY', {
        'patient_id': patientId,
        'medication_id': medId,
        'current_pill_count': initialPills,
        'low_stock_threshold': 10,
        'last_refill_date': today,
      });
    });

    await NotificationService.instance.scheduleDoseReminder(
      id: scheduleId,
      medicineName: medicineName,
      dosage: dosage,
      timeHHmm: reminderTime,
    );

    await refreshAllData();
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