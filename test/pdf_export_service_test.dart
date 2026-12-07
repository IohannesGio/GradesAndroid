import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:grades/database_helper.dart';
import 'package:grades/services/pdf_export_service.dart';

void main() {
  group('PdfExportService', () {
    test('wraps long university exam names across multiple lines', () {
      const longName =
          'PROGETTAZIONE E SVILUPPO DI SISTEMI DISTRIBUITI AD ALTA AFFIDABILITA E ARCHITETTURE CLOUD NATIVE AVANZATE';
      final subjects = [
        Subject(
          subjectName: longName,
          cfu: 12,
        ),
      ];
      final gradesBySubject = {
        longName: [
          Grade(
            grade: 30,
            subjectName: longName,
            date: 20260615,
            type: 'Esame',
            weight: 1.0,
            note: '30L',
          ),
        ],
      };

      final bytes = PdfExportService.generateGradesPdf(
        subjects: subjects,
        gradesBySubject: gradesBySubject,
        isUniversity: true,
      );

      final pdfText = latin1.decode(bytes);
      expect(pdfText.startsWith('%PDF-1.4'), isTrue);
      expect(pdfText.endsWith('%%EOF'), isTrue);

      // The full exam line must be wrapped into multiple Tj lines, not rendered as a single line.
      final tjLines = RegExp(r'\((.*?)\) Tj')
          .allMatches(pdfText)
          .map((m) => m.group(1) ?? '')
          .toList();
      expect(tjLines.any((line) => line.contains(longName)), isFalse);
      expect(
        tjLines.any((line) => line.contains('PROGETTAZIONE E SVILUPPO')),
        isTrue,
      );
      expect(
        tjLines.any((line) => line.contains('[12 CFU] - 30 e Lode')),
        isTrue,
      );
    });

    test('breaks oversized unbroken tokens without overflowing', () {
      final unbroken = 'A' * 150;
      final subjects = [
        Subject(
          subjectName: unbroken,
          cfu: 6,
        ),
      ];

      final bytes = PdfExportService.generateGradesPdf(
        subjects: subjects,
        gradesBySubject: const {},
        isUniversity: true,
      );

      final pdfText = latin1.decode(bytes);
      final tjLines = RegExp(r'\((.*?)\) Tj')
          .allMatches(pdfText)
          .map((m) => m.group(1) ?? '')
          .toList();

      expect(tjLines.any((line) => line.contains(unbroken)), isFalse);
      expect(tjLines.where((line) => line.contains('AAAA')).length, greaterThan(1));
    });
  });
}
