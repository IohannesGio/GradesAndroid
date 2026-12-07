import 'package:flutter/foundation.dart';
import '../database_helper.dart';
import '../services/csv_export_service.dart';
import '../services/pdf_export_service.dart';

/// Repository centralizzato e tipizzato che incapsula l'accesso a `DatabaseHelper`
/// ed espone stato reattivo (dati, caricamento, errori) tramite `ChangeNotifier`.
class GradesRepository extends ChangeNotifier {
  final DatabaseHelper _dbHelper;

  GradesRepository({DatabaseHelper? dbHelper})
      : _dbHelper = dbHelper ?? DatabaseHelper();

  List<Subject> _subjects = [];
  List<Grade> _grades = [];
  List<Lesson> _lessons = [];
  List<CalendarEvent> _events = [];
  List<Period> _periods = [];

  int _loadingCount = 0;
  String? _errorMessage;

  List<Subject> get subjects => List.unmodifiable(_subjects);
  List<String> get subjectNames =>
      List.unmodifiable(_subjects.map((s) => s.subjectName));
  List<Grade> get grades => List.unmodifiable(_grades);
  List<Lesson> get lessons => List.unmodifiable(_lessons);
  List<CalendarEvent> get events => List.unmodifiable(_events);
  List<Period> get periods => List.unmodifiable(_periods);

  bool get isLoading => _loadingCount > 0;
  String? get errorMessage => _errorMessage;

  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      notifyListeners();
    }
  }

  Future<T> _runGuarded<T>(
    Future<T> Function() action, {
    required T fallback,
    bool manageLoading = true,
  }) async {
    if (manageLoading) {
      _loadingCount++;
      _errorMessage = null;
      notifyListeners();
    } else {
      _errorMessage = null;
    }

    try {
      return await action();
    } catch (e) {
      _errorMessage = e.toString();
      if (kDebugMode) {
        print('GradesRepository error: $e');
      }
      return fallback;
    } finally {
      if (manageLoading && _loadingCount > 0) {
        _loadingCount--;
      }
      notifyListeners();
    }
  }

  // ---------- SUBJECTS ----------

  Future<void> loadSubjects() async {
    await _runGuarded<void>(() async {
      _subjects = await _dbHelper.listSubjectsFull();
    }, fallback: null);
  }

  Future<bool> addSubject(
    String name, {
    int cfu = 6,
    String status = 'planned',
  }) async {
    return _runGuarded<bool>(() async {
      final ok = await _dbHelper.addSubject(name, cfu: cfu, status: status);
      if (ok) {
        _subjects = await _dbHelper.listSubjectsFull();
      }
      return ok;
    }, fallback: false);
  }

  Future<bool> renameSubject(String oldName, String newName) async {
    return _runGuarded<bool>(() async {
      final ok = await _dbHelper.renameSubject(oldName, newName);
      if (ok) {
        _subjects = await _dbHelper.listSubjectsFull();
        final oldUpper = oldName.toUpperCase();
        if (_grades.any((g) => g.subjectName == oldUpper)) {
          _grades = await _dbHelper.listGrades(newName);
        }
      }
      return ok;
    }, fallback: false);
  }

  Future<bool> deleteSubject(String name) async {
    return _runGuarded<bool>(() async {
      final ok = await _dbHelper.deleteSubject(name);
      if (ok) {
        _subjects = await _dbHelper.listSubjectsFull();
        _grades = _grades
            .where((g) => g.subjectName != name.toUpperCase())
            .toList();
      }
      return ok;
    }, fallback: false);
  }

  Future<bool> setObjective(String subject, double objective) async {
    return _runGuarded<bool>(() async {
      final ok = await _dbHelper.setObjective(subject, objective);
      if (ok) {
        _subjects = await _dbHelper.listSubjectsFull();
      }
      return ok;
    }, fallback: false, manageLoading: false);
  }

  Future<bool> removeObjective(String subject) async {
    return _runGuarded<bool>(() async {
      final ok = await _dbHelper.removeObjective(subject);
      if (ok) {
        _subjects = await _dbHelper.listSubjectsFull();
      }
      return ok;
    }, fallback: false, manageLoading: false);
  }

  Future<bool> updateSubjectCfu(String subject, int cfu) async {
    return _runGuarded<bool>(() async {
      final ok = await _dbHelper.updateSubjectCfu(subject, cfu);
      if (ok) {
        _subjects = await _dbHelper.listSubjectsFull();
      }
      return ok;
    }, fallback: false, manageLoading: false);
  }

  Future<bool> updateSubjectStatus(String subject, String status) async {
    return _runGuarded<bool>(() async {
      final ok = await _dbHelper.updateSubjectStatus(subject, status);
      if (ok) {
        _subjects = await _dbHelper.listSubjectsFull();
      }
      return ok;
    }, fallback: false, manageLoading: false);
  }

  Future<bool> updateSubjectExamDate(String subject, int? examDate) async {
    return _runGuarded<bool>(() async {
      final ok = await _dbHelper.updateSubjectExamDate(subject, examDate);
      if (ok) {
        _subjects = await _dbHelper.listSubjectsFull();
      }
      return ok;
    }, fallback: false, manageLoading: false);
  }

  // ---------- GRADES ----------

  Future<void> loadGrades(String subject) async {
    await _runGuarded<void>(() async {
      _grades = await _dbHelper.listGrades(subject);
    }, fallback: null);
  }

  Future<GradeOperationResult> addGradeWithResult(
    String subject,
    double grade,
    int date,
    double weight,
    String type, {
    String? note,
    bool isIdoneita = false,
  }) async {
    return _runGuarded<GradeOperationResult>(() async {
      final result = await _dbHelper.addGradeWithResult(
        subject,
        grade,
        date,
        weight,
        type,
        note: note,
        isIdoneita: isIdoneita,
      );
      if (result == GradeOperationResult.success) {
        _grades = await _dbHelper.listGrades(subject);
      }
      return result;
    }, fallback: GradeOperationResult.error);
  }

  Future<bool> addGrade(
    String subject,
    double grade,
    int date,
    double weight,
    String type, {
    String? note,
    bool isIdoneita = false,
  }) async {
    final result = await addGradeWithResult(
      subject,
      grade,
      date,
      weight,
      type,
      note: note,
      isIdoneita: isIdoneita,
    );
    return result == GradeOperationResult.success;
  }

  Future<GradeOperationResult> replaceUniversityGrade(
    String subject,
    double grade,
    int date,
    double weight,
    String type, {
    String? note,
    bool isIdoneita = false,
  }) async {
    return _runGuarded<GradeOperationResult>(() async {
      final result = await _dbHelper.replaceUniversityGrade(
        subject,
        grade,
        date,
        weight,
        type,
        note: note,
        isIdoneita: isIdoneita,
      );
      if (result == GradeOperationResult.success) {
        _grades = await _dbHelper.listGrades(subject);
      }
      return result;
    }, fallback: GradeOperationResult.error);
  }

  Future<bool> reconcileUniversityDuplicateGrades(
    String subject,
    int keepGradeId,
  ) async {
    return _runGuarded<bool>(() async {
      final ok = await _dbHelper.reconcileUniversityDuplicateGrades(
        subject,
        keepGradeId,
      );
      if (ok) {
        _grades = await _dbHelper.listGrades(subject);
      }
      return ok;
    }, fallback: false);
  }

  Future<bool> clearInvalidLegacyGradesForSubject(String subject) async {
    return _runGuarded<bool>(() async {
      final ok = await _dbHelper.clearInvalidLegacyGradesForSubject(subject);
      if (ok) {
        _grades = await _dbHelper.listGrades(subject);
      }
      return ok;
    }, fallback: false);
  }

  Future<bool> editGrade(Map<String, dynamic> data, {String? reloadSubject}) async {
    return _runGuarded<bool>(() async {
      final ok = await _dbHelper.editGrade(data);
      if (ok && reloadSubject != null) {
        _grades = await _dbHelper.listGrades(reloadSubject);
      }
      return ok;
    }, fallback: false);
  }

  Future<bool> deleteGrade(int id, {String? reloadSubject}) async {
    return _runGuarded<bool>(() async {
      final ok = await _dbHelper.deleteGrade(id);
      if (ok) {
        if (reloadSubject != null) {
          _grades = await _dbHelper.listGrades(reloadSubject);
        } else {
          _grades = _grades.where((g) => g.id != id).toList();
        }
      }
      return ok;
    }, fallback: false);
  }

  // ---------- TIMETABLE ----------

  Future<void> loadLessons() async {
    await _runGuarded<void>(() async {
      _lessons = await _dbHelper.getAllLessons();
    }, fallback: null);
  }

  Future<List<Lesson>> getLessonsForDay(int dayOfWeek) async {
    return _runGuarded<List<Lesson>>(
      () => _dbHelper.getLessonsForDay(dayOfWeek),
      fallback: const <Lesson>[],
      manageLoading: false,
    );
  }

  Future<List<Grade>> getGradesForCalendar({
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    return _runGuarded<List<Grade>>(
      () => _dbHelper.getGradesForCalendar(
        startDate: startDate,
        endDate: endDate,
      ),
      fallback: const <Grade>[],
      manageLoading: false,
    );
  }

  Future<bool> addLesson(Lesson lesson) async {
    return _runGuarded<bool>(() async {
      final ok = await _dbHelper.addLesson(lesson);
      if (ok) {
        _lessons = await _dbHelper.getAllLessons();
      }
      return ok;
    }, fallback: false);
  }

  Future<bool> updateLesson(Lesson lesson) async {
    return _runGuarded<bool>(() async {
      final ok = await _dbHelper.updateLesson(lesson);
      if (ok) {
        _lessons = await _dbHelper.getAllLessons();
      }
      return ok;
    }, fallback: false);
  }

  Future<bool> deleteLesson(int id) async {
    return _runGuarded<bool>(() async {
      final ok = await _dbHelper.deleteLesson(id);
      if (ok) {
        _lessons = _lessons.where((l) => l.id != id).toList();
      }
      return ok;
    }, fallback: false);
  }

  // ---------- CALENDAR EVENTS ----------

  Future<void> loadEvents() async {
    await _runGuarded<void>(() async {
      _events = await _dbHelper.getAllCalendarEvents();
    }, fallback: null);
  }

  Future<bool> addCalendarEvent(CalendarEvent event) async {
    return _runGuarded<bool>(() async {
      final ok = await _dbHelper.addCalendarEvent(event);
      if (ok) {
        _events = await _dbHelper.getAllCalendarEvents();
      }
      return ok;
    }, fallback: false);
  }

  Future<bool> updateCalendarEvent(CalendarEvent event) async {
    return _runGuarded<bool>(() async {
      final ok = await _dbHelper.updateCalendarEvent(event);
      if (ok) {
        _events = await _dbHelper.getAllCalendarEvents();
      }
      return ok;
    }, fallback: false);
  }

  Future<bool> deleteCalendarEvent(int id) async {
    return _runGuarded<bool>(() async {
      final ok = await _dbHelper.deleteCalendarEvent(id);
      if (ok) {
        _events = _events.where((e) => e.id != id).toList();
      }
      return ok;
    }, fallback: false);
  }

  // ---------- PERIODS & BACKUP ----------

  Future<void> loadPeriods() async {
    await _runGuarded<void>(() async {
      _periods = await _dbHelper.getPeriods();
    }, fallback: null);
  }

  Future<dynamic> setPeriod(String name, int startDate, int endDate) async {
    return _runGuarded<dynamic>(() async {
      final result = await _dbHelper.setPeriod(name, startDate, endDate);
      if (result == true) {
        _periods = await _dbHelper.getPeriods();
      }
      return result;
    }, fallback: false, manageLoading: false);
  }

  Future<bool> clearAllData() async {
    return _runGuarded<bool>(() async {
      final ok = await _dbHelper.clearAllData();
      if (ok) {
        _subjects = [];
        _grades = [];
        _lessons = [];
        _events = [];
        _periods = await _dbHelper.getPeriods();
      }
      return ok;
    }, fallback: false);
  }

  Future<String> exportGradesCsv({required bool isUniversity}) async {
    return _runGuarded<String>(() async {
      final allSubjects = await _dbHelper.listSubjectsFull();
      final Map<String, List<Grade>> gradesBySubject = {};
      for (final s in allSubjects) {
        gradesBySubject[s.subjectName] = await _dbHelper.listGrades(s.subjectName);
      }
      return CsvExportService.generateGradesCsv(
        subjects: allSubjects,
        gradesBySubject: gradesBySubject,
        isUniversity: isUniversity,
      );
    }, fallback: '');
  }

  Future<Uint8List> exportGradesPdf({
    required bool isUniversity,
    double lodeNumericValue = 30.0,
    double lodeDegreeBonus = 0.0,
  }) async {
    return _runGuarded<Uint8List>(() async {
      final allSubjects = await _dbHelper.listSubjectsFull();
      final Map<String, List<Grade>> gradesBySubject = {};
      for (final s in allSubjects) {
        gradesBySubject[s.subjectName] = await _dbHelper.listGrades(s.subjectName);
      }
      return PdfExportService.generateGradesPdf(
        subjects: allSubjects,
        gradesBySubject: gradesBySubject,
        isUniversity: isUniversity,
        lodeNumericValue: lodeNumericValue,
        lodeDegreeBonus: lodeDegreeBonus,
      );
    }, fallback: Uint8List(0));
  }

  // ---------- QUERIES & ANALYTICS ----------

  int roundCustom(double value) => _dbHelper.roundCustom(value);

  Future<List<(String, String)>> listSubjectsWithObjectives() =>
      _dbHelper.listSubjects();

  Future<List<Grade>> listGradesForSubject(String subject) =>
      _dbHelper.listGrades(subject);

  Future<Subject?> getSubjectDetails(String subjectName) =>
      _dbHelper.getSubjectDetails(subjectName);

  Future<String> returnObjective(String subject) =>
      _dbHelper.returnObjective(subject);

  Future<String> returnAverageByPeriod(
          String subject, int startDate, int endDate) =>
      _dbHelper.returnAverageByPeriod(subject, startDate, endDate);

  Future<String> returnAverageByPeriodBis(String subject) =>
      _dbHelper.returnAverageByPeriodBis(subject);

  Future<List<(String, String)>> returnAveragesByPeriod() =>
      _dbHelper.returnAveragesByPeriod();

  Future<String> returnGeneralAverageByPeriod() =>
      _dbHelper.returnGeneralAverageByPeriod();

  Future<String> returnAverageObjective() =>
      _dbHelper.returnAverageObjective();

  Future<String> returnWeightedAverage({double lodeNumericValue = 30.0}) =>
      _dbHelper.returnWeightedAverage(lodeNumericValue: lodeNumericValue);

  Future<String> returnArithmeticAverage({double lodeNumericValue = 30.0}) =>
      _dbHelper.returnArithmeticAverage(lodeNumericValue: lodeNumericValue);

  Future<int> returnAcquiredCfu() => _dbHelper.returnAcquiredCfu();

  Future<String> returnDegreePrediction({
    double lodeNumericValue = 30.0,
    double lodeDegreeBonus = 0.0,
  }) =>
      _dbHelper.returnDegreePrediction(
        lodeNumericValue: lodeNumericValue,
        lodeDegreeBonus: lodeDegreeBonus,
      );

  Future<Map<String, int>> getUniversityGradeDistribution() =>
      _dbHelper.getUniversityGradeDistribution();

  Future<Map<String, double>> getOverallAveragesByType({
    double lodeNumericValue = 30.0,
  }) =>
      _dbHelper.getOverallAveragesByType(lodeNumericValue: lodeNumericValue);

  Future<Map<String, double>> getAveragesByType(
    String subject, {
    double lodeNumericValue = 30.0,
  }) =>
      _dbHelper.getAveragesByType(subject, lodeNumericValue: lodeNumericValue);

  Future<Map<String, int>> getGradeCountByType(String? subject) =>
      _dbHelper.getGradeCountByType(subject);

  Future<List<Grade>> getAllGradesSortedByDate() =>
      _dbHelper.getAllGradesSortedByDate();

  Future<(List<Map<String, dynamic>>, List<Map<String, dynamic>>)>
      returnAverageByDatePeriod({String? periodName}) =>
          _dbHelper.returnAverageByDatePeriod(periodName: periodName);

  Future<(List<Map<String, dynamic>>, List<Map<String, dynamic>>)>
      returnAverageBySubjectAndPeriod({
    String? periodName,
    required String subjectName,
  }) =>
          _dbHelper.returnAverageBySubjectAndPeriod(
            periodName: periodName,
            subjectName: subjectName,
          );

  Future<Map<int, int>> returnGradeProportionsByPeriod(String period) =>
      _dbHelper.returnGradeProportionsByPeriod(period);

  Future<Map<int, int>> returnGradeProportionsByPeriodAndSubject(
          String period, String subject) =>
      _dbHelper.returnGradeProportionsByPeriodAndSubject(period, subject);

  Future<String> exportDatabase() => _dbHelper.exportDatabase();

  Future<String> importDatabase(String sourcePath) async {
    return _runGuarded<String>(() async {
      final msg = await _dbHelper.importDatabase(sourcePath);
      _subjects = await _dbHelper.listSubjectsFull();
      _grades = [];
      _lessons = await _dbHelper.getAllLessons();
      _events = await _dbHelper.getAllCalendarEvents();
      _periods = await _dbHelper.getPeriods();
      return msg;
    }, fallback: 'Errore durante l\'importazione del database.');
  }

  Future<Map<String, List<Grade>>> findSubjectsWithMultipleGrades() =>
      _dbHelper.findSubjectsWithMultipleGrades();
}
