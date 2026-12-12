import 'package:intl/intl.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

class DailyAdherenceMetric {
  final String date;
  final int totalDue;
  final int totalTaken;
  final double rate;

  DailyAdherenceMetric({
    required this.date,
    required this.totalDue,
    required this.totalTaken,
    required this.rate,
  });
}

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('medtracker.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);
    return await openDatabase(
      path,
      version: 1,
      onConfigure: (db) async => await db.execute('PRAGMA foreign_keys = ON'),
      onCreate: _createDB,
    );
  }

  Future<void> close() async {
    final db = _database;
    if (db != null) {
      await db.close();
      _database = null;
    }
  }

  Future<void> _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE USERS (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        email TEXT UNIQUE NOT NULL,
        password_hash TEXT NOT NULL,
        role TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE CAREGIVER_PATIENTS (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        caregiver_id INTEGER NOT NULL,
        patient_id INTEGER NOT NULL,
        FOREIGN KEY (caregiver_id) REFERENCES USERS (id),
        FOREIGN KEY (patient_id) REFERENCES USERS (id)
      )
    ''');

    await db.execute('''
      CREATE TABLE PRESCRIPTIONS (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        patient_id INTEGER NOT NULL,
        image_url TEXT,
        scanned_text TEXT,
        uploaded_at TEXT NOT NULL,
        FOREIGN KEY (patient_id) REFERENCES USERS (id)
      )
    ''');

    await db.execute('''
      CREATE TABLE MEDICATIONS (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        prescription_id INTEGER,
        patient_id INTEGER NOT NULL,
        medicine_name TEXT NOT NULL,
        dosage TEXT NOT NULL,
        frequency TEXT NOT NULL,
        meal_timing TEXT NOT NULL,
        start_date TEXT NOT NULL,
        duration_days INTEGER NOT NULL,
        FOREIGN KEY (prescription_id) REFERENCES PRESCRIPTIONS (id),
        FOREIGN KEY (patient_id) REFERENCES USERS (id)
      )
    ''');

    await db.execute('''
      CREATE TABLE MEDICATION_SCHEDULES (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        medication_id INTEGER NOT NULL,
        patient_id INTEGER NOT NULL,
        scheduled_time TEXT NOT NULL,
        status TEXT NOT NULL,
        taken_at TEXT,
        FOREIGN KEY (medication_id) REFERENCES MEDICATIONS (id),
        FOREIGN KEY (patient_id) REFERENCES USERS (id)
      )
    ''');

    await db.execute('''
      CREATE TABLE INVENTORY (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        patient_id INTEGER NOT NULL,
        medication_id INTEGER NOT NULL,
        current_pill_count INTEGER NOT NULL,
        low_stock_threshold INTEGER NOT NULL,
        last_refill_date TEXT NOT NULL,
        FOREIGN KEY (patient_id) REFERENCES USERS (id),
        FOREIGN KEY (medication_id) REFERENCES MEDICATIONS (id)
      )
    ''');

    await db.execute('''
      CREATE TABLE ADHERENCE_LOGS (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        patient_id INTEGER NOT NULL,
        date TEXT NOT NULL,
        total_due INTEGER NOT NULL,
        total_taken INTEGER NOT NULL,
        total_skipped INTEGER NOT NULL,
        compliance_rate REAL NOT NULL,
        FOREIGN KEY (patient_id) REFERENCES USERS (id)
      )
    ''');
  }

  Future<Map<String, dynamic>?> getPatientById(int patientId) async {
    final db = await database;
    final rows = await db.query(
      'USERS',
      where: 'id = ? AND role = ?',
      whereArgs: [patientId, 'Patient'],
    );
    return rows.isNotEmpty ? rows.first : null;
  }

  Future<void> linkCaregiverToPatient(int caregiverId, int patientId) async {
    final db = await database;
    await db.delete('CAREGIVER_PATIENTS', where: 'caregiver_id = ?', whereArgs: [caregiverId]);
    await db.insert('CAREGIVER_PATIENTS', {
      'caregiver_id': caregiverId,
      'patient_id': patientId,
    });
  }

  Future<Map<String, dynamic>?> getLinkedPatientForCaregiver(int caregiverId) async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT u.id, u.name, u.email, u.role
      FROM CAREGIVER_PATIENTS cp
      JOIN USERS u ON cp.patient_id = u.id
      WHERE cp.caregiver_id = ?
    ''', [caregiverId]);
    return rows.isNotEmpty ? rows.first : null;
  }

  Future<Map<String, dynamic>?> getLinkedCaregiverForPatient(int patientId) async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT u.id, u.name, u.email, u.role
      FROM CAREGIVER_PATIENTS cp
      JOIN USERS u ON cp.caregiver_id = u.id
      WHERE cp.patient_id = ?
    ''', [patientId]);
    return rows.isNotEmpty ? rows.first : null;
  }

  Future<List<Map<String, dynamic>>> getDailySchedulesForDate(int patientId, String dateYmd) async {
    final db = await database;
    return await db.rawQuery('''
      SELECT s.id, s.medication_id, s.scheduled_time, s.status, s.taken_at,
             m.medicine_name, m.dosage, m.meal_timing
      FROM MEDICATION_SCHEDULES s
      JOIN MEDICATIONS m ON s.medication_id = m.id
      WHERE s.patient_id = ? AND s.scheduled_time LIKE ?
      ORDER BY s.scheduled_time ASC
    ''', [patientId, '$dateYmd%']);
  }

  Future<List<DailyAdherenceMetric>> getWeeklyAdherenceTrend(int patientId) async {
    final db = await database;
    final now = DateTime.now();
    final List<DailyAdherenceMetric> result = [];

    for (int i = 6; i >= 0; i--) {
      final day = now.subtract(Duration(days: i));
      final dateYmd = DateFormat('yyyy-MM-dd').format(day);

      final rows = await db.rawQuery('''
        SELECT status FROM MEDICATION_SCHEDULES
        WHERE patient_id = ? AND scheduled_time LIKE ?
      ''', [patientId, '$dateYmd%']);

      final totalDue = rows.length;
      final totalTaken = rows.where((r) => r['status'] == 'Taken').length;
      final rate = totalDue == 0 ? 0.0 : totalTaken / totalDue;

      result.add(DailyAdherenceMetric(
        date: dateYmd,
        totalDue: totalDue,
        totalTaken: totalTaken,
        rate: rate,
      ));
    }

    return result;
  }

  Future<void> seedDemoDataForPatient(int patientId) async {
    final db = await database;
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());

    final existing = await db.query(
      'MEDICATIONS',
      where: 'patient_id = ?',
      whereArgs: [patientId],
    );
    if (existing.isNotEmpty) return;

    await db.transaction((txn) async {
      final rxId = await txn.insert('PRESCRIPTIONS', {
        'patient_id': patientId,
        'image_url': 'sample_rx',
        'scanned_text': 'Metformin 500mg Twice Daily\nLisinopril 10mg Once Daily\nAtorvastatin 20mg Evening',
        'uploaded_at': DateTime.now().toIso8601String(),
      });

      final med1 = await txn.insert('MEDICATIONS', {
        'prescription_id': rxId,
        'patient_id': patientId,
        'medicine_name': 'Metformin',
        'dosage': '500 mg',
        'frequency': 'Twice Daily',
        'meal_timing': 'After Meal',
        'start_date': today,
        'duration_days': 30,
      });

      final med2 = await txn.insert('MEDICATIONS', {
        'prescription_id': rxId,
        'patient_id': patientId,
        'medicine_name': 'Lisinopril',
        'dosage': '10 mg',
        'frequency': 'Once Daily',
        'meal_timing': 'With Water',
        'start_date': today,
        'duration_days': 30,
      });

      final med3 = await txn.insert('MEDICATIONS', {
        'prescription_id': rxId,
        'patient_id': patientId,
        'medicine_name': 'Atorvastatin',
        'dosage': '20 mg',
        'frequency': 'Once Daily',
        'meal_timing': 'After Meal',
        'start_date': today,
        'duration_days': 30,
      });

      await txn.insert('MEDICATION_SCHEDULES', {
        'medication_id': med1,
        'patient_id': patientId,
        'scheduled_time': '$today 08:00',
        'status': 'Taken',
        'taken_at': '$today 08:05',
      });
      await txn.insert('MEDICATION_SCHEDULES', {
        'medication_id': med2,
        'patient_id': patientId,
        'scheduled_time': '$today 08:30',
        'status': 'Taken',
        'taken_at': '$today 08:32',
      });
      await txn.insert('MEDICATION_SCHEDULES', {
        'medication_id': med3,
        'patient_id': patientId,
        'scheduled_time': '$today 19:30',
        'status': 'Taken',
        'taken_at': '$today 19:35',
      });
      await txn.insert('MEDICATION_SCHEDULES', {
        'medication_id': med1,
        'patient_id': patientId,
        'scheduled_time': '$today 20:00',
        'status': 'Pending',
        'taken_at': null,
      });

      await txn.insert('INVENTORY', {
        'patient_id': patientId,
        'medication_id': med1,
        'current_pill_count': 24,
        'low_stock_threshold': 10,
        'last_refill_date': today,
      });
      await txn.insert('INVENTORY', {
        'patient_id': patientId,
        'medication_id': med3,
        'current_pill_count': 6,
        'low_stock_threshold': 10,
        'last_refill_date': today,
      });
      await txn.insert('INVENTORY', {
        'patient_id': patientId,
        'medication_id': med2,
        'current_pill_count': 18,
        'low_stock_threshold': 10,
        'last_refill_date': today,
      });
    });
  }
}