import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:grades/database_helper.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory tempDir;
  late DatabaseHelper dbHelper;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('grades_uni_db_test_');
    SharedPreferences.setMockInitialValues({'education_mode': 'university'});
    DatabaseHelper.documentsDirectoryProvider = () async => tempDir;
    DatabaseHelper.sharedPreferencesProvider =
        () => SharedPreferences.getInstance();
    dbHelper = DatabaseHelper();
    await dbHelper.resetConnections();
  });

  tearDown(() async {
    await dbHelper.resetConnections();
    DatabaseHelper.documentsDirectoryProvider = null;
    DatabaseHelper.sharedPreferencesProvider = null;
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('University SQLite Grade Integrity', () {
    test('addGradeWithResult inserts once and returns alreadyExists on duplicate', () async {
      await dbHelper.addSubject('ANALISI', cfu: 12);

      final first = await dbHelper.addGradeWithResult(
        'ANALISI',
        26,
        20260120,
        1.0,
        'scritto + orale',
      );
      expect(first, GradeOperationResult.success);

      final second = await dbHelper.addGradeWithResult(
        'ANALISI',
        30,
        20260220,
        1.0,
        'scritto + orale',
      );
      expect(second, GradeOperationResult.alreadyExists);

      final grades = await dbHelper.listGrades('ANALISI');
      expect(grades.length, 1);
      expect(grades.first.grade, 26);
    });

    test('addGradeWithResult rejects invalid university grades (<18 or >30)', () async {
      await dbHelper.addSubject('FISICA', cfu: 9);

      expect(
        await dbHelper.addGradeWithResult('FISICA', 17, 20260120, 1.0, 'scritto'),
        GradeOperationResult.invalidGrade,
      );
      expect(
        await dbHelper.addGradeWithResult('FISICA', 31, 20260120, 1.0, 'scritto'),
        GradeOperationResult.invalidGrade,
      );
      expect(await dbHelper.listGrades('FISICA'), isEmpty);
    });

    test('replaceUniversityGrade updates existing grade for repeated exam', () async {
      await dbHelper.addSubject('ALGORITMI', cfu: 9);
      await dbHelper.addGradeWithResult('ALGORITMI', 22, 20260115, 1.0, 'scritto');

      final replaced = await dbHelper.replaceUniversityGrade(
        'ALGORITMI',
        29,
        20260610,
        1.0,
        'scritto + orale',
        note: 'Accettato al secondo appello',
      );
      expect(replaced, GradeOperationResult.success);

      final grades = await dbHelper.listGrades('ALGORITMI');
      expect(grades.length, 1);
      expect(grades.first.grade, 29);
      expect(grades.first.date, 20260610);
    });

    test('reconcileUniversityDuplicateGrades refuses invalid grade when valid exists, and succeeds for valid', () async {
      await dbHelper.addSubject('CHIMICA', cfu: 6);
      final db = await dbHelper.database;

      // Drop unique index temporarily to simulate legacy duplicate data.
      await db.execute('DROP INDEX IF EXISTS idx_grades_uni_subject_unique');
      final invalidId = await db.insert('grades', {
        'subject_name': 'CHIMICA',
        'grade': 17.0,
        'date': 20260115,
        'weight': 1.0,
        'type': 'scritto',
        'note': null,
        'is_idoneita': 0,
      });
      final validId = await db.insert('grades', {
        'subject_name': 'CHIMICA',
        'grade': 25.0,
        'date': 20260110,
        'weight': 1.0,
        'type': 'scritto',
        'note': null,
        'is_idoneita': 0,
      });

      // Must refuse keeping 17 when valid 25 exists.
      final badAttempt =
          await dbHelper.reconcileUniversityDuplicateGrades('CHIMICA', invalidId);
      expect(badAttempt, isFalse);
      expect((await dbHelper.listGrades('CHIMICA')).length, 2);

      // Must succeed keeping 25 and remove 17.
      final goodAttempt =
          await dbHelper.reconcileUniversityDuplicateGrades('CHIMICA', validId);
      expect(goodAttempt, isTrue);

      final remaining = await dbHelper.listGrades('CHIMICA');
      expect(remaining.length, 1);
      expect(remaining.first.id, validId);
      expect(remaining.first.grade, 25.0);
    });

    test('school mode still allows multiple grades per subject', () async {
      SharedPreferences.setMockInitialValues({'education_mode': 'school'});
      await dbHelper.resetConnections();

      await dbHelper.addSubject('MATEMATICA');
      expect(
        await dbHelper.addGradeWithResult('MATEMATICA', 7.5, 20260110, 1.0, 'scritto'),
        GradeOperationResult.success,
      );
      expect(
        await dbHelper.addGradeWithResult('MATEMATICA', 8.5, 20260120, 1.0, 'orale'),
        GradeOperationResult.success,
      );

      final grades = await dbHelper.listGrades('MATEMATICA');
      expect(grades.length, 2);
    });

    test('SQLite unique index blocks direct duplicate SQL insert in university mode', () async {
      await dbHelper.addSubject('SISTEMI', cfu: 9);
      await dbHelper.addGradeWithResult('SISTEMI', 28, 20260201, 1.0, 'scritto');

      final db = await dbHelper.database;
      await expectLater(
        () => db.insert('grades', {
          'subject_name': 'SISTEMI',
          'grade': 30.0,
          'date': 20260301,
          'weight': 1.0,
          'type': 'scritto',
          'note': null,
          'is_idoneita': 0,
        }),
        throwsA(isA<DatabaseException>()),
      );
    });

    test('replaceUniversityGrade refuses operation with ambiguousDuplicates when legacy duplicates exist', () async {
      await dbHelper.addSubject('RETI', cfu: 6);
      final db = await dbHelper.database;
      await db.execute('DROP INDEX IF EXISTS idx_grades_uni_subject_unique');
      await db.insert('grades', {
        'subject_name': 'RETI',
        'grade': 25.0,
        'date': 20260110,
        'weight': 1.0,
        'type': 'scritto',
        'note': null,
        'is_idoneita': 0,
      });
      await db.insert('grades', {
        'subject_name': 'RETI',
        'grade': 17.0,
        'date': 20260115,
        'weight': 1.0,
        'type': 'scritto',
        'note': null,
        'is_idoneita': 0,
      });

      final res = await dbHelper.replaceUniversityGrade(
        'RETI',
        29,
        20260201,
        1.0,
        'scritto',
      );
      expect(res, GradeOperationResult.ambiguousDuplicates);
      expect((await dbHelper.listGrades('RETI')).length, 2);
    });

    test('clearInvalidLegacyGradesForSubject backs up and removes all-invalid legacy grades so a new grade can be added', () async {
      await dbHelper.addSubject('LOGICA', cfu: 6);
      final db = await dbHelper.database;
      await db.execute('DROP INDEX IF EXISTS idx_grades_uni_subject_unique');
      await db.insert('grades', {
        'subject_name': 'LOGICA',
        'grade': 16.0,
        'date': 20260110,
        'weight': 1.0,
        'type': 'scritto',
        'note': 'non approvato',
        'is_idoneita': 0,
      });
      await db.insert('grades', {
        'subject_name': 'LOGICA',
        'grade': 17.0,
        'date': 20260115,
        'weight': 1.0,
        'type': 'scritto',
        'note': null,
        'is_idoneita': 0,
      });

      final cleared = await dbHelper.clearInvalidLegacyGradesForSubject('LOGICA');
      expect(cleared, isTrue);
      expect(await dbHelper.listGrades('LOGICA'), isEmpty);

      // Verify pre-reconcile backup was created in archives/
      final archivesDir = Directory('${tempDir.path}${Platform.pathSeparator}archives');
      expect(await archivesDir.exists(), isTrue);
      final backupFiles = await archivesDir.list().toList();
      expect(backupFiles, isNotEmpty);

      // Now adding a valid grade must succeed.
      final added = await dbHelper.addGradeWithResult(
        'LOGICA',
        27,
        20260210,
        1.0,
        'scritto',
      );
      expect(added, GradeOperationResult.success);
    });

    test('legacy mixed-case/untrimmed subject names are detected, blocked from duplicate add, rejected on editGrade, and reconciled', () async {
      await dbHelper.addSubject('ANALISI', cfu: 12);
      final db = await dbHelper.database;
      await db.execute('DROP INDEX IF EXISTS idx_grades_uni_subject_unique');

      final id1 = await db.insert('grades', {
        'subject_name': 'analisi',
        'grade': 26.0,
        'date': 20260110,
        'weight': 1.0,
        'type': 'scritto',
        'note': null,
        'is_idoneita': 0,
      });
      await db.insert('grades', {
        'subject_name': ' ANALISI ',
        'grade': 17.0,
        'date': 20260115,
        'weight': 1.0,
        'type': 'scritto',
        'note': null,
        'is_idoneita': 0,
      });

      final multi = await dbHelper.findSubjectsWithMultipleGrades();
      expect(multi.containsKey('ANALISI'), isTrue);
      expect(multi['ANALISI']!.length, 2);

      expect((await dbHelper.listGrades('analisi')).length, 2);
      expect(
        await dbHelper.addGradeWithResult('analisi', 29, 20260201, 1.0, 'scritto'),
        GradeOperationResult.alreadyExists,
      );

      // editGrade must be rejected while legacy duplicates exist in university mode.
      final editBlocked = await dbHelper.editGrade({
        'grade_id': id1,
        'subject': 'ANALISI',
        'grade': 28.0,
        'date': 20260110,
        'grade_weight': 1.0,
        'type': 'scritto',
      });
      expect(editBlocked, isFalse);

      // Reconcile keeping valid record id1.
      final reconciled =
          await dbHelper.reconcileUniversityDuplicateGrades('analisi', id1);
      expect(reconciled, isTrue);

      final remaining = await dbHelper.listGrades('ANALISI');
      expect(remaining.length, 1);
      expect(remaining.first.subjectName, 'ANALISI');
    });

    test('migration V7 to V8 fixes false-positive is_idoneita on "non approvato" while preserving valid idoneita', () async {
      await dbHelper.resetConnections();
      final uniDbPath = p.join(tempDir.path, 'grades_university.sqlite3');
      if (await File(uniDbPath).exists()) {
        await File(uniDbPath).delete();
      }

      // Create a v7 database manually with a false-positive is_idoneita = 1 record.
      final v7Db = await openDatabase(
        uniDbPath,
        version: 7,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE subject_list (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              subject TEXT UNIQUE,
              objective REAL,
              cfu INTEGER DEFAULT 6,
              status TEXT DEFAULT 'planned',
              exam_date INTEGER
            )
          ''');
          await db.execute('''
            CREATE TABLE grades (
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
          await db.execute('CREATE TABLE settings (id INTEGER PRIMARY KEY AUTOINCREMENT, primary_colour TEXT)');
          await db.execute('CREATE TABLE periods (name TEXT PRIMARY KEY, start_date INTEGER, end_date INTEGER)');
          await db.execute('CREATE TABLE timetable (id INTEGER PRIMARY KEY AUTOINCREMENT, subject_name TEXT, day_of_week INTEGER, start_time TEXT, end_time TEXT, room TEXT, teacher TEXT)');
          await db.execute('CREATE TABLE calendar_events (id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT, description TEXT, date INTEGER, type TEXT, subject TEXT)');
          await db.execute('CREATE TABLE app_metadata (key TEXT PRIMARY KEY, value TEXT NOT NULL)');

          await db.insert('subject_list', {'subject': 'FISICA', 'cfu': 9});
          await db.insert('subject_list', {'subject': 'INGLESE', 'cfu': 3});
          await db.insert('grades', {
            'subject_name': 'FISICA',
            'grade': 17.0,
            'date': 20260110,
            'weight': 1.0,
            'type': 'scritto',
            'note': 'non approvato',
            'is_idoneita': 1,
          });
          await db.insert('grades', {
            'subject_name': 'INGLESE',
            'grade': 30.0,
            'date': 20260112,
            'weight': 1.0,
            'type': 'idoneita',
            'note': 'Idoneità',
            'is_idoneita': 1,
          });
        },
      );
      await v7Db.close();

      // Reopen through DatabaseHelper -> triggers V7->V8 upgrade.
      final fisicaGrades = await dbHelper.listGrades('FISICA');
      final ingleseGrades = await dbHelper.listGrades('INGLESE');
      expect(fisicaGrades.length, 1);
      expect(fisicaGrades.first.isIdoneita, isFalse);
      expect(ingleseGrades.length, 1);
      expect(ingleseGrades.first.isIdoneita, isTrue);
    });
  });
}
