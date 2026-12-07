import 'package:flutter_test/flutter_test.dart';
import 'package:grades/database_helper.dart';
import 'package:grades/services/grade_calculator.dart';

void main() {
  group('Grade.isIdoneita Tests', () {
    Grade makeGrade({String? note, double grade = 30.0}) {
      return Grade(
        subjectName: 'TEST',
        grade: grade,
        date: 20260101,
        weight: 1.0,
        type: 'esame',
        note: note,
      );
    }

    test('isIdoneita is true when note contains "Idoneità"', () {
      final g = makeGrade(note: 'Idoneità');
      expect(g.isIdoneita, true);
    });

    test('isIdoneita is true when note starts with "Idoneità - extra text"', () {
      final g = makeGrade(note: 'Idoneità - Lingua Inglese B2');
      expect(g.isIdoneita, true);
    });

    test('isIdoneita is true when note contains "idoneita" (no accent)', () {
      final g = makeGrade(note: 'idoneita');
      expect(g.isIdoneita, true);
    });

    test('isIdoneita is true when note contains "approvato"', () {
      final g = makeGrade(note: 'approvato');
      expect(g.isIdoneita, true);
    });

    test('isIdoneita is false for a normal 30L note', () {
      final g = makeGrade(note: '30L');
      expect(g.isIdoneita, false);
    });

    test('isIdoneita is false for a normal numeric grade with no note', () {
      final g = makeGrade(note: null, grade: 28.0);
      expect(g.isIdoneita, false);
    });

    test('isIdoneita is false for a regular note text', () {
      final g = makeGrade(note: 'Ottimo professore', grade: 25.0);
      expect(g.isIdoneita, false);
    });

    test('isIdoneita is false when note is empty string', () {
      final g = makeGrade(note: '', grade: 27.0);
      expect(g.isIdoneita, false);
    });

    test('isIdoneita is false when note only contains "pass" substring (e.g. ripassato)', () {
      final g = makeGrade(note: 'Ripassato programma completo', grade: 28.0);
      expect(g.isIdoneita, false);
    });

    test('isIdoneita is false when note is "non approvato" or "non idoneo" or "Idoneità non conseguita"', () {
      expect(makeGrade(note: 'non approvato', grade: 17.0).isIdoneita, false);
      expect(makeGrade(note: 'Non idoneo', grade: 17.0).isIdoneita, false);
      expect(makeGrade(note: 'Idoneità non conseguita', grade: 17.0).isIdoneita, false);
      expect(makeGrade(note: 'approvato', grade: 30.0).isIdoneita, true);
    });

    test('structured is_idoneita = 0 from database map overrides any note text', () {
      final g = Grade.fromMap({
        'id': 1,
        'subject_name': 'INGLESE',
        'grade': 17.0,
        'date': 20260101,
        'weight': 1.0,
        'type': 'Esame',
        'note': 'Idoneità non conseguita',
        'is_idoneita': 0,
      });
      expect(g.isIdoneita, false);
    });

    test('isIdoneita is true when structured flag isIdoneita is true regardless of note', () {
      final g = Grade(
        subjectName: 'INGLESE',
        grade: 30.0,
        date: 20260101,
        weight: 1.0,
        type: 'Esame',
        note: '',
        isIdoneita: true,
      );
      expect(g.isIdoneita, true);
    });
  });

  group('Idoneità exclusion from numeric statistics', () {
    test('Idoneità grade should NOT contribute to weighted average', () {
      final subjects = [
        Subject(subjectName: 'MATH', cfu: 6),
        Subject(subjectName: 'ENG', cfu: 3),
      ];
      final gradesBySubject = {
        'MATH': [
          Grade(subjectName: 'MATH', grade: 28.0, date: 20260101, weight: 1.0, type: 'esame'),
        ],
        'ENG': [
          Grade(
            subjectName: 'ENG',
            grade: 30.0,
            date: 20260101,
            weight: 1.0,
            type: 'esame',
            isIdoneita: true,
          ),
        ],
      };

      final avg = GradeCalculator.calculateUniversityWeightedAverage(
        subjects,
        gradesBySubject,
      );
      expect(avg, closeTo(28.0, 0.001));
    });

    test('Idoneità grade SHOULD count as acquired CFU', () {
      final subjects = [
        Subject(subjectName: 'ENG', cfu: 3),
      ];
      final gradesBySubject = {
        'ENG': [
          Grade(
            subjectName: 'ENG',
            grade: 30.0,
            date: 20260101,
            weight: 1.0,
            type: 'esame',
            isIdoneita: true,
          ),
        ],
      };

      final cfu = GradeCalculator.calculateAcquiredCfu(subjects, gradesBySubject);
      expect(cfu, 3);
    });

    test('Idoneità grade should NOT appear in grade distribution', () {
      final grades = [
        Grade(subjectName: 'MATH', grade: 28.0, date: 20260101, weight: 1.0, type: 'esame'),
        Grade(
          subjectName: 'ENG',
          grade: 30.0,
          date: 20260101,
          weight: 1.0,
          type: 'esame',
          isIdoneita: true,
        ),
      ];

      final distribution = GradeCalculator.calculateUniversityGradeDistribution(grades);
      expect(distribution['28'], 1);
      expect(distribution['30'], 0);
      expect(distribution['30L'], 0);
    });
  });
}
