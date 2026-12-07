import 'package:flutter_test/flutter_test.dart';
import 'package:grades/database_helper.dart';
import 'package:grades/services/grade_calculator.dart';

void main() {
  group('GradeCalculator University Validation & Rules', () {
    test('validates numeric grades strictly in [18, 30] and separates Idoneita', () {
      final under = Grade(
        subjectName: 'ANALISI',
        grade: 17,
        date: 20260110,
        weight: 1.0,
        type: 'Esame',
      );
      final minValid = Grade(
        subjectName: 'ANALISI',
        grade: 18,
        date: 20260110,
        weight: 1.0,
        type: 'Esame',
      );
      final maxValid = Grade(
        subjectName: 'ANALISI',
        grade: 30,
        date: 20260110,
        weight: 1.0,
        type: 'Esame',
        note: '30L',
      );
      final over = Grade(
        subjectName: 'ANALISI',
        grade: 31,
        date: 20260110,
        weight: 1.0,
        type: 'Esame',
      );
      final idoneita = Grade(
        subjectName: 'INGLESE',
        grade: 30,
        date: 20260110,
        weight: 1.0,
        type: 'Esame',
        note: 'Idoneità',
      );

      expect(GradeCalculator.isValidUniversityNumericGrade(under), isFalse);
      expect(GradeCalculator.isValidUniversityNumericGrade(minValid), isTrue);
      expect(GradeCalculator.isValidUniversityNumericGrade(maxValid), isTrue);
      expect(GradeCalculator.isValidUniversityNumericGrade(over), isFalse);
      expect(GradeCalculator.isValidUniversityNumericGrade(idoneita), isFalse);

      expect(GradeCalculator.isValidUniversityGrade(under), isFalse);
      expect(GradeCalculator.isValidUniversityGrade(over), isFalse);
      expect(GradeCalculator.isValidUniversityGrade(idoneita), isTrue);
    });

    test('excludes out-of-range grades (<18 or >30) and Idoneita from averages, CFU, and distribution', () {
      final subjects = [
        Subject(subjectName: 'ANALISI', cfu: 12),
        Subject(subjectName: 'FISICA', cfu: 9),
        Subject(subjectName: 'CHIMICA', cfu: 6),
        Subject(subjectName: 'INGLESE', cfu: 3),
      ];
      final gradesBySubject = {
        'ANALISI': [
          Grade(subjectName: 'ANALISI', grade: 17, date: 20260110, weight: 1, type: 'Esame'),
        ],
        'FISICA': [
          Grade(subjectName: 'FISICA', grade: 31, date: 20260115, weight: 1, type: 'Esame'),
        ],
        'CHIMICA': [
          Grade(subjectName: 'CHIMICA', grade: 28, date: 20260120, weight: 1, type: 'Esame'),
        ],
        'INGLESE': [
          Grade(
            subjectName: 'INGLESE',
            grade: 30,
            date: 20260125,
            weight: 1,
            type: 'Esame',
            note: 'Idoneità',
          ),
        ],
      };

      final allGrades = gradesBySubject.values.expand((g) => g).toList();

      expect(
        GradeCalculator.calculateUniversityWeightedAverage(subjects, gradesBySubject),
        closeTo(28.0, 0.001),
      );
      expect(
        GradeCalculator.calculateUniversityArithmeticAverage(allGrades),
        closeTo(28.0, 0.001),
      );
      // Only CHIMICA (6 CFU) and INGLESE Idoneità (3 CFU) count as acquired.
      expect(
        GradeCalculator.calculateAcquiredCfu(subjects, gradesBySubject),
        9,
      );

      final dist = GradeCalculator.calculateUniversityGradeDistribution(allGrades);
      expect(dist['28'], 1);
      expect(dist['30'], 0);
      expect(dist['30L'], 0);
      expect(dist.values.fold<int>(0, (a, b) => a + b), 1);
    });

    test('selects at most one latest grade per subject when legacy duplicates exist', () {
      final subjects = [
        Subject(subjectName: 'ALGORITMI', cfu: 9),
      ];
      final legacyGrades = [
        Grade(id: 1, subjectName: 'ALGORITMI', grade: 20, date: 20260110, weight: 1, type: 'Esame'),
        Grade(id: 2, subjectName: 'ALGORITMI', grade: 30, date: 20260215, weight: 1, type: 'Esame', note: '30L'),
      ];
      final gradesBySubject = {'ALGORITMI': legacyGrades};

      expect(
        GradeCalculator.calculateUniversityWeightedAverage(
          subjects,
          gradesBySubject,
          lodeNumericValue: 30.0,
        ),
        closeTo(30.0, 0.001),
      );
      expect(
        GradeCalculator.calculateUniversityArithmeticAverage(legacyGrades),
        closeTo(30.0, 0.001),
      );
      expect(
        GradeCalculator.calculateAcquiredCfu(subjects, gradesBySubject),
        9,
      );

      final dist = GradeCalculator.calculateUniversityGradeDistribution(legacyGrades);
      expect(dist['20'], 0);
      expect(dist['30L'], 1);

      final chrono = GradeCalculator.selectChronologicalUniversityNumericGrades(legacyGrades);
      expect(chrono.length, 1);
      expect(chrono.first.id, 2);
    });

    test('selects older valid grade when newer legacy record is invalid (<18 or >30)', () {
      final subjects = [
        Subject(subjectName: 'FISICA', cfu: 9),
      ];
      final mixedGrades = [
        Grade(id: 1, subjectName: 'FISICA', grade: 25, date: 20260110, weight: 1, type: 'scritto'),
        Grade(id: 2, subjectName: 'FISICA', grade: 17, date: 20260115, weight: 1, type: 'scritto'),
      ];
      final gradesBySubject = {'FISICA': mixedGrades};

      final selected = GradeCalculator.selectSingleUniversityGrade(mixedGrades);
      expect(selected, isNotNull);
      expect(selected!.id, 1);
      expect(selected.grade, 25);

      expect(
        GradeCalculator.calculateUniversityWeightedAverage(subjects, gradesBySubject),
        closeTo(25.0, 0.001),
      );
      expect(
        GradeCalculator.calculateUniversityArithmeticAverage(mixedGrades),
        closeTo(25.0, 0.001),
      );
      expect(
        GradeCalculator.calculateAcquiredCfu(subjects, gradesBySubject),
        9,
      );

      final avgByType = GradeCalculator.calculateUniversityAveragesByType(mixedGrades);
      expect(avgByType['scritto'], closeTo(25.0, 0.001));
    });

    test('rejects NaN, infinite values, non-positive weights, and non-positive CFU', () {
      final nanGrade = Grade(
        subjectName: 'ANALISI',
        grade: double.nan,
        date: 20260110,
        weight: 1.0,
        type: 'Esame',
      );
      final infWeight = Grade(
        subjectName: 'ANALISI',
        grade: 28,
        date: 20260110,
        weight: double.infinity,
        type: 'Esame',
      );
      final zeroWeight = Grade(
        subjectName: 'ANALISI',
        grade: 28,
        date: 20260110,
        weight: 0.0,
        type: 'Esame',
      );

      expect(GradeCalculator.isValidUniversityNumericGrade(nanGrade), isFalse);
      expect(GradeCalculator.isValidUniversityNumericGrade(infWeight), isFalse);
      expect(GradeCalculator.isValidUniversityNumericGrade(zeroWeight), isFalse);

      final zeroCfuSubjects = [Subject(subjectName: 'ANALISI', cfu: 0)];
      final validMap = {
        'ANALISI': [
          Grade(
            subjectName: 'ANALISI',
            grade: 28,
            date: 20260110,
            weight: 1.0,
            type: 'Esame',
          ),
        ],
      };
      expect(GradeCalculator.calculateAcquiredCfu(zeroCfuSubjects, validMap), 0);
      expect(
        GradeCalculator.calculateUniversityWeightedAverage(zeroCfuSubjects, validMap),
        isNull,
      );
    });
  });
}
