import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path_provider/path_provider.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:file_selector/file_selector.dart';
import 'services/grade_calculator.dart';

enum GradeOperationResult {
  success,
  alreadyExists,
  ambiguousDuplicates,
  invalidGrade,
  subjectNotFound,
  notFound,
  error,
}

// ---------- CLASSI ----------

class Subject {
  final int? id;
  final String subjectName;
  final double? objective;
  final int cfu;
  final String status;
  final int? examDate; // YYYYMMDD

  Subject({
    this.id,
    required this.subjectName,
    this.objective,
    this.cfu = 6,
    this.status = 'planned',
    this.examDate,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'subject': DatabaseHelper.normalizeSubjectName(subjectName),
      'objective': objective,
      'cfu': cfu,
      'status': status,
      'exam_date': examDate,
    };
  }

  factory Subject.fromMap(Map<String, dynamic> map) {
    return Subject(
      id: map['id'] as int?,
      subjectName: map['subject'] as String,
      objective: map['objective'] as double?,
      cfu: (map['cfu'] as int?) ?? 6,
      status: (map['status'] as String?) ?? 'planned',
      examDate: map['exam_date'] as int?,
    );
  }

  @override
  String toString() {
    return 'Subject{id: $id, subjectName: $subjectName, objective: $objective, cfu: $cfu, status: $status, examDate: $examDate}';
  }
}

class Grade {
  final int? id;
  final String subjectName;
  final double grade;
  final int date;
  final double weight;
  final String type;
  final String? note;
  final bool? _isIdoneita;

  Grade({
    this.id,
    required this.subjectName,
    required this.grade,
    required this.date,
    required this.weight,
    required this.type,
    this.note,
    bool? isIdoneita,
  }) : _isIdoneita = isIdoneita;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'subject_name': subjectName,
      'grade': grade,
      'date': date,
      'weight': weight,
      'type': type,
      'note': note,
      'is_idoneita': isIdoneita ? 1 : 0,
    };
  }

  factory Grade.fromMap(Map<String, dynamic> map) {
    final bool hasCol =
        map.containsKey('is_idoneita') && map['is_idoneita'] != null;
    final rawIdoneita = map['is_idoneita'];
    final bool? isIdoneitaCol =
        hasCol ? (rawIdoneita == 1 || rawIdoneita == true) : null;
    return Grade(
      id: map['id'] as int?,
      subjectName: map['subject_name'] as String,
      grade: map['grade'] as double,
      date: map['date'] as int,
      weight: map['weight'] as double,
      type: map['type'] as String,
      note: map['note'] as String?,
      isIdoneita: isIdoneitaCol,
    );
  }

  DateTime get dateTime {
    final dateStr = date.toString();
    if (dateStr.length == 8) {
      try {
        return DateTime.parse(
            '${dateStr.substring(0, 4)}-${dateStr.substring(4, 6)}-${dateStr.substring(6, 8)}');
      } catch (e) {
        return DateTime(1970);
      }
    }
    return DateTime(1970);
  }

  /// Indica se il voto è una semplice Idoneità / Approvato (senza voto numerico).
  /// Quando [_isIdoneita] è valorizzato (es. da colonna SQLite `is_idoneita`), è autorevole.
  /// Solo per oggetti legacy in memoria privi del flag applica un fallback testuale prudente.
  bool get isIdoneita {
    if (_isIdoneita != null) return _isIdoneita;
    final lowerNote = note?.toLowerCase().trim() ?? '';
    if (lowerNote.isEmpty) return false;
    if (lowerNote.contains('non idone') ||
        lowerNote.contains('non conseguit') ||
        lowerNote.contains('non approvato')) {
      return false;
    }
    return lowerNote.contains('idoneit') ||
        lowerNote.contains('idoneita') ||
        lowerNote == 'approvato';
  }

  /// Indica se il voto è "30 e Lode" — la nota è salvata come '30L' o '30L - ...'
  /// oppure (legacy) contiene 'lode'
  bool get isLode {
    if (grade < 30) return false;
    final lowerNote = note?.toLowerCase() ?? '';
    return lowerNote.contains('30l') || lowerNote.contains('lode');
  }

  @override
  String toString() {
    return 'Grade{id: $id, subjectName: $subjectName, grade: $grade, date: $date, weight: $weight, type: $type}';
  }
}

class Period {
  final String name;
  final int? startDate;
  final int? endDate;

  Period({required this.name, this.startDate, this.endDate});

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'start_date': startDate ?? 'N/A',
      'end_date': endDate ?? 'N/A',
    };
  }

  factory Period.fromMap(Map<String, dynamic> map) {
    int? parseDate(dynamic value) {
      if (value is int) return value;
      if (value is String && value != 'N/A') {
        return int.tryParse(value);
      }
      return null;
    }

    return Period(
      name: map['name'] as String,
      startDate: parseDate(map['start_date']),
      endDate: parseDate(map['end_date']),
    );
  }
  @override
  String toString() {
    return 'Period{name: $name, startDate: $startDate, endDate: $endDate}';
  }
}

class Lesson {
  final int? id;
  final String subjectName;
  final int dayOfWeek;
  final String startTime;
  final String endTime;
  final String? room;
  final String? teacher;

  Lesson({
    this.id,
    required this.subjectName,
    required this.dayOfWeek,
    required this.startTime,
    required this.endTime,
    this.room,
    this.teacher,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'subject_name': subjectName,
      'day_of_week': dayOfWeek,
      'start_time': startTime,
      'end_time': endTime,
      'room': room,
      'teacher': teacher,
    };
  }

  factory Lesson.fromMap(Map<String, dynamic> map) {
    return Lesson(
      id: map['id'] as int?,
      subjectName: map['subject_name'] as String,
      dayOfWeek: map['day_of_week'] as int,
      startTime: map['start_time'] as String,
      endTime: map['end_time'] as String,
      room: map['room'] as String?,
      teacher: map['teacher'] as String?,
    );
  }

  @override
  String toString() {
    return 'Lesson{id: $id, subjectName: $subjectName, dayOfWeek: $dayOfWeek, startTime: $startTime, endTime: $endTime, room: $room, teacher: $teacher}';
  }
}

class CalendarEvent {
  final int? id;
  final String title;
  final String description;
  final DateTime date;
  final String type;
  final String? subject;

  CalendarEvent({
    this.id,
    required this.title,
    this.description = '',
    required this.date,
    required this.type,
    this.subject,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'date': DateFormat('yyyyMMdd').format(date),
      'type': type,
      'subject': subject,
    };
  }

  factory CalendarEvent.fromMap(Map<String, dynamic> map) {
    final dateInt = map['date'] as int;
    final year = dateInt ~/ 10000;
    final month = (dateInt ~/ 100) % 100;
    final day = dateInt % 100;
    return CalendarEvent(
      id: map['id'] as int?,
      title: map['title'] as String,
      description: map['description'] as String,
      date: DateTime.utc(year, month, day),
      type: map['type'] as String,
      subject: map['subject'] as String?,
    );
  }

  @override
  String toString() {
    return 'CalendarEvent{id: $id, title: $title, date: $date, type: $type, subject: $subject}';
  }
}

// ---------- DATABASE HELPER ----------

class DatabaseHelper {
  static final DatabaseHelper _instance = DatabaseHelper._internal();
  factory DatabaseHelper() => _instance;
  DatabaseHelper._internal();

  static Database? _schoolDatabase;
  static Database? _universityDatabase;

  static const String _schoolDbName = "grades_school.sqlite3";
  static const String _universityDbName = "grades_university.sqlite3";
  static const String _legacyDbName = "grades.sqlite3";
  static const String legacyMigrationPrefKey = 'legacy_db_migrated_v1';
  static const int currentSchemaVersion = 8;

  static String normalizeSubjectName(String name) => name.trim().toUpperCase();

  @visibleForTesting
  static Future<Directory> Function()? documentsDirectoryProvider;

  @visibleForTesting
  static Future<SharedPreferences> Function()? sharedPreferencesProvider;

  Future<Directory> _getDocumentsDirectory() {
    final provider = documentsDirectoryProvider;
    if (provider != null) {
      return provider();
    }
    return getApplicationDocumentsDirectory();
  }

  Future<SharedPreferences> _getSharedPreferences() {
    final provider = sharedPreferencesProvider;
    if (provider != null) {
      return provider();
    }
    return SharedPreferences.getInstance();
  }

  /// Restituisce la connessione database attiva in base alla modalità selezionata (Scuola o Università).
  Future<Database> get database async {
    final prefs = await _getSharedPreferences();
    final modeStr = prefs.getString('education_mode') ?? 'school';
    final isUni = modeStr == 'university';

    if (isUni) {
      if (_universityDatabase != null && _universityDatabase!.isOpen) {
        return _universityDatabase!;
      }
      _universityDatabase = await _initDatabaseForName(_universityDbName);
      return _universityDatabase!;
    } else {
      if (_schoolDatabase != null && _schoolDatabase!.isOpen) {
        return _schoolDatabase!;
      }
      _schoolDatabase = await _initDatabaseForName(_schoolDbName);
      return _schoolDatabase!;
    }
  }

  Future<void> resetConnections() async {
    if (_schoolDatabase != null && _schoolDatabase!.isOpen) {
      await _schoolDatabase!.close();
      _schoolDatabase = null;
    }
    if (_universityDatabase != null && _universityDatabase!.isOpen) {
      await _universityDatabase!.close();
      _universityDatabase = null;
    }
  }

  /// Migra in sicurezza il vecchio database `grades.sqlite3` verso `grades_school.sqlite3`
  /// una sola volta, senza mai duplicarlo in `grades_university.sqlite3`.
  @visibleForTesting
  static Future<bool> migrateLegacyDatabaseIfNeeded(
    Directory documentsDirectory,
    String targetDbName, {
    SharedPreferences? prefs,
  }) async {
    // Il database legacy appartiene esclusivamente alla modalità scuola.
    if (targetDbName != _schoolDbName) {
      return false;
    }

    if (prefs?.getBool(legacyMigrationPrefKey) == true) {
      return false;
    }

    final targetPath = join(documentsDirectory.path, _schoolDbName);
    final legacyPath = join(documentsDirectory.path, _legacyDbName);
    final migratingPath = '$targetPath.migrating';

    final targetFile = File(targetPath);
    final legacyFile = File(legacyPath);

    // Ripulisci eventuali file temporanei lasciati da una migrazione interrotta.
    for (final stalePath in [
      migratingPath,
      '$migratingPath-wal',
      '$migratingPath-shm'
    ]) {
      final staleFile = File(stalePath);
      if (await staleFile.exists()) {
        await staleFile.delete();
      }
    }

    // Se il database scuola esiste già, non sovrascriverlo mai.
    if (await targetFile.exists()) {
      if (await legacyFile.exists()) {
        final backupLegacyPath = '$legacyPath.bak';
        if (!await File(backupLegacyPath).exists()) {
          await legacyFile.rename(backupLegacyPath);
        }
      }
      await prefs?.setBool(legacyMigrationPrefKey, true);
      return false;
    }

    if (!await legacyFile.exists()) {
      return false;
    }

    final legacyWal = File('$legacyPath-wal');
    final legacyShm = File('$legacyPath-shm');

    try {
      await legacyFile.copy(migratingPath);
      if (await legacyWal.exists()) {
        await legacyWal.copy('$migratingPath-wal');
      }
      if (await legacyShm.exists()) {
        await legacyShm.copy('$migratingPath-shm');
      }

      final migratingFile = File(migratingPath);
      final legacyLength = await legacyFile.length();
      if (!await migratingFile.exists() ||
          (legacyLength > 0 && await migratingFile.length() != legacyLength)) {
        throw StateError(
            'Verifica della copia legacy fallita per $migratingPath');
      }

      await migratingFile.rename(targetPath);
      if (await File('$migratingPath-wal').exists()) {
        await File('$migratingPath-wal').rename('$targetPath-wal');
      }
      if (await File('$migratingPath-shm').exists()) {
        await File('$migratingPath-shm').rename('$targetPath-shm');
      }

      final backupLegacyPath = '$legacyPath.bak';
      if (await File(backupLegacyPath).exists()) {
        await File(backupLegacyPath).delete();
      }
      await legacyFile.rename(backupLegacyPath);
      if (await legacyWal.exists()) {
        await legacyWal.delete();
      }
      if (await legacyShm.exists()) {
        await legacyShm.delete();
      }

      await prefs?.setBool(legacyMigrationPrefKey, true);
      return true;
    } catch (e) {
      for (final tempPath in [
        migratingPath,
        '$migratingPath-wal',
        '$migratingPath-shm'
      ]) {
        final tempFile = File(tempPath);
        if (await tempFile.exists()) {
          try {
            await tempFile.delete();
          } catch (_) {}
        }
      }
      rethrow;
    }
  }

  Future<Database> _initDatabaseForName(String dbName) async {
    final documentsDirectory = await _getDocumentsDirectory();
    final prefs = await _getSharedPreferences();
    final path = join(documentsDirectory.path, dbName);

    await migrateLegacyDatabaseIfNeeded(
      documentsDirectory,
      dbName,
      prefs: prefs,
    );

    final db = await openDatabase(
      path,
      version: currentSchemaVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
    await verifySchema(db);
    await _ensureModeMetadata(db, dbName);
    if (dbName == _universityDbName) {
      await ensureUniversityUniqueGradeIndex(db);
    }
    return db;
  }

  /// Crea il vincolo di unicità su `grades(subject_name)` nel database universitario
  /// solo quando non esistono già duplicati legacy (dopo normalizzazione `UPPER(TRIM(subject_name))`).
  Future<bool> ensureUniversityUniqueGradeIndex(DatabaseExecutor db) async {
    try {
      final duplicates = await db.rawQuery('''
        SELECT UPPER(TRIM(subject_name)) AS norm_name
        FROM grades
        GROUP BY UPPER(TRIM(subject_name))
        HAVING COUNT(*) > 1
        LIMIT 1
      ''');
      if (duplicates.isNotEmpty) {
        return false;
      }
      await db.execute('''
        UPDATE grades
        SET subject_name = UPPER(TRIM(subject_name))
        WHERE subject_name != UPPER(TRIM(subject_name))
      ''');
      await db.execute(
        'CREATE UNIQUE INDEX IF NOT EXISTS idx_grades_uni_subject_unique ON grades(subject_name)',
      );
      final subjectDupes = await db.rawQuery('''
        SELECT UPPER(TRIM(subject)) AS norm_subj
        FROM subject_list
        GROUP BY UPPER(TRIM(subject))
        HAVING COUNT(*) > 1
        LIMIT 1
      ''');
      if (subjectDupes.isEmpty) {
        await db.execute('''
          UPDATE subject_list
          SET subject = UPPER(TRIM(subject))
          WHERE subject != UPPER(TRIM(subject))
        ''');
        await db.execute(
          'CREATE UNIQUE INDEX IF NOT EXISTS idx_subject_list_norm_unique ON subject_list(UPPER(TRIM(subject)))',
        );
      }
      return true;
    } catch (e) {
      print('Avviso in ensureUniversityUniqueGradeIndex: $e');
      return false;
    }
  }

  Future<void> _ensureModeMetadata(DatabaseExecutor db, String dbName) async {
    final modeValue = dbName == _universityDbName ? 'university' : 'school';
    await db.insert(
      'app_metadata',
      {'key': 'education_mode', 'value': modeValue},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<Set<String>> _getColumnNames(
      DatabaseExecutor db, String tableName) async {
    final info = await db.rawQuery('PRAGMA table_info($tableName)');
    return info
        .map((c) => c['name']?.toString().toLowerCase())
        .whereType<String>()
        .toSet();
  }

  Future<void> _migrateV1ToV2(DatabaseExecutor db) async {
    final gradesColumns = await _getColumnNames(db, 'grades');
    if (!gradesColumns.contains('note')) {
      await db.execute('ALTER TABLE grades ADD COLUMN note TEXT');
    }
  }

  Future<void> _migrateV2ToV3(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS timetable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        subject_name TEXT NOT NULL,
        day_of_week INTEGER NOT NULL,
        start_time TEXT NOT NULL,
        end_time TEXT NOT NULL,
        room TEXT,
        teacher TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS calendar_events (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        description TEXT,
        date INTEGER NOT NULL,
        type TEXT NOT NULL,
        subject TEXT
      )
    ''');
    await db.execute('''
      INSERT OR IGNORE INTO periods (name, start_date, end_date)
      VALUES
      ('first_period', NULL, NULL),
      ('second_period', NULL, NULL)
    ''');
  }

  Future<void> _migrateV3ToV4(DatabaseExecutor db) async {
    final subjectColumns = await _getColumnNames(db, 'subject_list');
    if (!subjectColumns.contains('cfu')) {
      await db
          .execute('ALTER TABLE subject_list ADD COLUMN cfu INTEGER DEFAULT 6');
    }
    if (!subjectColumns.contains('status')) {
      await db.execute(
          "ALTER TABLE subject_list ADD COLUMN status TEXT DEFAULT 'planned'");
    }
    if (!subjectColumns.contains('exam_date')) {
      await db.execute('ALTER TABLE subject_list ADD COLUMN exam_date INTEGER');
    }
  }

  Future<void> _migrateV4ToV5(DatabaseExecutor db) async {
    await _migrateV1ToV2(db);
    await _migrateV2ToV3(db);
    await _migrateV3ToV4(db);
  }

  Future<void> _migrateV5ToV6(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_metadata (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
  }

  Future<void> _migrateV6ToV7(DatabaseExecutor db) async {
    final gradeCols = await db.rawQuery('PRAGMA table_info(grades)');
    final hasIsIdoneita = gradeCols.any((col) => col['name'] == 'is_idoneita');
    if (!hasIsIdoneita) {
      await db.execute(
        'ALTER TABLE grades ADD COLUMN is_idoneita INTEGER NOT NULL DEFAULT 0',
      );
      await db.execute('''
        UPDATE grades
        SET is_idoneita = 1
        WHERE (
          LOWER(COALESCE(note, '')) LIKE '%idoneit%'
          AND LOWER(COALESCE(note, '')) NOT LIKE '%non idone%'
        )
        OR LOWER(TRIM(COALESCE(note, ''))) = 'approvato'
      ''');
    }
  }

  Future<void> _migrateV7ToV8(DatabaseExecutor db) async {
    final gradeCols = await db.rawQuery('PRAGMA table_info(grades)');
    final hasIsIdoneita = gradeCols.any((col) => col['name'] == 'is_idoneita');
    if (hasIsIdoneita) {
      // Corregge eventuali record classificati erroneamente dalla vecchia migrazione V6->V7
      await db.execute('''
        UPDATE grades
        SET is_idoneita = 0
        WHERE is_idoneita = 1
          AND (
            LOWER(COALESCE(note, '')) LIKE '%non approvato%'
            OR LOWER(COALESCE(note, '')) LIKE '%non idone%'
            OR LOWER(COALESCE(note, '')) LIKE '%non conseguit%'
          )
      ''');
    }

    // Normalizza nomi insegnamento se non ci sono collisioni su UPPER(TRIM(subject_name))
    final duplicates = await db.rawQuery('''
      SELECT UPPER(TRIM(subject_name)) AS norm_name
      FROM grades
      GROUP BY UPPER(TRIM(subject_name))
      HAVING COUNT(*) > 1
      LIMIT 1
    ''');
    if (duplicates.isEmpty) {
      await db.execute('''
        UPDATE grades
        SET subject_name = UPPER(TRIM(subject_name))
        WHERE subject_name != UPPER(TRIM(subject_name))
      ''');
    }
  }

  /// Verifica che tutte le tabelle e colonne richieste dallo schema corrente siano presenti
  /// e che l'integrità del database SQLite sia valida.
  @visibleForTesting
  static Future<void> verifySchema(DatabaseExecutor db) async {
    const requiredTables = <String>[
      'subject_list',
      'grades',
      'settings',
      'periods',
      'timetable',
      'calendar_events',
      'app_metadata',
    ];

    final tableRows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    );
    final existingTables = tableRows
        .map((r) => r['name']?.toString().toLowerCase())
        .whereType<String>()
        .toSet();

    for (final table in requiredTables) {
      if (!existingTables.contains(table)) {
        throw StateError('Verifica schema fallita: tabella mancante "$table".');
      }
    }

    const requiredColumns = <String, List<String>>{
      'subject_list': [
        'id',
        'subject',
        'objective',
        'cfu',
        'status',
        'exam_date'
      ],
      'grades': [
        'id',
        'subject_name',
        'grade',
        'date',
        'weight',
        'type',
        'note',
        'is_idoneita'
      ],
      'settings': ['id', 'primary_colour'],
      'periods': ['name', 'start_date', 'end_date'],
      'timetable': [
        'id',
        'subject_name',
        'day_of_week',
        'start_time',
        'end_time',
        'room',
        'teacher'
      ],
      'calendar_events': [
        'id',
        'title',
        'description',
        'date',
        'type',
        'subject'
      ],
      'app_metadata': ['key', 'value'],
    };

    for (final entry in requiredColumns.entries) {
      final info = await db.rawQuery('PRAGMA table_info(${entry.key})');
      final cols = info
          .map((c) => c['name']?.toString().toLowerCase())
          .whereType<String>()
          .toSet();
      for (final col in entry.value) {
        if (!cols.contains(col)) {
          throw StateError(
              'Verifica schema fallita: colonna mancante "${entry.key}.$col".');
        }
      }
    }

    final integrityRows = await db.rawQuery('PRAGMA integrity_check');
    final integrityStatus = integrityRows.isNotEmpty
        ? integrityRows.first.values.first?.toString().toLowerCase()
        : null;
    if (integrityStatus != 'ok') {
      throw StateError('Verifica integrità SQLite fallita: $integrityStatus');
    }
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS subject_list (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        subject TEXT UNIQUE,
        objective REAL,
        cfu INTEGER DEFAULT 6,
        status TEXT DEFAULT 'planned',
        exam_date INTEGER
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS grades (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        subject_name TEXT,
        grade REAL,
        date INTEGER,
        weight REAL,
        type TEXT,
        note TEXT,
        is_idoneita INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS settings (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        primary_colour TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS periods (
        name TEXT PRIMARY KEY,
        start_date INTEGER,
        end_date INTEGER
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS timetable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        subject_name TEXT NOT NULL,
        day_of_week INTEGER NOT NULL,
        start_time TEXT NOT NULL,
        end_time TEXT NOT NULL,
        room TEXT,
        teacher TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS calendar_events (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        description TEXT,
        date INTEGER NOT NULL,
        type TEXT NOT NULL,
        subject TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_metadata (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
    await db.execute('''
      INSERT OR IGNORE INTO periods (name, start_date, end_date)
      VALUES
      ('first_period', NULL, NULL),
      ('second_period', NULL, NULL)
    ''');
    // Gestisce eventuali database importati con user_version == 0 ma tabelle preesistenti.
    await _migrateV4ToV5(db);
    await _migrateV5ToV6(db);
    await _migrateV6ToV7(db);
    await _migrateV7ToV8(db);
    await verifySchema(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await _migrateV1ToV2(db);
    }
    if (oldVersion < 3) {
      await _migrateV2ToV3(db);
    }
    if (oldVersion < 4) {
      await _migrateV3ToV4(db);
    }
    if (oldVersion < 5) {
      await _migrateV4ToV5(db);
    }
    if (oldVersion < 6) {
      await _migrateV5ToV6(db);
    }
    if (oldVersion < 7) {
      await _migrateV6ToV7(db);
    }
    if (oldVersion < 8) {
      await _migrateV7ToV8(db);
    }
    await verifySchema(db);
  }

  // ---------- GET FUNCTIONS ----------

  Future<String> getDatabasePath({String? specificDbName}) async {
    final documentsDirectory = await _getDocumentsDirectory();
    if (specificDbName != null) {
      return join(documentsDirectory.path, specificDbName);
    }
    final prefs = await _getSharedPreferences();
    final modeStr = prefs.getString('education_mode') ?? 'school';
    final isUni = modeStr == 'university';
    final dbName = isUni ? _universityDbName : _schoolDbName;
    return join(documentsDirectory.path, dbName);
  }

  /// Esporta il database attivo in un percorso specifico dopo aver eseguito e verificato il checkpoint WAL
  /// e l'integrità del file esportato.
  Future<void> exportDatabaseToFile(String destinationPath) async {
    final db = await database;
    final checkpointRows = await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
    if (checkpointRows.isNotEmpty) {
      final busy = checkpointRows.first['busy'];
      if (busy is int && busy != 0) {
        throw StateError(
            'Impossibile completare il checkpoint WAL prima del backup.');
      }
    }

    final String dbPath = await getDatabasePath();
    final File dbFile = File(dbPath);
    if (!await dbFile.exists()) {
      throw FileSystemException('File del database non trovato', dbPath);
    }

    final destFile = File(destinationPath);
    if (await destFile.exists()) {
      await destFile.delete();
    }

    try {
      await dbFile.copy(destinationPath);
    } catch (_) {
      final bytes = await dbFile.readAsBytes();
      await destFile.writeAsBytes(bytes, flush: true);
    }

    try {
      await _validateBackupFile(destinationPath);
    } catch (e) {
      if (await destFile.exists()) {
        await destFile.delete();
      }
      rethrow;
    }
  }

  Future<String> exportDatabase() async {
    try {
      final db = await database;
      // Forza il flush delle transazioni WAL nel file principale prima di esportare
      try {
        await db.rawQuery('PRAGMA wal_checkpoint(FULL)');
      } catch (_) {}

      final String dbPath = await getDatabasePath();
      final File dbFile = File(dbPath);

      if (!await dbFile.exists()) {
        return "Errore: il file del database non è stato trovato ($dbPath).";
      }

      final prefs = await _getSharedPreferences();
      final modeStr = prefs.getString('education_mode') ?? 'school';
      final isUni = modeStr == 'university';
      final String exportFileName = isUni ? _universityDbName : _schoolDbName;

      if (Platform.isLinux || Platform.isWindows || Platform.isMacOS) {
        final FileSaveLocation? saveLocation = await getSaveLocation(
          suggestedName: exportFileName,
        );
        final String? path = saveLocation?.path;
        if (path == null) {
          return "Operazione annullata.";
        }

        await exportDatabaseToFile(path);

        return "Backup esportato in:\n$path";
      } else {
        final XFile fileToShare = XFile(dbPath, name: exportFileName);
        final result = await SharePlus.instance.share(
          ShareParams(
            files: [fileToShare],
            text: 'Backup del database ($exportFileName)',
          ),
        );
        if (result.status == ShareResultStatus.success) {
          return "Operazione completata!";
        } else {
          return "Operazione annullata.";
        }
      }
    } catch (e) {
      print("Errore durante l'esportazione del database: $e");
      return "Si è verificato un errore durante l'esportazione: $e";
    }
  }

  Future<void> _validateBackupFile(String sourcePath) async {
    final sourceFile = File(sourcePath);
    if (!await sourceFile.exists()) {
      throw const FileSystemException('File di backup non trovato');
    }

    final length = await sourceFile.length();
    if (length < 100) {
      throw const FormatException(
          'Il file selezionato è vuoto o troppo piccolo per essere un database SQLite valido.');
    }

    final raf = await sourceFile.open();
    try {
      final header = await raf.read(16);
      const sqliteMagic = 'SQLite format 3\x00';
      if (header.length < 16 || String.fromCharCodes(header) != sqliteMagic) {
        throw const FormatException(
            'Il file selezionato non è un database SQLite valido.');
      }
    } finally {
      await raf.close();
    }

    final validationDb = await openDatabase(sourcePath, readOnly: true);
    try {
      final integrityRows =
          await validationDb.rawQuery('PRAGMA integrity_check');
      final status = integrityRows.isNotEmpty
          ? integrityRows.first.values.first?.toString().toLowerCase()
          : null;
      if (status != 'ok') {
        throw StateError('Controllo integrità SQLite fallito: $status');
      }

      final tableRows = await validationDb.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      final tables = tableRows
          .map((r) => r['name']?.toString().toLowerCase())
          .whereType<String>()
          .toSet();
      if (!tables.contains('subject_list') || !tables.contains('grades')) {
        throw const FormatException(
            'Il database non contiene le tabelle richieste di Grades (subject_list, grades).');
      }

      if (tables.contains('app_metadata')) {
        final metaRows = await validationDb.query(
          'app_metadata',
          columns: ['value'],
          where: 'key = ?',
          whereArgs: ['education_mode'],
          limit: 1,
        );
        if (metaRows.isNotEmpty) {
          final backupMode = metaRows.first['value']?.toString();
          final prefs = await _getSharedPreferences();
          final currentMode = prefs.getString('education_mode') ?? 'school';
          if (backupMode != null && backupMode != currentMode) {
            final backupLabel =
                backupMode == 'university' ? 'Università' : 'Scuola';
            final currentLabel =
                currentMode == 'university' ? 'Università' : 'Scuola';
            throw FormatException(
              'Questo backup appartiene alla modalità $backupLabel e non può essere importato nella modalità $currentLabel.',
            );
          }
        }
      }
    } finally {
      await validationDb.close();
    }
  }

  Future<void> _deleteWalAndShm(String dbPath) async {
    for (final suffix in ['-wal', '-shm']) {
      final file = File('$dbPath$suffix');
      if (await file.exists()) {
        try {
          await file.delete();
        } catch (_) {}
      }
    }
  }

  Future<String> importDatabase(String sourcePath) async {
    try {
      final File sourceFile = File(sourcePath);

      if (!await sourceFile.exists()) {
        return "Errore: file non trovato.";
      }

      // Valida il file di backup prima di toccare il database attivo.
      await _validateBackupFile(sourcePath);

      final String dbPath = await getDatabasePath();
      final File destDbFile = File(dbPath);
      final String rollbackPath = '$dbPath.rollback';
      final File rollbackFile = File(rollbackPath);

      // Chiudi le connessioni esistenti prima di creare il punto di ripristino
      await resetConnections();

      bool hasRollback = false;
      if (await destDbFile.exists()) {
        if (await rollbackFile.exists()) {
          await rollbackFile.delete();
        }
        await destDbFile.copy(rollbackPath);
        hasRollback = true;
      }

      try {
        await _deleteWalAndShm(dbPath);

        try {
          await sourceFile.copy(dbPath);
        } catch (_) {
          final bytes = await sourceFile.readAsBytes();
          await destDbFile.writeAsBytes(bytes, flush: true);
        }

        // Riapri la connessione e verifica lo schema (le migrazioni partono in automatico in openDatabase)
        final db = await database;
        await verifySchema(db);

        if (hasRollback && await rollbackFile.exists()) {
          await rollbackFile.delete();
        }

        return "Database importato con successo!";
      } catch (e) {
        await resetConnections();
        await _deleteWalAndShm(dbPath);
        if (hasRollback && await rollbackFile.exists()) {
          await rollbackFile.copy(dbPath);
          await rollbackFile.delete();
        }
        rethrow;
      }
    } catch (e) {
      print("Errore durante l'importazione del database: $e");
      return "Si è verificato un errore durante l'importazione: $e";
    }
  }

  Future<List<(String, String)>> listSubjects() async {
    final db = await database;
    try {
      final List<Map<String, dynamic>> maps = await db.query('subject_list');
      List<(String, String)> result = [];
      for (var map in maps) {
        final subject = Subject.fromMap(map);
        result
            .add((subject.subjectName, subject.objective?.toString() ?? 'N/A'));
      }
      return result;
    } catch (e) {
      print('Errore in listSubjects: $e');
      return [];
    }
  }

  Future<String> returnObjective(String subject) async {
    final db = await database;
    try {
      final List<Map<String, dynamic>> maps = await db.query(
        'subject_list',
        columns: ['objective'],
        where: 'subject = ?',
        whereArgs: [subject.toUpperCase()],
      );
      if (maps.isNotEmpty) {
        final objective = maps.first['objective'];
        return objective?.toString() ?? 'N/A';
      } else {
        return 'N/A';
      }
    } catch (e) {
      print('Errore in returnObjective: $e');
      return 'N/A';
    }
  }

  Future<String> returnAverageObjective() async {
    final db = await database;
    try {
      final result = await db
          .rawQuery('SELECT ROUND(AVG(objective), 2) FROM subject_list');
      if (result.isNotEmpty && result.first.values.first != null) {
        return result.first.values.first.toString();
      } else {
        return 'N/A';
      }
    } catch (e) {
      print('Errore in returnAverageObjective: $e');
      return 'N/A';
    }
  }

  Future<List<Grade>> listGrades(String subject) async {
    final db = await database;
    try {
      final List<Map<String, dynamic>> maps = await db.query(
        'grades',
        where: 'UPPER(TRIM(subject_name)) = ?',
        whereArgs: [normalizeSubjectName(subject)],
        orderBy: 'date ASC',
      );
      return List.generate(maps.length, (i) => Grade.fromMap(maps[i]));
    } catch (e) {
      print('Errore in listGrades: $e');
      return [];
    }
  }

  Future<List<Grade>> listGradesByPeriod(String subject,
      {int? startDate, int? endDate}) async {
    final db = await database;
    String? whereClause;
    List<dynamic>? whereArgs;

    final subjectUpper = normalizeSubjectName(subject);

    if (startDate != null && endDate != null) {
      whereClause = 'UPPER(TRIM(subject_name)) = ? AND date BETWEEN ? AND ?';
      whereArgs = [subjectUpper, startDate, endDate];
    } else {
      whereClause = 'UPPER(TRIM(subject_name)) = ?';
      whereArgs = [subjectUpper];
    }

    try {
      final List<Map<String, dynamic>> maps = await db.query(
        'grades',
        where: whereClause,
        whereArgs: whereArgs,
        orderBy: 'date ASC',
      );
      return List.generate(maps.length, (i) => Grade.fromMap(maps[i]));
    } catch (e) {
      print('Errore in listGradesByPeriod: $e');
      return [];
    }
  }

  Future<List<double>> listAllGrades() async {
    final db = await database;
    try {
      final List<Map<String, dynamic>> result =
          await db.query('grades', columns: ['grade']);
      return result.map((map) => map['grade'] as double).toList();
    } catch (e) {
      print('Errore in listAllGrades: $e');
      return [];
    }
  }

  Future<Map<int, int>> returnGradeProportionsByPeriod(
      String periodName) async {
    final db = await database;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    int? maxGradeFromPrefs = prefs.getDouble("max_grade")?.toInt();
    int maxGrade = maxGradeFromPrefs ?? 10;

    Map<int, int> gradeProportions = {for (var i = 0; i <= maxGrade; i++) i: 0};

    try {
      final periodData =
          await db.query('periods', where: 'name = ?', whereArgs: [periodName]);

      if (periodData.isEmpty) return gradeProportions;

      final period = Period.fromMap(periodData.first);
      final startDate = period.startDate;
      final endDate = period.endDate;

      if (startDate == null || endDate == null) {
        print('Date per il periodo $periodName non impostate.');
        return gradeProportions;
      }

      final List<Map<String, dynamic>> gradesMaps = await db.query(
        'grades',
        columns: ['grade'],
        where: 'date BETWEEN ? AND ?',
        whereArgs: [startDate, endDate],
      );

      for (var map in gradesMaps) {
        final gradeValue = map['grade'] as double;
        final gradeIntPart = gradeValue.floor();
        if (gradeProportions.containsKey(gradeIntPart)) {
          gradeProportions[gradeIntPart] = gradeProportions[gradeIntPart]! + 1;
        }
      }
      return gradeProportions;
    } catch (e) {
      print('Errore in returnGradeProportionsByPeriod: $e');
      return gradeProportions;
    }
  }

  Future<Map<int, int>> returnGradeProportionsByPeriodAndSubject(
      String periodName, String subjectName) async {
    final db = await database;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    int? maxGradeFromPrefs = prefs.getDouble("max_grade")?.toInt();
    int maxGrade = maxGradeFromPrefs ?? 10;

    Map<int, int> gradeProportions = {for (var i = 0; i <= maxGrade; i++) i: 0};
    final subjectUpper = normalizeSubjectName(subjectName);

    try {
      final periodData =
          await db.query('periods', where: 'name = ?', whereArgs: [periodName]);

      if (periodData.isEmpty) return gradeProportions;

      final period = Period.fromMap(periodData.first);
      final startDate = period.startDate;
      final endDate = period.endDate;

      if (startDate == null || endDate == null) {
        print('Date per il periodo $periodName non impostate.');
        return gradeProportions;
      }

      final List<Map<String, dynamic>> gradesMaps = await db.query(
        'grades',
        columns: ['grade'],
        where: 'date BETWEEN ? AND ? AND UPPER(TRIM(subject_name)) = ?',
        whereArgs: [startDate, endDate, subjectUpper],
      );

      for (var map in gradesMaps) {
        final gradeValue = map['grade'] as double;
        final gradeIntPart = gradeValue.floor();
        if (gradeProportions.containsKey(gradeIntPart)) {
          gradeProportions[gradeIntPart] = gradeProportions[gradeIntPart]! + 1;
        }
      }
      return gradeProportions;
    } catch (e) {
      print(
          'Errore in returnGradeProportionsByPeriodAndSubject (Materia: $subjectName, Periodo: $periodName): $e');
      return gradeProportions;
    }
  }

  Future<(List<Map<String, dynamic>>, List<Map<String, dynamic>>)>
      returnAverageByDate(String period) async {
    final db = await database;

    int? startDate;
    int? endDate;
    String targetPeriodName = 'N/A';

    try {
      final periodsData = await db.query('periods', orderBy: 'name');
      if (periodsData.length < 2) {
        print("Errore: Dati dei periodi mancanti o incompleti.");
        return (<Map<String, dynamic>>[], <Map<String, dynamic>>[]);
      }
      final firstPeriod = Period.fromMap(periodsData[0]);
      final secondPeriod = Period.fromMap(periodsData[1]);

      if (period == 'first') {
        targetPeriodName = firstPeriod.name;
        startDate = firstPeriod.startDate;
        endDate = firstPeriod.endDate;
      } else if (period == 'second') {
        targetPeriodName = secondPeriod.name;
        startDate = secondPeriod.startDate;
        endDate = secondPeriod.endDate;
      } else {
        print(
            "Errore: Periodo non valido specificato ('$period'). Usare 'first' o 'second'.");
        return (<Map<String, dynamic>>[], <Map<String, dynamic>>[]);
      }

      if (startDate == null || endDate == null) {
        print("Errore: Date per il periodo '$targetPeriodName' non impostate.");
        return (<Map<String, dynamic>>[], <Map<String, dynamic>>[]);
      }
    } catch (e) {
      print("Errore durante il recupero delle date dei periodi: $e");
      return (<Map<String, dynamic>>[], <Map<String, dynamic>>[]);
    }

    final String sqlCommand = """
    WITH relevant_grades AS (
        SELECT date, grade, weight, subject_name
        FROM grades
        WHERE date BETWEEN $startDate AND $endDate AND weight > 0
    ),
    cumulative_grades AS (
        SELECT
            r1.date,
            r1.subject_name,
            r1.grade,
            r1.weight,
            (SELECT SUM(r2.grade * r2.weight) FROM relevant_grades r2 WHERE r2.subject_name = r1.subject_name AND r2.date <= r1.date) as cumulative_weighted_sum,
            (SELECT SUM(r2.weight) FROM relevant_grades r2 WHERE r2.subject_name = r1.subject_name AND r2.date <= r1.date) as cumulative_weight
        FROM relevant_grades r1
    ),
    cumulative_averages AS (
        SELECT
            date,
            subject_name,
            cumulative_weighted_sum * 1.0 / cumulative_weight AS average_grade
        FROM cumulative_grades
        WHERE cumulative_weight > 0
        GROUP BY date, subject_name
    ),
    distinct_average_dates AS (
        SELECT DISTINCT date FROM cumulative_averages
    ),
    general_cumulative_average AS (
        SELECT
            dad.date,
            AVG(ca.average_grade) AS general_average
        FROM distinct_average_dates dad
        JOIN cumulative_averages ca ON ca.date = (SELECT MAX(ca_inner.date)
                                                   FROM cumulative_averages ca_inner
                                                   WHERE ca_inner.subject_name = ca.subject_name AND ca_inner.date <= dad.date)
        GROUP BY dad.date
    )
    SELECT 'Subject Average' AS type, date, subject_name, average_grade
    FROM cumulative_averages
    UNION ALL
    SELECT 'General Average' AS type, date, NULL AS subject_name, general_average
    FROM general_cumulative_average
    ORDER BY date, type DESC;
    """;

    try {
      final List<Map<String, dynamic>> data = await db.rawQuery(sqlCommand);

      Map<int, Map<String, double>> subjectAveragesByDate = {};
      Map<int, double> originalGeneralAveragesFromQuery = {};
      List<Map<String, dynamic>> finalOriginalAverages = [];
      List<Map<String, dynamic>> finalRoundedAverages = [];

      for (var record in data) {
        final recordType = record['type'];
        final date = record['date'] as int;
        final subjectName = record['subject_name'] as String?;
        final average = record['average_grade'] as double?;

        if (average == null || average.isNaN || average.isInfinite) continue;

        subjectAveragesByDate.putIfAbsent(date, () => {});

        if (recordType == 'Subject Average' && subjectName != null) {
          subjectAveragesByDate[date]![subjectName] = average;
        } else if (recordType == 'General Average') {
          originalGeneralAveragesFromQuery[date] = average;
        }
      }

      final sortedDates = subjectAveragesByDate.keys.toList()..sort();
      Map<String, double> currentSubjectAveragesState = {};

      for (int date in sortedDates) {
        currentSubjectAveragesState.addAll(subjectAveragesByDate[date]!);

        if (currentSubjectAveragesState.isNotEmpty) {
          double roundedGeneralAvg = currentSubjectAveragesState.values
                  .map((avg) => roundCustom(avg).toDouble())
                  .reduce((a, b) => a + b) /
              currentSubjectAveragesState.length;

          if (originalGeneralAveragesFromQuery.containsKey(date)) {
            finalRoundedAverages
                .add({'date': date, 'average_grade': roundedGeneralAvg});
          }
        }
      }

      originalGeneralAveragesFromQuery.forEach((date, avg) {
        finalOriginalAverages.add({'date': date, 'average_grade': avg});
      });
      finalOriginalAverages
          .sort((a, b) => (a['date'] as int).compareTo(b['date'] as int));

      return (finalOriginalAverages, finalRoundedAverages);
    } catch (e) {
      print('Errore in returnAverageByDate (Periodo: $targetPeriodName): $e');
      print('SQL Eseguito: $sqlCommand');
      return (<Map<String, dynamic>>[], <Map<String, dynamic>>[]);
    }
  }

  Future<(List<Map<String, dynamic>>, List<Map<String, dynamic>>)>
      returnAverageByDatePeriod({String? periodName}) async {
    final db = await database;
    int? startDate;
    int? endDate;
    String determinedPeriodName = 'N/A';

    try {
      Period? targetPeriod;
      if (periodName != null && periodName.isNotEmpty) {
        if (periodName != 'first_period' && periodName != 'second_period') {
          print(
              "Errore: Nome periodo non valido '$periodName'. Usare 'first_period' o 'second_period'.");
          return (<Map<String, dynamic>>[], <Map<String, dynamic>>[]);
        }
        final periodData = await db
            .query('periods', where: 'name = ?', whereArgs: [periodName]);
        if (periodData.isNotEmpty) {
          targetPeriod = Period.fromMap(periodData.first);
          determinedPeriodName = targetPeriod.name;
        } else {
          print(
              "Errore critico: Periodo specificato '$periodName' non trovato nel DB.");
          return (<Map<String, dynamic>>[], <Map<String, dynamic>>[]);
        }
      } else {
        targetPeriod = await _getCurrentPeriodDates();
        if (targetPeriod != null) {
          determinedPeriodName = targetPeriod.name;
          print("Periodo corrente determinato: $determinedPeriodName");
        } else {
          print(
              "Avviso: Impossibile determinare il periodo corrente. Tentativo di fallback...");
          final periodsData = await db.query('periods', orderBy: 'name DESC');
          if (periodsData.isNotEmpty) {
            for (var pData in periodsData) {
              final fallbackPeriod = Period.fromMap(pData);
              if (fallbackPeriod.startDate != null &&
                  fallbackPeriod.endDate != null) {
                targetPeriod = fallbackPeriod;
                determinedPeriodName = targetPeriod.name;
                print(
                    "Usando periodo di fallback con date valide: $determinedPeriodName");
                break;
              }
            }
          }
          if (targetPeriod == null) {
            print(
                "Errore: Nessun periodo (corrente o fallback) con date valide trovato.");
            return (<Map<String, dynamic>>[], <Map<String, dynamic>>[]);
          }
        }
      }

      startDate = targetPeriod.startDate;
      endDate = targetPeriod.endDate;

      if (startDate == null || endDate == null) {
        print(
            "Errore: Date per il periodo '$determinedPeriodName' non impostate o non valide.");
        return (<Map<String, dynamic>>[], <Map<String, dynamic>>[]);
      }

      final String sqlCommand = """
            WITH relevant_grades AS (
                SELECT date, grade, weight, subject_name
                FROM grades
                WHERE date BETWEEN $startDate AND $endDate AND weight > 0
            ),
            cumulative_grades AS (
                SELECT
                    r1.date, r1.subject_name, r1.grade, r1.weight,
                    (SELECT SUM(r2.grade * r2.weight) FROM relevant_grades r2 WHERE r2.subject_name = r1.subject_name AND r2.date <= r1.date) as cumulative_weighted_sum,
                    (SELECT SUM(r2.weight) FROM relevant_grades r2 WHERE r2.subject_name = r1.subject_name AND r2.date <= r1.date) as cumulative_weight
                FROM relevant_grades r1
            ),
            cumulative_averages AS (
                SELECT date, subject_name, cumulative_weighted_sum * 1.0 / cumulative_weight AS average_grade
                FROM cumulative_grades WHERE cumulative_weight > 0
                GROUP BY date, subject_name
            ),
            distinct_average_dates AS ( SELECT DISTINCT date FROM cumulative_averages ),
            general_cumulative_average AS (
                SELECT dad.date, AVG(ca.average_grade) AS general_average
                FROM distinct_average_dates dad
                JOIN cumulative_averages ca ON ca.date = (SELECT MAX(ca_inner.date) FROM cumulative_averages ca_inner WHERE ca_inner.subject_name = ca.subject_name AND ca_inner.date <= dad.date)
                GROUP BY dad.date
            )
            SELECT 'Subject Average' AS type, date, subject_name, average_grade FROM cumulative_averages
            UNION ALL
            SELECT 'General Average' AS type, date, NULL AS subject_name, general_average FROM general_cumulative_average
            ORDER BY date, type DESC;
            """;

      final List<Map<String, dynamic>> data = await db.rawQuery(sqlCommand);

      Map<int, Map<String, double>> subjectAveragesByDate = {};
      Map<int, double> originalGeneralAveragesFromQuery = {};
      List<Map<String, dynamic>> finalOriginalAverages = [];
      List<Map<String, dynamic>> finalRoundedAverages = [];

      for (var record in data) {
        final recordType = record['type'];
        final date = record['date'] as int;
        final subjectName = record['subject_name'] as String?;
        final average = record['average_grade'] as double?;

        if (average == null || average.isNaN || average.isInfinite) continue;

        subjectAveragesByDate.putIfAbsent(date, () => {});

        if (recordType == 'Subject Average' && subjectName != null) {
          subjectAveragesByDate[date]![subjectName] = average;
        } else if (recordType == 'General Average') {
          originalGeneralAveragesFromQuery[date] = average;
        }
      }

      final sortedDates = subjectAveragesByDate.keys.toList()..sort();
      Map<String, double> currentSubjectAveragesState = {};

      for (int date in sortedDates) {
        currentSubjectAveragesState.addAll(subjectAveragesByDate[date]!);

        if (currentSubjectAveragesState.isNotEmpty) {
          double roundedGeneralAvg = currentSubjectAveragesState.values
                  .map((avg) => roundCustom(avg).toDouble())
                  .reduce((a, b) => a + b) /
              currentSubjectAveragesState.length;

          if (originalGeneralAveragesFromQuery.containsKey(date)) {
            finalRoundedAverages
                .add({'date': date, 'average_grade': roundedGeneralAvg});
          }
        }
      }

      originalGeneralAveragesFromQuery.forEach((date, avg) {
        finalOriginalAverages.add({'date': date, 'average_grade': avg});
      });
      finalOriginalAverages
          .sort((a, b) => (a['date'] as int).compareTo(b['date'] as int));

      return (finalOriginalAverages, finalRoundedAverages);
    } catch (e) {
      print(
          'Errore in returnAverageByDatePeriod (Periodo cercato: ${periodName ?? "corrente"}, determinato: $determinedPeriodName): $e');
      return (<Map<String, dynamic>>[], <Map<String, dynamic>>[]);
    }
  }

  Future<(List<Map<String, dynamic>>, List<Map<String, dynamic>>)>
      returnAverageBySubjectAndPeriod(
          {String? periodName, required String subjectName}) async {
    final db = await database;
    int? startDate;
    int? endDate;
    String determinedPeriodName = 'N/A';
    final subjectUpper = subjectName.toUpperCase();

    try {
      Period? targetPeriod;
      if (periodName != null && periodName.isNotEmpty) {
        if (periodName != 'first_period' && periodName != 'second_period') {
          print(
              "Errore: Nome periodo non valido '$periodName'. Usare 'first_period' o 'second_period'.");
          return (<Map<String, dynamic>>[], <Map<String, dynamic>>[]);
        }
        final periodData = await db
            .query('periods', where: 'name = ?', whereArgs: [periodName]);
        if (periodData.isNotEmpty) {
          targetPeriod = Period.fromMap(periodData.first);
          determinedPeriodName = targetPeriod.name;
        } else {
          print(
              "Errore critico: Periodo specificato '$periodName' non trovato nel DB.");
          return (<Map<String, dynamic>>[], <Map<String, dynamic>>[]);
        }
      } else {
        targetPeriod = await _getCurrentPeriodDates();
        if (targetPeriod != null) {
          determinedPeriodName = targetPeriod.name;
          print("Periodo corrente determinato: $determinedPeriodName");
        } else {
          print(
              "Avviso: Impossibile determinare il periodo corrente. Tentativo di fallback...");
          final periodsData = await db.query('periods', orderBy: 'name DESC');
          if (periodsData.isNotEmpty) {
            for (var pData in periodsData) {
              final fallbackPeriod = Period.fromMap(pData);
              if (fallbackPeriod.startDate != null &&
                  fallbackPeriod.endDate != null) {
                targetPeriod = fallbackPeriod;
                determinedPeriodName = targetPeriod.name;
                print(
                    "Usando periodo di fallback con date valide: $determinedPeriodName");
                break;
              }
            }
          }
          if (targetPeriod == null) {
            print(
                "Errore: Nessun periodo (corrente o fallback) con date valide trovato.");
            return (<Map<String, dynamic>>[], <Map<String, dynamic>>[]);
          }
        }
      }

      startDate = targetPeriod.startDate;
      endDate = targetPeriod.endDate;

      if (startDate == null || endDate == null) {
        print(
            "Errore: Date per il periodo '$determinedPeriodName' non impostate o non valide.");
        return (<Map<String, dynamic>>[], <Map<String, dynamic>>[]);
      }

      final String sqlCommand = """
            WITH relevant_grades AS (
                SELECT date, grade, weight, subject_name
                FROM grades
                WHERE date BETWEEN $startDate AND $endDate
                  AND weight > 0
                  AND subject_name = ?
            ),
            cumulative_grades AS (
                SELECT
                    r1.date,
                    r1.subject_name,
                    r1.grade,
                    r1.weight,
                    (SELECT SUM(r2.grade * r2.weight) FROM relevant_grades r2 WHERE r2.date <= r1.date) as cumulative_weighted_sum,
                    (SELECT SUM(r2.weight) FROM relevant_grades r2 WHERE r2.date <= r1.date) as cumulative_weight
                FROM relevant_grades r1
            ),
            cumulative_averages AS (
                SELECT
                    date,
                    subject_name,
                    cumulative_weighted_sum * 1.0 / cumulative_weight AS average_grade
                FROM cumulative_grades
                WHERE cumulative_weight > 0
                GROUP BY date, subject_name
            )
            SELECT date, subject_name, average_grade
            FROM cumulative_averages
            ORDER BY date ASC;
            """;

      final List<Map<String, dynamic>> data =
          await db.rawQuery(sqlCommand, [subjectUpper]);

      List<Map<String, dynamic>> finalOriginalAverages = [];
      List<Map<String, dynamic>> finalRoundedAverages = [];

      for (var record in data) {
        final date = record['date'] as int;
        final average = record['average_grade'] as double?;

        if (average == null || average.isNaN || average.isInfinite) continue;

        finalOriginalAverages.add({'date': date, 'average_grade': average});

        final roundedAverage = roundCustom(average).toDouble();
        finalRoundedAverages
            .add({'date': date, 'average_grade': roundedAverage});
      }

      finalOriginalAverages
          .sort((a, b) => (a['date'] as int).compareTo(b['date'] as int));
      finalRoundedAverages
          .sort((a, b) => (a['date'] as int).compareTo(b['date'] as int));

      return (finalOriginalAverages, finalRoundedAverages);
    } catch (e) {
      print(
          'Errore in returnAverageBySubjectAndPeriod (Materia: $subjectName, Periodo cercato: ${periodName ?? "corrente"}, determinato: $determinedPeriodName): $e');
      return (<Map<String, dynamic>>[], <Map<String, dynamic>>[]);
    }
  }

  Future<String> returnAverage(String subject) async {
    final db = await database;
    try {
      final result = await db.rawQuery(
        'SELECT SUM(grade*weight)/SUM(weight) AS average_grade FROM grades WHERE UPPER(TRIM(subject_name)) = ?',
        [normalizeSubjectName(subject)],
      );

      if (result.isNotEmpty && result.first['average_grade'] != null) {
        final average = result.first['average_grade'] as double;
        return average.toStringAsFixed(2);
      } else {
        return 'N/A';
      }
    } catch (e) {
      print('Errore in returnAverage: $e');
      return 'N/A';
    }
  }

  Future<String> returnAverageByPeriod(
      String subject, int startDate, int endDate) async {
    final db = await database;
    try {
      final result = await db.rawQuery(
        'SELECT SUM(grade*weight)/SUM(weight) AS average_grade FROM grades WHERE UPPER(TRIM(subject_name)) = ? AND date BETWEEN ? AND ?',
        [normalizeSubjectName(subject), startDate, endDate],
      );

      if (result.isNotEmpty && result.first['average_grade'] != null) {
        final average = result.first['average_grade'] as double;
        return average.toStringAsFixed(2);
      } else {
        return 'N/A';
      }
    } catch (e) {
      print('Errore in returnAverageByPeriod: $e');
      return 'N/A';
    }
  }

  Future<String> returnAverageByPeriodBis(String subject) async {
    try {
      final currentPeriod = await _getCurrentPeriodDates();
      if (currentPeriod == null) {
        return 'N/A';
      }

      return await returnAverageByPeriod(
          subject, currentPeriod.startDate!, currentPeriod.endDate!);
    } catch (e) {
      print('Errore in returnAverageByPeriodBis: $e');
      return 'N/A';
    }
  }

  Future<List<(String, String)>> returnAverages() async {
    final db = await database;
    List<(String, String)> results = [];
    try {
      final avgMaps = await db.rawQuery(
          'SELECT subject_name, SUM(grade*weight)/SUM(weight) AS average_grade FROM grades GROUP BY subject_name');

      Map<String, String> calculatedAverages = {};
      for (var map in avgMaps) {
        final subject = map['subject_name'] as String;
        final average = map['average_grade'] as double?;
        calculatedAverages[subject] =
            average != null ? average.toStringAsFixed(2) : 'N/A';
      }

      final allSubjectsList = await listSubjects();
      final allSubjectNames = allSubjectsList.map((s) => s.$1).toList();

      for (var subjectName in allSubjectNames) {
        results.add((subjectName, calculatedAverages[subjectName] ?? 'N/A'));
      }

      return results;
    } catch (e) {
      print('Errore in returnAverages: $e');
      return results;
    }
  }

  Future<List<(String, String)>> returnAveragesByPeriod() async {
    final db = await database;
    List<(String, String)> results = [];
    try {
      final currentPeriod = await _getCurrentPeriodDates();
      if (currentPeriod == null ||
          currentPeriod.startDate == null ||
          currentPeriod.endDate == null) {
        print("Periodo corrente non valido o non impostato.");
        final allSubjectsList = await listSubjects();
        return allSubjectsList.map((s) => (s.$1, 'N/A')).toList();
      }
      final startDate = currentPeriod.startDate!;
      final endDate = currentPeriod.endDate!;

      final avgMaps = await db.rawQuery(
          '''SELECT subject_name, SUM(grade*weight)/SUM(weight) AS average_grade
               FROM grades
               WHERE date BETWEEN ? AND ?
               GROUP BY subject_name''', [startDate, endDate]);

      Map<String, String> calculatedAverages = {};
      for (var map in avgMaps) {
        final subject = map['subject_name'] as String;
        final average = map['average_grade'] as double?;
        calculatedAverages[subject] =
            average != null ? average.toStringAsFixed(2) : 'N/A';
      }

      final allSubjectsList = await listSubjects();
      final allSubjectNames = allSubjectsList.map((s) => s.$1).toList();

      for (var subjectName in allSubjectNames) {
        results.add((subjectName, calculatedAverages[subjectName] ?? 'N/A'));
      }
      return results;
    } catch (e) {
      print('Errore in returnAveragesByPeriod: $e');
      return results;
    }
  }

  Future<String> returnGeneralAverageByPeriod() async {
    final db = await database;
    try {
      final currentPeriod = await _getCurrentPeriodDates();
      if (currentPeriod == null ||
          currentPeriod.startDate == null ||
          currentPeriod.endDate == null) {
        return 'N/A';
      }
      final startDate = currentPeriod.startDate!;
      final endDate = currentPeriod.endDate!;

      final result = await db.rawQuery('''
            SELECT AVG(average_grade) AS overall_average
            FROM (
                SELECT subject_name,
                SUM(grade * weight) / SUM(weight) AS average_grade
                FROM grades
                WHERE date BETWEEN ? AND ?
                GROUP BY subject_name
                HAVING SUM(weight) > 0
            ) AS subject_averages;
        ''', [startDate, endDate]);

      if (result.isNotEmpty && result.first['overall_average'] != null) {
        final average = result.first['overall_average'] as double;
        return average.toStringAsFixed(2);
      } else {
        return 'N/A';
      }
    } catch (e) {
      print('Errore in returnGeneralAverageByPeriod: $e');
      return 'N/A';
    }
  }

  Future<List<Period>> getPeriods() async {
    final db = await database;
    try {
      final List<Map<String, dynamic>> maps =
          await db.query('periods', orderBy: 'name');
      if (maps.isEmpty) {
        return [
          Period(name: 'first_period', startDate: null, endDate: null),
          Period(name: 'second_period', startDate: null, endDate: null),
        ];
      }
      return List.generate(maps.length, (i) => Period.fromMap(maps[i]));
    } catch (e) {
      print('Errore in getPeriods: $e');
      return [
        Period(name: 'first_period', startDate: null, endDate: null),
        Period(name: 'second_period', startDate: null, endDate: null),
      ];
    }
  }

  Future<List<Lesson>> getLessonsForDay(int dayOfWeek) async {
    final db = await database;
    try {
      final List<Map<String, dynamic>> maps = await db.query(
        'timetable',
        where: 'day_of_week = ?',
        whereArgs: [dayOfWeek],
        orderBy: 'start_time ASC',
      );
      return List.generate(maps.length, (i) => Lesson.fromMap(maps[i]));
    } catch (e) {
      print('Errore in getLessonsForDay: $e');
      return [];
    }
  }

  Future<List<Lesson>> getAllLessons() async {
    final db = await database;
    try {
      final List<Map<String, dynamic>> maps = await db.query(
        'timetable',
        orderBy: 'day_of_week ASC, start_time ASC',
      );
      return List.generate(maps.length, (i) => Lesson.fromMap(maps[i]));
    } catch (e) {
      print('Errore in getAllLessons: $e');
      return [];
    }
  }

  Future<List<CalendarEvent>> getCalendarEventsForDate(DateTime date) async {
    final db = await database;
    final dateInt = int.parse(DateFormat('yyyyMMdd').format(date));
    try {
      final List<Map<String, dynamic>> maps = await db.query(
        'calendar_events',
        where: 'date = ?',
        whereArgs: [dateInt],
        orderBy: 'title ASC',
      );
      return List.generate(maps.length, (i) => CalendarEvent.fromMap(maps[i]));
    } catch (e) {
      print('Errore in getCalendarEventsForDate: $e');
      return [];
    }
  }

  Future<List<CalendarEvent>> getAllCalendarEvents() async {
    final db = await database;
    try {
      final List<Map<String, dynamic>> maps = await db.query(
        'calendar_events',
        orderBy: 'date ASC, title ASC',
      );
      return List.generate(maps.length, (i) => CalendarEvent.fromMap(maps[i]));
    } catch (e) {
      print('Errore in getAllCalendarEvents: $e');
      return [];
    }
  }

  // ---------- UPDATE FUNCTIONS ----------

  Future<bool> editGrade(Map<String, dynamic> data) async {
    final db = await database;
    try {
      final rawIdoneita = data['is_idoneita'];
      final int? isIdoneitaInt = rawIdoneita == null
          ? null
          : (rawIdoneita == true || rawIdoneita == 1)
              ? 1
              : 0;
      final values = {
        'subject_name': data['subject'] != null
            ? normalizeSubjectName(data['subject'] as String)
            : null,
        'grade': data['grade'],
        'date': data['date'],
        'weight': data['grade_weight'],
        'type': data['type'],
        'note': data['note'],
        'is_idoneita': isIdoneitaInt,
      };
      values.removeWhere((key, value) => value == null);

      if (values.isEmpty) {
        print("Nessun dato valido fornito per l'aggiornamento del voto.");
        return false;
      }

      final count = await db.transaction((txn) async {
        final existingRows = await txn.query(
          'grades',
          where: 'id = ?',
          whereArgs: [data['grade_id']],
          limit: 1,
        );
        if (existingRows.isEmpty) return 0;

        final existing = Grade.fromMap(existingRows.first);
        final prefs = await _getSharedPreferences();
        final isUni =
            (prefs.getString('education_mode') ?? 'school') == 'university';

        if (isUni) {
          final targetSubjectNorm = normalizeSubjectName(
            (values['subject_name'] as String?) ?? existing.subjectName,
          );
          final existingForSubject = await txn.query(
            'grades',
            columns: ['id'],
            where: 'UPPER(TRIM(subject_name)) = ?',
            whereArgs: [targetSubjectNorm],
          );
          if (existingForSubject.length > 1) {
            print(
                'Errore in editGrade: esistono duplicati legacy per $targetSubjectNorm.');
            return -1;
          }

          final merged = Grade(
            id: existing.id,
            subjectName: targetSubjectNorm,
            grade: (values['grade'] as num?)?.toDouble() ?? existing.grade,
            date: (values['date'] as int?) ?? existing.date,
            weight: (values['weight'] as num?)?.toDouble() ?? existing.weight,
            type: (values['type'] as String?) ?? existing.type,
            note: values.containsKey('note')
                ? values['note'] as String?
                : existing.note,
            isIdoneita: values.containsKey('is_idoneita')
                ? values['is_idoneita'] == 1
                : existing.isIdoneita,
          );
          if (!GradeCalculator.isValidUniversityGrade(merged)) {
            print(
                'Errore in editGrade: voto universitario fuori intervallo (18-30 o Idoneità).');
            return -1;
          }
        }

        return txn.update(
          'grades',
          values,
          where: 'id = ?',
          whereArgs: [data['grade_id']],
        );
      });
      return count > 0;
    } catch (e) {
      print('Errore in editGrade: $e');
      return false;
    }
  }

  Future<bool> setPrimaryColour(String colour) async {
    final db = await database;
    try {
      final existing =
          await db.query('settings', where: 'id = ?', whereArgs: [1]);

      if (existing.isNotEmpty) {
        await db.update(
          'settings',
          {'primary_colour': colour},
          where: 'id = ?',
          whereArgs: [1],
        );
      } else {
        await db.insert(
          'settings',
          {'id': 1, 'primary_colour': colour},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      return true;
    } catch (e) {
      print('Errore in setPrimaryColour: $e');
      return false;
    }
  }

  Future<bool> renameSubject(
      String oldSubjectName, String newSubjectName) async {
    final db = await database;
    final oldUpper = oldSubjectName.toUpperCase();
    final newUpper = newSubjectName.toUpperCase();

    if (oldUpper == newUpper) return true;

    try {
      await db.transaction((txn) async {
        await txn.update(
          'grades',
          {'subject_name': newUpper},
          where: 'subject_name = ?',
          whereArgs: [oldUpper],
        );
        await txn.update(
          'timetable',
          {'subject_name': newUpper},
          where: 'subject_name = ?',
          whereArgs: [oldUpper],
        );
        await txn.update(
          'calendar_events',
          {'subject': newUpper},
          where: 'subject = ?',
          whereArgs: [oldUpper],
        );
        await txn.update(
          'subject_list',
          {'subject': newUpper},
          where: 'subject = ?',
          whereArgs: [oldUpper],
        );
      });
      print("Materia rinominata");
      return true;
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) {
        throw 'duplicate subject';
      } else {
        print('Errore Database in renameSubject: $e');
        rethrow;
      }
    } catch (e) {
      print('Errore generico in renameSubject: $e');
      return false;
    }
  }

  Future<bool> setObjective(String subject, double objective) async {
    final db = await database;
    try {
      final count = await db.update(
        'subject_list',
        {'objective': objective},
        where: 'subject = ?',
        whereArgs: [subject.toUpperCase()],
      );
      return count > 0;
    } catch (e) {
      print('Errore in setObjective: $e');
      return false;
    }
  }

  Future<dynamic> setPeriod(
      String periodName, int startDate, int endDate) async {
    final db = await database;

    if (startDate > endDate) {
      return 'invalid dates';
    }

    try {
      if (periodName == 'second_period') {
        final firstPeriodData = await db
            .query('periods', where: 'name = ?', whereArgs: ['first_period']);
        if (firstPeriodData.isNotEmpty) {
          final firstPeriod = Period.fromMap(firstPeriodData.first);
          if (firstPeriod.endDate != null &&
              firstPeriod.endDate! >= startDate) {
            return 'invalid dates';
          }
        }
      } else if (periodName == 'first_period') {
        final secondPeriodData = await db
            .query('periods', where: 'name = ?', whereArgs: ['second_period']);
        if (secondPeriodData.isNotEmpty) {
          final secondPeriod = Period.fromMap(secondPeriodData.first);
          if (secondPeriod.startDate != null &&
              secondPeriod.startDate! <= endDate) {
            return 'invalid dates';
          }
        }
      }

      final count = await db.update(
        'periods',
        {'start_date': startDate, 'end_date': endDate},
        where: 'name = ?',
        whereArgs: [periodName],
      );
      return count > 0;
    } catch (e) {
      print('Errore in setPeriod: $e');
      return false;
    }
  }

  Future<bool> updateLesson(Lesson lesson) async {
    final db = await database;
    try {
      if (lesson.id == null) {
        print('Errore: ID della lezione non fornito per l\'aggiornamento.');
        return false;
      }
      final Map<String, dynamic> lessonMap = lesson.toMap();
      lessonMap['subject_name'] =
          (lessonMap['subject_name'] as String).toUpperCase();

      final count = await db.update(
        'timetable',
        lessonMap,
        where: 'id = ?',
        whereArgs: [lesson.id],
      );
      return count > 0;
    } catch (e) {
      print('Errore in updateLesson: $e');
      return false;
    }
  }

  Future<bool> updateCalendarEvent(CalendarEvent event) async {
    final db = await database;
    try {
      if (event.id == null) {
        print('Errore: ID dell\'evento non fornito per l\'aggiornamento.');
        return false;
      }
      final count = await db.update(
        'calendar_events',
        event.toMap(),
        where: 'id = ?',
        whereArgs: [event.id],
      );
      return count > 0;
    } catch (e) {
      print('Errore in updateCalendarEvent: $e');
      return false;
    }
  }

  // ---------- REMOVE FUNCTIONS ----------

  Future<bool> deleteGrade(int id) async {
    final db = await database;
    try {
      final count = await db.delete(
        'grades',
        where: 'id = ?',
        whereArgs: [id],
      );
      return count > 0;
    } catch (e) {
      print('Errore in deleteGrade: $e');
      return false;
    }
  }

  Future<bool> deleteSubject(String subject) async {
    final db = await database;
    final subjectUpper = subject.toUpperCase();
    try {
      await db.transaction((txn) async {
        await txn.delete(
          'grades',
          where: 'subject_name = ?',
          whereArgs: [subjectUpper],
        );
        await txn.delete(
          'timetable',
          where: 'subject_name = ?',
          whereArgs: [subjectUpper],
        );
        await txn.delete(
          'calendar_events',
          where: 'subject = ?',
          whereArgs: [subjectUpper],
        );
        await txn.delete(
          'subject_list',
          where: 'subject = ?',
          whereArgs: [subjectUpper],
        );
      });
      return true;
    } catch (e) {
      print('Errore in deleteSubject: $e');
      return false;
    }
  }

  Future<bool> removeObjective(String subject) async {
    final db = await database;
    try {
      final count = await db.update(
        'subject_list',
        {'objective': null},
        where: 'subject = ?',
        whereArgs: [subject.toUpperCase()],
      );
      return count > 0;
    } catch (e) {
      print('Errore in removeObjective: $e');
      return false;
    }
  }

  Future<bool> deleteLesson(int id) async {
    final db = await database;
    try {
      final count = await db.delete(
        'timetable',
        where: 'id = ?',
        whereArgs: [id],
      );
      return count > 0;
    } catch (e) {
      print('Errore in deleteLesson: $e');
      return false;
    }
  }

  Future<bool> deleteCalendarEvent(int id) async {
    final db = await database;
    try {
      final count = await db.delete(
        'calendar_events',
        where: 'id = ?',
        whereArgs: [id],
      );
      return count > 0;
    } catch (e) {
      print('Errore in deleteCalendarEvent: $e');
      return false;
    }
  }

  // ---------- CREATE FUNCTIONS ----------

  Future<bool> addSubject(String subject,
      {int cfu = 6, String status = 'planned'}) async {
    final db = await database;
    try {
      await db.insert(
        'subject_list',
        {
          'subject': subject.toUpperCase(),
          'cfu': cfu,
          'status': status,
        },
        conflictAlgorithm: ConflictAlgorithm.fail,
      );
      return true;
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) {
        throw 'duplicate subject';
      } else {
        print('Errore Database in addSubject: $e');
        rethrow;
      }
    } catch (e) {
      print('Errore generico in addSubject: $e');
      return false;
    }
  }

  Future<bool> updateSubjectCfu(String subject, int cfu) async {
    final db = await database;
    try {
      await db.update(
        'subject_list',
        {'cfu': cfu},
        where: 'subject = ?',
        whereArgs: [subject.toUpperCase()],
      );
      return true;
    } catch (e) {
      print('Errore in updateSubjectCfu: $e');
      return false;
    }
  }

  Future<bool> updateSubjectStatus(String subject, String status) async {
    final db = await database;
    try {
      await db.update(
        'subject_list',
        {'status': status},
        where: 'subject = ?',
        whereArgs: [subject.toUpperCase()],
      );
      return true;
    } catch (e) {
      print('Errore in updateSubjectStatus: $e');
      return false;
    }
  }

  Future<bool> updateSubjectExamDate(String subject, int? examDate) async {
    final db = await database;
    try {
      await db.update(
        'subject_list',
        {'exam_date': examDate},
        where: 'subject = ?',
        whereArgs: [subject.toUpperCase()],
      );
      return true;
    } catch (e) {
      print('Errore in updateSubjectExamDate: $e');
      return false;
    }
  }

  Future<List<Subject>> listSubjectsFull() async {
    final db = await database;
    try {
      final List<Map<String, dynamic>> maps = await db.query('subject_list');
      return maps.map((m) => Subject.fromMap(m)).toList();
    } catch (e) {
      print('Errore in listSubjectsFull: $e');
      return [];
    }
  }

  Future<Subject?> getSubjectDetails(String subjectName) async {
    final db = await database;
    try {
      final List<Map<String, dynamic>> maps = await db.query(
        'subject_list',
        where: 'subject = ?',
        whereArgs: [subjectName.toUpperCase()],
      );
      if (maps.isNotEmpty) {
        return Subject.fromMap(maps.first);
      }
      return null;
    } catch (e) {
      print('Errore in getSubjectDetails: $e');
      return null;
    }
  }

  /// Calcola la Media Ponderata per l'Università (Voto * CFU / CFU totali superati)
  Future<String> returnWeightedAverage({double lodeNumericValue = 30.0}) async {
    try {
      final subjects = await listSubjectsFull();
      if (subjects.isEmpty) return 'N/A';

      final Map<String, List<Grade>> gradesBySubject = {};
      for (final s in subjects) {
        gradesBySubject[s.subjectName] = await listGrades(s.subjectName);
      }

      final weightedAverage =
          GradeCalculator.calculateUniversityWeightedAverage(
        subjects,
        gradesBySubject,
        lodeNumericValue: lodeNumericValue,
      );
      return weightedAverage != null
          ? weightedAverage.toStringAsFixed(2)
          : 'N/A';
    } catch (e) {
      print('Errore in returnWeightedAverage: $e');
      return 'N/A';
    }
  }

  /// Calcola la Media Aritmetica per l'Università (Somma voti / N. esami verbalizzati con voto numerico)
  Future<String> returnArithmeticAverage(
      {double lodeNumericValue = 30.0}) async {
    try {
      final db = await database;
      final maps = await db.query('grades');
      final grades = maps.map((map) => Grade.fromMap(map)).toList();

      final arithmeticAverage =
          GradeCalculator.calculateUniversityArithmeticAverage(
        grades,
        lodeNumericValue: lodeNumericValue,
      );
      return arithmeticAverage != null
          ? arithmeticAverage.toStringAsFixed(2)
          : 'N/A';
    } catch (e) {
      print('Errore in returnArithmeticAverage: $e');
      return 'N/A';
    }
  }

  /// Calcola il totale dei CFU conseguiti (materie che hanno almeno un voto di sufficienza >= 18)
  Future<int> returnAcquiredCfu() async {
    try {
      final subjects = await listSubjectsFull();
      final Map<String, List<Grade>> gradesBySubject = {};
      for (final s in subjects) {
        gradesBySubject[s.subjectName] = await listGrades(s.subjectName);
      }
      return GradeCalculator.calculateAcquiredCfu(subjects, gradesBySubject);
    } catch (e) {
      print('Errore in returnAcquiredCfu: $e');
      return 0;
    }
  }

  /// Calcola la proiezione del voto di laurea (base 110 + punti bonus lode)
  Future<String> returnDegreePrediction({
    double lodeNumericValue = 30.0,
    double lodeDegreeBonus = 0.0,
  }) async {
    final weightedAvgStr =
        await returnWeightedAverage(lodeNumericValue: lodeNumericValue);
    final double? weightedAvg = double.tryParse(weightedAvgStr);
    if (weightedAvg == null) return 'N/A';

    final allGrades = <Grade>[];
    if (lodeDegreeBonus > 0) {
      final subjects = await listSubjectsFull();
      for (final s in subjects) {
        allGrades.addAll(await listGrades(s.subjectName));
      }
    }

    final prediction = GradeCalculator.calculateDegreePrediction(
      weightedAverage: weightedAvg,
      grades: allGrades,
      lodeDegreeBonus: lodeDegreeBonus,
    );
    return prediction != null ? prediction.toStringAsFixed(2) : 'N/A';
  }

  /// Restituisce tutti i voti ordinati per data (per calcolare l'andamento della media)
  Future<List<Grade>> getAllGradesSortedByDate() async {
    final db = await database;
    try {
      final maps = await db.query('grades', orderBy: 'date ASC');
      return maps.map((m) => Grade.fromMap(m)).toList();
    } catch (e) {
      print('Errore in getAllGradesSortedByDate: $e');
      return [];
    }
  }

  /// Restituisce la distribuzione dei voti da 18 a 30L per l'Università
  Future<Map<String, int>> getUniversityGradeDistribution() async {
    final db = await database;
    try {
      final List<Map<String, dynamic>> maps = await db.query('grades');
      final grades = maps.map((map) => Grade.fromMap(map)).toList();
      return GradeCalculator.calculateUniversityGradeDistribution(grades);
    } catch (e) {
      print('Errore in getUniversityGradeDistribution: $e');
      return {
        for (var i = 18; i <= 30; i++) '$i': 0,
        '30L': 0,
      };
    }
  }

  /// Aggiunge un nuovo voto restituendo un [GradeOperationResult] esplicito.
  /// In modalità università inserisce il voto solo se per l'insegnamento non esiste già una registrazione.
  Future<GradeOperationResult> addGradeWithResult(
      String subjectName, double grade, int date, double weight, String type,
      {String? note, bool isIdoneita = false}) async {
    final db = await database;
    final subjectUpper = normalizeSubjectName(subjectName);
    try {
      final prefs = await _getSharedPreferences();
      final isUni =
          (prefs.getString('education_mode') ?? 'school') == 'university';

      final gradeObj = Grade(
        subjectName: subjectUpper,
        grade: grade,
        date: date,
        weight: weight,
        type: type,
        note: note,
        isIdoneita: isIdoneita,
      );

      if (isUni && !GradeCalculator.isValidUniversityGrade(gradeObj)) {
        print(
            'Errore in addGradeWithResult: voto universitario non valido (${gradeObj.grade}).');
        return GradeOperationResult.invalidGrade;
      }

      return await db.transaction((txn) async {
        final existingSubject = await txn.query(
          'subject_list',
          columns: ['id'],
          where: 'UPPER(TRIM(subject)) = ?',
          whereArgs: [subjectUpper],
          limit: 1,
        );
        if (existingSubject.isEmpty) {
          print(
              'Errore in addGradeWithResult: materia "$subjectUpper" non trovata in subject_list');
          return GradeOperationResult.subjectNotFound;
        }

        if (isUni) {
          final existingGrades = await txn.query(
            'grades',
            columns: ['id'],
            where: 'UPPER(TRIM(subject_name)) = ?',
            whereArgs: [subjectUpper],
            limit: 1,
          );
          if (existingGrades.isNotEmpty) {
            return GradeOperationResult.alreadyExists;
          }
          await txn.insert(
            'grades',
            gradeObj.toMap()..remove('id'),
            conflictAlgorithm: ConflictAlgorithm.abort,
          );
          return GradeOperationResult.success;
        } else {
          await txn.insert(
            'grades',
            gradeObj.toMap()..remove('id'),
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
          return GradeOperationResult.success;
        }
      });
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) {
        return GradeOperationResult.alreadyExists;
      }
      print('Errore Database in addGradeWithResult: $e');
      return GradeOperationResult.error;
    } catch (e) {
      print('Errore in addGradeWithResult: $e');
      return GradeOperationResult.error;
    }
  }

  Future<bool> addGrade(
      String subjectName, double grade, int date, double weight, String type,
      {String? note, bool isIdoneita = false}) async {
    final result = await addGradeWithResult(
      subjectName,
      grade,
      date,
      weight,
      type,
      note: note,
      isIdoneita: isIdoneita,
    );
    return result == GradeOperationResult.success;
  }

  /// Sostituisce l'esito di un esame universitario ripetuto aggiornando il record esistente.
  Future<GradeOperationResult> replaceUniversityGrade(
    String subjectName,
    double grade,
    int date,
    double weight,
    String type, {
    String? note,
    bool isIdoneita = false,
  }) async {
    final db = await database;
    final subjectUpper = normalizeSubjectName(subjectName);
    try {
      final gradeObj = Grade(
        subjectName: subjectUpper,
        grade: grade,
        date: date,
        weight: weight,
        type: type,
        note: note,
        isIdoneita: isIdoneita,
      );

      if (!GradeCalculator.isValidUniversityGrade(gradeObj)) {
        print(
            'Errore in replaceUniversityGrade: voto universitario non valido (${gradeObj.grade}).');
        return GradeOperationResult.invalidGrade;
      }

      return await db.transaction((txn) async {
        final existingSubject = await txn.query(
          'subject_list',
          columns: ['id'],
          where: 'UPPER(TRIM(subject)) = ?',
          whereArgs: [subjectUpper],
          limit: 1,
        );
        if (existingSubject.isEmpty) {
          return GradeOperationResult.subjectNotFound;
        }

        final existingGrades = await txn.query(
          'grades',
          columns: ['id'],
          where: 'UPPER(TRIM(subject_name)) = ?',
          whereArgs: [subjectUpper],
          orderBy: 'date DESC, id DESC',
        );
        if (existingGrades.isEmpty) {
          return GradeOperationResult.notFound;
        }
        if (existingGrades.length > 1) {
          return GradeOperationResult.ambiguousDuplicates;
        }

        final targetId = existingGrades.first['id'] as int;
        final updateMap = gradeObj.toMap()..remove('id');
        final updated = await txn.update(
          'grades',
          updateMap,
          where: 'id = ?',
          whereArgs: [targetId],
        );
        return updated > 0
            ? GradeOperationResult.success
            : GradeOperationResult.notFound;
      });
    } catch (e) {
      print('Errore in replaceUniversityGrade: $e');
      return GradeOperationResult.error;
    }
  }

  /// Individua eventuali insegnamenti che hanno più di un voto registrato senza eliminare dati.
  Future<Map<String, List<Grade>>> findSubjectsWithMultipleGrades() async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT UPPER(TRIM(subject_name)) AS norm_subject
      FROM grades
      GROUP BY UPPER(TRIM(subject_name))
      HAVING COUNT(*) > 1
    ''');
    final Map<String, List<Grade>> result = {};
    for (final row in rows) {
      final subjectName = row['norm_subject'] as String?;
      if (subjectName == null || subjectName.isEmpty) continue;
      result[subjectName] = await listGrades(subjectName);
    }
    return result;
  }

  Future<void> _createMandatoryPreReconcileBackup() async {
    final dbPath = await getDatabasePath();
    if (!await File(dbPath).exists()) {
      throw FileSystemException(
          'File del database non trovato per il backup preventivo', dbPath);
    }
    final docsDir = await _getDocumentsDirectory();
    final archiveDir = Directory(join(docsDir.path, 'archives'));
    if (!await archiveDir.exists()) {
      await archiveDir.create(recursive: true);
    }
    final ts = DateFormat('yyyyMMdd_HHmmss_SSS').format(DateTime.now());
    final backupPath = join(archiveDir.path, 'pre_reconcile_$ts.sqlite3');
    await exportDatabaseToFile(backupPath);
  }

  /// Mantiene solo il voto [keepGradeId] per un insegnamento universitario, rimuovendo eventuali duplicati legacy.
  /// Crea prima un backup preventivo obbligatorio e verificato; se il backup fallisce, interrompe l'operazione.
  Future<bool> reconcileUniversityDuplicateGrades(
    String subjectName,
    int keepGradeId,
  ) async {
    final db = await database;
    final subjectUpper = normalizeSubjectName(subjectName);
    try {
      await _createMandatoryPreReconcileBackup();

      await db.transaction((txn) async {
        final rows = await txn.query(
          'grades',
          where: 'UPPER(TRIM(subject_name)) = ?',
          whereArgs: [subjectUpper],
        );
        if (rows.isEmpty) {
          throw StateError('Nessun voto trovato per $subjectUpper');
        }

        final grades = rows.map((r) => Grade.fromMap(r)).toList();
        final keepIndex = grades.indexWhere((g) => g.id == keepGradeId);
        if (keepIndex == -1) {
          throw StateError('Voto selezionato non trovato per $subjectUpper');
        }

        final keepGrade = grades[keepIndex];
        final hasValidGrades =
            grades.any(GradeCalculator.isValidUniversityGrade);
        if (hasValidGrades &&
            !GradeCalculator.isValidUniversityGrade(keepGrade)) {
          throw StateError(
            'Impossibile conservare un voto non valido quando esiste almeno un voto valido.',
          );
        }

        await txn.delete(
          'grades',
          where: 'UPPER(TRIM(subject_name)) = ? AND id != ?',
          whereArgs: [subjectUpper, keepGradeId],
        );
        await txn.update(
          'grades',
          {'subject_name': subjectUpper},
          where: 'id = ?',
          whereArgs: [keepGradeId],
        );
      });

      final prefs = await _getSharedPreferences();
      if ((prefs.getString('education_mode') ?? 'school') == 'university') {
        await ensureUniversityUniqueGradeIndex(db);
      }
      return true;
    } catch (e) {
      print('Errore in reconcileUniversityDuplicateGrades: $e');
      return false;
    }
  }

  /// Archivia (via backup obbligatorio verificato) e rimuove eventuali record legacy TUTTI invalidi
  /// per [subjectName], riportando l'insegnamento allo stato "senza voto".
  Future<bool> clearInvalidLegacyGradesForSubject(String subjectName) async {
    final db = await database;
    final subjectUpper = normalizeSubjectName(subjectName);
    try {
      await _createMandatoryPreReconcileBackup();

      await db.transaction((txn) async {
        final rows = await txn.query(
          'grades',
          where: 'UPPER(TRIM(subject_name)) = ?',
          whereArgs: [subjectUpper],
        );
        if (rows.isEmpty) return;

        final grades = rows.map((r) => Grade.fromMap(r)).toList();
        if (grades.any(GradeCalculator.isValidUniversityGrade)) {
          throw StateError(
            'Impossibile rimuovere tutti i voti: esiste almeno un voto valido per $subjectUpper.',
          );
        }

        await txn.delete(
          'grades',
          where: 'UPPER(TRIM(subject_name)) = ?',
          whereArgs: [subjectUpper],
        );
      });

      final prefs = await _getSharedPreferences();
      if ((prefs.getString('education_mode') ?? 'school') == 'university') {
        await ensureUniversityUniqueGradeIndex(db);
      }
      return true;
    } catch (e) {
      print('Errore in clearInvalidLegacyGradesForSubject: $e');
      return false;
    }
  }

  /// Rimuove eventuali record orfani (voti o lezioni associati a materie non presenti in subject_list).
  Future<int> cleanOrphanRecords() async {
    final db = await database;
    return db.transaction((txn) async {
      final deletedGrades = await txn.rawDelete(
        'DELETE FROM grades WHERE subject_name NOT IN (SELECT subject FROM subject_list)',
      );
      final deletedLessons = await txn.rawDelete(
        'DELETE FROM timetable WHERE subject_name NOT IN (SELECT subject FROM subject_list)',
      );
      return deletedGrades + deletedLessons;
    });
  }

  Future<bool> addLesson(Lesson lesson) async {
    final db = await database;
    try {
      final Map<String, dynamic> lessonMap = lesson.toMap();
      lessonMap['subject_name'] =
          (lessonMap['subject_name'] as String).toUpperCase();

      await db.insert(
        'timetable',
        lessonMap..remove('id'),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      return true;
    } catch (e) {
      print('Errore in addLesson: $e');
      return false;
    }
  }

  Future<bool> addCalendarEvent(CalendarEvent event) async {
    final db = await database;
    try {
      await db.insert(
        'calendar_events',
        event.toMap()..remove('id'),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      return true;
    } catch (e) {
      print('Errore in addCalendarEvent: $e');
      return false;
    }
  }

  // ---------- GRADE TYPE ANALYSIS FUNCTIONS ----------

  /// Restituisce la media per tipologia di voto (scritto, orale, pratico, ecc.) per una materia
  Future<Map<String, double>> getAveragesByType(String subject,
      {double lodeNumericValue = 30.0}) async {
    final db = await database;
    try {
      final prefs = await _getSharedPreferences();
      final isUni =
          (prefs.getString('education_mode') ?? 'school') == 'university';

      final List<Map<String, dynamic>> maps = await db.query(
        'grades',
        where: 'UPPER(TRIM(subject_name)) = ?',
        whereArgs: [normalizeSubjectName(subject)],
      );
      final grades = maps.map((m) => Grade.fromMap(m)).toList();

      if (isUni) {
        return GradeCalculator.calculateUniversityAveragesByType(
          grades,
          lodeNumericValue: lodeNumericValue,
        );
      }

      Map<String, double> typeSum = {};
      Map<String, double> typeWeightSum = {};

      for (final g in grades) {
        if (g.weight > 0 && !g.isIdoneita) {
          final normType = g.type.trim();
          if (normType.isEmpty) continue;
          double gradeVal = g.isLode ? lodeNumericValue : g.grade;
          typeSum[normType] =
              (typeSum[normType] ?? 0.0) + (gradeVal * g.weight);
          typeWeightSum[normType] = (typeWeightSum[normType] ?? 0.0) + g.weight;
        }
      }

      Map<String, double> averages = {};
      for (var type in typeSum.keys) {
        final wSum = typeWeightSum[type] ?? 0.0;
        if (wSum > 0) {
          averages[type] = typeSum[type]! / wSum;
        }
      }
      return averages;
    } catch (e) {
      print('Errore in getAveragesByType: $e');
      return {};
    }
  }

  /// Restituisce la media per tipologia di voto per tutte le materie
  Future<Map<String, double>> getOverallAveragesByType(
      {double lodeNumericValue = 30.0}) async {
    final db = await database;
    try {
      final prefs = await _getSharedPreferences();
      final isUni =
          (prefs.getString('education_mode') ?? 'school') == 'university';

      final List<Map<String, dynamic>> maps = await db.query('grades');
      final grades = maps.map((m) => Grade.fromMap(m)).toList();

      if (isUni) {
        return GradeCalculator.calculateUniversityAveragesByType(
          grades,
          lodeNumericValue: lodeNumericValue,
        );
      }

      Map<String, double> typeSum = {};
      Map<String, double> typeWeightSum = {};

      for (final g in grades) {
        if (g.weight > 0 && !g.isIdoneita) {
          final normType = g.type.trim();
          if (normType.isEmpty) continue;
          double gradeVal = g.isLode ? lodeNumericValue : g.grade;
          typeSum[normType] =
              (typeSum[normType] ?? 0.0) + (gradeVal * g.weight);
          typeWeightSum[normType] = (typeWeightSum[normType] ?? 0.0) + g.weight;
        }
      }

      Map<String, double> averages = {};
      for (var type in typeSum.keys) {
        final wSum = typeWeightSum[type] ?? 0.0;
        if (wSum > 0) {
          averages[type] = typeSum[type]! / wSum;
        }
      }
      return averages;
    } catch (e) {
      print('Errore in getOverallAveragesByType: $e');
      return {};
    }
  }

  /// Restituisce il conteggio di voti per tipologia
  Future<Map<String, int>> getGradeCountByType(String? subject) async {
    final db = await database;
    try {
      final prefs = await _getSharedPreferences();
      final isUni =
          (prefs.getString('education_mode') ?? 'school') == 'university';

      final List<Map<String, dynamic>> maps = subject != null
          ? await db.query(
              'grades',
              where: 'UPPER(TRIM(subject_name)) = ?',
              whereArgs: [normalizeSubjectName(subject)],
            )
          : await db.query('grades');
      final allGrades = maps.map((m) => Grade.fromMap(m)).toList();

      final Iterable<Grade> targetGrades;
      if (isUni) {
        final Map<String, List<Grade>> bySubject = {};
        for (final g in allGrades) {
          bySubject
              .putIfAbsent(normalizeSubjectName(g.subjectName), () => [])
              .add(g);
        }
        targetGrades = bySubject.values
            .map(GradeCalculator.selectSingleUniversityGrade)
            .whereType<Grade>();
      } else {
        targetGrades = allGrades;
      }

      Map<String, int> counts = {};
      for (final g in targetGrades) {
        final normType = g.type.trim();
        if (normType.isNotEmpty) {
          counts[normType] = (counts[normType] ?? 0) + 1;
        }
      }
      return counts;
    } catch (e) {
      print('Errore in getGradeCountByType: $e');
      return {};
    }
  }

  // ---------- ACHIEVEMENT FUNCTIONS ----------

  /// Restituisce gli achievement dell'utente
  Future<Map<String, dynamic>> getAchievements() async {
    final db = await database;
    Map<String, dynamic> achievements = {
      'total_grades': 0,
      'perfect_scores': 0, // Voti massimi (10 o max_grade)
      'above_eight': 0, // Voti >= 8
      'subjects_with_objective': 0, // Materie con obiettivo raggiunto
      'best_subject': null,
      'best_average': 0.0,
      'current_streak': 0, // Giorni consecutivi con voti
      'highest_improvement': null, // Materia con maggior miglioramento
    };

    try {
      // Carica max_grade dalle impostazioni
      final prefs = await SharedPreferences.getInstance();
      final maxGrade = prefs.getDouble('max_grade') ?? 10.0;

      // Totale voti
      final totalResult =
          await db.rawQuery('SELECT COUNT(*) as count FROM grades');
      achievements['total_grades'] = totalResult.first['count'] as int;

      // Voti perfetti
      final perfectResult = await db.rawQuery(
          'SELECT COUNT(*) as count FROM grades WHERE grade >= ?', [maxGrade]);
      achievements['perfect_scores'] = perfectResult.first['count'] as int;

      // Voti sopra 8
      final aboveEightResult = await db
          .rawQuery('SELECT COUNT(*) as count FROM grades WHERE grade >= 8.0');
      achievements['above_eight'] = aboveEightResult.first['count'] as int;

      // Materie con obiettivo raggiunto
      final objectivesResult = await objectiveAchievementByPeriod();
      final reachedCount = (objectivesResult.$2['completely reached'] ?? 0) +
          (objectivesResult.$2['reached'] ?? 0);
      achievements['subjects_with_objective'] = reachedCount;

      // Materia migliore
      final bestSubjectResult = await db.rawQuery('''
        SELECT subject_name, SUM(grade * weight) / SUM(weight) AS average_grade
        FROM grades
        GROUP BY subject_name
        ORDER BY average_grade DESC
        LIMIT 1
      ''');
      if (bestSubjectResult.isNotEmpty &&
          bestSubjectResult.first['average_grade'] != null) {
        achievements['best_subject'] =
            bestSubjectResult.first['subject_name'] as String;
        achievements['best_average'] =
            bestSubjectResult.first['average_grade'] as double;
      }

      // Calcola streak (giorni consecutivi con almeno un voto)
      final streakResult = await _calculateStreak();
      achievements['current_streak'] = streakResult;

      return achievements;
    } catch (e) {
      print('Errore in getAchievements: $e');
      return achievements;
    }
  }

  /// Calcola lo streak di giorni consecutivi con voti
  Future<int> _calculateStreak() async {
    final db = await database;

    try {
      final result = await db.rawQuery('''
        SELECT DISTINCT date
        FROM grades
        ORDER BY date DESC
      ''');

      if (result.isEmpty) return 0;

      int streak = 0;
      DateTime? lastDate;

      for (var row in result) {
        final dateInt = row['date'] as int;
        final dateStr = dateInt.toString();
        if (dateStr.length == 8) {
          final date = DateTime.parse(
              '${dateStr.substring(0, 4)}-${dateStr.substring(4, 6)}-${dateStr.substring(6, 8)}');

          if (lastDate == null) {
            // Primo giorno
            final today = DateTime.now();
            final diff = today.difference(date).inDays;
            if (diff > 1) {
              break; // Lo streak è rotto se l'ultimo voto non è oggi o ieri
            }
            streak = 1;
            lastDate = date;
          } else {
            // Controlla se è consecutivo
            final diff = lastDate.difference(date).inDays;
            if (diff == 1) {
              streak++;
              lastDate = date;
            } else {
              break; // Lo streak è rotto
            }
          }
        }
      }

      return streak;
    } catch (e) {
      print('Errore in _calculateStreak: $e');
      return 0;
    }
  }

  // ---------- CALENDAR FUNCTIONS ----------

  /// Restituisce tutti i voti con le loro date per il calendario
  Future<List<Grade>> getGradesForCalendar(
      {DateTime? startDate, DateTime? endDate}) async {
    final db = await database;

    try {
      String query = 'SELECT * FROM grades';
      List<dynamic> args = [];

      if (startDate != null && endDate != null) {
        final startInt = int.parse(DateFormat('yyyyMMdd').format(startDate));
        final endInt = int.parse(DateFormat('yyyyMMdd').format(endDate));
        query += ' WHERE date BETWEEN ? AND ?';
        args = [startInt, endInt];
      }

      query += ' ORDER BY date DESC';

      final result = await db.rawQuery(query, args);
      return result.map((map) => Grade.fromMap(map)).toList();
    } catch (e) {
      print('Errore in getGradesForCalendar: $e');
      return [];
    }
  }

  /// Restituisce i voti per una specifica data
  Future<List<Grade>> getGradesForDate(DateTime date) async {
    final db = await database;
    final dateInt = int.parse(DateFormat('yyyyMMdd').format(date));

    try {
      final result = await db.query(
        'grades',
        where: 'date = ?',
        whereArgs: [dateInt],
        orderBy: 'subject_name ASC',
      );
      return result.map((map) => Grade.fromMap(map)).toList();
    } catch (e) {
      print('Errore in getGradesForDate: $e');
      return [];
    }
  }

  /// Restituisce un riepilogo mensile dei voti
  Future<Map<int, List<Grade>>> getGradesByMonth(int year, int month) async {
    final db = await database;

    try {
      final startDate = DateTime(year, month, 1);
      final endDate = DateTime(year, month + 1, 0); // Ultimo giorno del mese

      final startInt = int.parse(DateFormat('yyyyMMdd').format(startDate));
      final endInt = int.parse(DateFormat('yyyyMMdd').format(endDate));

      final result = await db.query(
        'grades',
        where: 'date BETWEEN ? AND ?',
        whereArgs: [startInt, endInt],
        orderBy: 'date ASC',
      );

      Map<int, List<Grade>> gradesByDay = {};
      for (var map in result) {
        final grade = Grade.fromMap(map);
        final day = grade.dateTime.day;
        if (!gradesByDay.containsKey(day)) {
          gradesByDay[day] = [];
        }
        gradesByDay[day]!.add(grade);
      }

      return gradesByDay;
    } catch (e) {
      print('Errore in getGradesByMonth: $e');
      return {};
    }
  }

  // ---------- UTILITY AND ACHIEVEMENT FUNCTIONS ----------

  int roundCustom(double n) {
    return (n + 0.5).floor();
  }

  Future<String> objectiveAchievementSubjectByPeriod(String subject) async {
    final db = await database;
    final subjectUpper = subject.toUpperCase();

    try {
      final objectiveData = await db.query('subject_list',
          columns: ['objective'],
          where: 'subject = ?',
          whereArgs: [subjectUpper]);
      if (objectiveData.isEmpty || objectiveData.first['objective'] == null) {
        return "not enough data";
      }
      final objective = objectiveData.first['objective'] as double;

      final averageString = await returnAverageByPeriodBis(subjectUpper);
      if (averageString == 'N/A') {
        return "not enough data";
      }
      final average = double.parse(averageString);

      if (average >= objective) {
        return "completely reached";
      }
      if (roundCustom(average) >= objective) {
        return "reached";
      }
      if (average >= objective - 1) {
        return "almost reached";
      }
      return "not reached";
    } catch (e) {
      print("Errore in objectiveAchievementSubjectByPeriod: $e");
      return "error";
    }
  }

  Future<(Map<String, String>, Map<String, int>, int)>
      objectiveAchievementByPeriod() async {
    Map<String, String> resultsBySubject = {};
    Map<String, int> countResult = {
      'completely reached': 0,
      'reached': 0,
      'almost reached': 0,
      'not reached': 0,
      'not enough data': 0,
      'error': 0,
    };

    try {
      final allSubjectsList = await listSubjects();
      final subjectNames = allSubjectsList.map((s) => s.$1).toList();
      final subjectNumber = subjectNames.length;

      for (String subjectName in subjectNames) {
        final status = await objectiveAchievementSubjectByPeriod(subjectName);
        resultsBySubject[subjectName] = status;
        countResult[status] = (countResult[status] ?? 0) + 1;
      }

      return (resultsBySubject, countResult, subjectNumber);
    } catch (e) {
      print("Errore generale in objectiveAchievementByPeriod: $e");
      return (
        <String, String>{},
        countResult..update('error', (v) => v + 1),
        0
      );
    }
  }

  // ---------- INTERNAL HELPERS ----------

  Future<Period?> _getCurrentPeriodDates() async {
    final db = await database;
    try {
      final todayInt = int.parse(DateFormat('yyyyMMdd').format(DateTime.now()));

      final periodsData = await db.query('periods', orderBy: 'name');
      if (periodsData.length < 2) return null;

      final firstPeriod = Period.fromMap(periodsData[0]);
      final secondPeriod = Period.fromMap(periodsData[1]);

      if (firstPeriod.startDate != null &&
          firstPeriod.endDate != null &&
          todayInt >= firstPeriod.startDate! &&
          todayInt <= firstPeriod.endDate!) {
        return firstPeriod;
      }
      if (secondPeriod.startDate != null &&
          secondPeriod.endDate != null &&
          todayInt >= secondPeriod.startDate! &&
          todayInt <= secondPeriod.endDate!) {
        if (firstPeriod.endDate == null ||
            secondPeriod.startDate! > firstPeriod.endDate!) {
          return secondPeriod;
        }
      }

      if (secondPeriod.startDate != null && secondPeriod.endDate != null) {
        return secondPeriod;
      } else if (firstPeriod.startDate != null && firstPeriod.endDate != null) {
        return firstPeriod;
      }

      return null;
    } catch (e) {
      print("Errore nel determinare il periodo corrente: $e");
      return null;
    }
  }

  Future<void> close() async {
    await resetConnections();
    print("Database chiuso.");
  }

  Future<String> archiveAndStartNewYear() async {
    final db = await database;
    try {
      final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final backupName = 'grades_archive_$timestamp.sqlite3';

      final currentDbPath = await getDatabasePath();
      final dbFolder = await getApplicationDocumentsDirectory();
      final archiveFolder = Directory(join(dbFolder.path, 'archives'));
      if (!await archiveFolder.exists()) {
        await archiveFolder.create(recursive: true);
      }
      final backupPath = join(archiveFolder.path, backupName);
      await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
      await File(currentDbPath).copy(backupPath);

      try {
        await _validateBackupFile(backupPath);
      } catch (validationError) {
        final failedBackup = File(backupPath);
        if (await failedBackup.exists()) {
          await failedBackup.delete();
        }
        rethrow;
      }

      // 2. Cancella i dati dell'anno corrente solo dopo verifica integrità backup
      await db.transaction((txn) async {
        await txn.delete('grades');
        await txn.delete('timetable');

        await txn.delete('calendar_events');

        await txn.update('periods', {'start_date': null, 'end_date': null});
      });

      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('first_period_start');
      await prefs.remove('first_period_end');
      await prefs.remove('second_period_start');
      await prefs.remove('second_period_end');

      return 'Anno archiviato con successo! Backup salvato in: $backupName';
    } catch (e) {
      print('Errore durante l\'archiviazione: $e');
      return 'Errore durante l\'archiviazione: $e';
    }
  }

  Future<void> _clearDatabaseTables(Database db) async {
    await db.transaction((txn) async {
      await txn.delete('grades');
      await txn.delete('subject_list');
      await txn.delete('periods');
      await txn.delete('timetable');
      await txn.delete('calendar_events');
      await txn.delete('settings');
      await txn.execute('''
        INSERT OR IGNORE INTO periods (name, start_date, end_date)
        VALUES
        ('first_period', NULL, NULL),
        ('second_period', NULL, NULL)
      ''');
    });
  }

  /// Pulisce solo i dati del database della modalità attualmente attiva
  Future<bool> clearCurrentModeData() async {
    final db = await database;
    try {
      await _clearDatabaseTables(db);
      return true;
    } catch (e) {
      print('Errore in clearCurrentModeData: $e');
      return false;
    }
  }

  /// Pulisce i dati di entrambi i database (Scuola e Università)
  Future<bool> clearAllData() async {
    bool allSuccess = true;
    try {
      await resetConnections();
      final docsDir = await _getDocumentsDirectory();
      for (final dbName in [_schoolDbName, _universityDbName]) {
        final dbPath = join(docsDir.path, dbName);
        if (await File(dbPath).exists()) {
          final db = await _initDatabaseForName(dbName);
          try {
            await _clearDatabaseTables(db);
          } finally {
            await db.close();
          }
        }
      }
      await resetConnections();
    } catch (e) {
      print('Errore in clearAllData: $e');
      allSuccess = false;
    }
    return allSuccess;
  }
}
