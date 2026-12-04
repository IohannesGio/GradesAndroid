import '../database_helper.dart';

/// Generates RFC 4180 compliant CSV exports for subjects and grades.
class CsvExportService {
  const CsvExportService._();

  static String escapeField(String value) {
    final needsQuotes = value.contains(',') ||
        value.contains('"') ||
        value.contains('\n') ||
        value.contains('\r');
    if (!needsQuotes) return value;
    final escaped = value.replaceAll('"', '""');
    return '"$escaped"';
  }

  static String formatDateInt(int dateInt) {
    final s = dateInt.toString();
    if (s.length != 8) return s;
    return '${s.substring(0, 4)}-${s.substring(4, 6)}-${s.substring(6, 8)}';
  }

  /// Generates a CSV string containing all subjects and their grades.
  static String generateGradesCsv({
    required List<Subject> subjects,
    required Map<String, List<Grade>> gradesBySubject,
    required bool isUniversity,
  }) {
    final buffer = StringBuffer();
    if (isUniversity) {
      buffer.writeln(
        'Insegnamento,CFU,Stato,Voto,Lode,Idoneita,Peso,Tipo,Data,Note',
      );
    } else {
      buffer.writeln('Materia,Obiettivo,Voto,Peso,Tipo,Data,Note');
    }

    for (final subject in subjects) {
      final grades = gradesBySubject[subject.subjectName] ??
          gradesBySubject[subject.subjectName.toUpperCase()] ??
          const <Grade>[];

      if (grades.isEmpty) {
        if (isUniversity) {
          buffer.writeln([
            escapeField(subject.subjectName),
            subject.cfu.toString(),
            escapeField(subject.status),
            '',
            '',
            '',
            '',
            '',
            '',
            '',
          ].join(','));
        } else {
          buffer.writeln([
            escapeField(subject.subjectName),
            subject.objective?.toString() ?? '',
            '',
            '',
            '',
            '',
            '',
          ].join(','));
        }
        continue;
      }

      for (final g in grades) {
        if (isUniversity) {
          buffer.writeln([
            escapeField(subject.subjectName),
            subject.cfu.toString(),
            escapeField(subject.status),
            g.isIdoneita ? '' : g.grade.toString(),
            g.isLode ? 'Si' : 'No',
            g.isIdoneita ? 'Si' : 'No',
            g.weight.toString(),
            escapeField(g.type),
            formatDateInt(g.date),
            escapeField(g.note ?? ''),
          ].join(','));
        } else {
          buffer.writeln([
            escapeField(subject.subjectName),
            subject.objective?.toString() ?? '',
            g.grade.toString(),
            g.weight.toString(),
            escapeField(g.type),
            formatDateInt(g.date),
            escapeField(g.note ?? ''),
          ].join(','));
        }
      }
    }

    return buffer.toString();
  }
}
