import 'dart:convert';
import 'dart:typed_data';

import '../database_helper.dart';
import 'grade_calculator.dart';

/// Generates lightweight, standard PDF 1.4 study reports without external dependencies.
class PdfExportService {
  const PdfExportService._();

  static const double _pageWidth = 595.0;
  static const double _leftMargin = 42.0;
  static const double _rightMargin = 42.0;
  static const double _maxContentWidth = _pageWidth - _leftMargin - _rightMargin - 10.0;

  static double _estimateCharWidth(int codeUnit, int fontSize, bool bold) {
    double factor;
    if (codeUnit == 0x20 ||
        codeUnit == 0x21 ||
        codeUnit == 0x27 ||
        codeUnit == 0x28 ||
        codeUnit == 0x29 ||
        codeUnit == 0x2C ||
        codeUnit == 0x2D ||
        codeUnit == 0x2E ||
        codeUnit == 0x2F ||
        codeUnit == 0x3A ||
        codeUnit == 0x3B ||
        codeUnit == 0x49 || // I
        codeUnit == 0x5B ||
        codeUnit == 0x5D ||
        codeUnit == 0x66 || // f
        codeUnit == 0x69 || // i
        codeUnit == 0x6A || // j
        codeUnit == 0x6C || // l
        codeUnit == 0x72 || // r
        codeUnit == 0x74 || // t
        codeUnit == 0x7C) {
      factor = 0.34;
    } else if (codeUnit == 0x4D || // M
        codeUnit == 0x57 || // W
        codeUnit == 0x6D || // m
        codeUnit == 0x77) {
      factor = 0.80;
    } else if (codeUnit >= 0x41 && codeUnit <= 0x5A) {
      factor = 0.72;
    } else {
      factor = 0.56;
    }
    if (bold) {
      factor *= 1.07;
    }
    return factor * fontSize;
  }

  static double _estimateTextWidth(String text, int fontSize, bool bold) {
    double width = 0;
    for (final codeUnit in text.codeUnits) {
      width += _estimateCharWidth(codeUnit, fontSize, bold);
    }
    return width;
  }

  /// Wraps [text] into one or more [_PdfLine]s so it never overflows the A4 page width.
  static void _addWrappedLines(
    List<_PdfLine> target,
    String text, {
    bool bold = false,
    int fontSize = 10,
    String continuationIndent = '    ',
  }) {
    final normalized = text.replaceAll('\r\n', '\n');
    for (final paragraph in normalized.split('\n')) {
      if (paragraph.trim().isEmpty) {
        target.add(_PdfLine('', bold: bold, fontSize: fontSize));
        continue;
      }

      if (_estimateTextWidth(paragraph, fontSize, bold) <= _maxContentWidth) {
        target.add(_PdfLine(paragraph, bold: bold, fontSize: fontSize));
        continue;
      }

      final leadingMatch = RegExp(r'^\s*').firstMatch(paragraph);
      final leading = leadingMatch?.group(0) ?? '';
      final words = paragraph.trim().split(RegExp(r'\s+'));

      var currentLine = leading;
      for (final word in words) {
        final candidate =
            currentLine.trim().isEmpty ? '$leading$word' : '$currentLine $word';
        if (_estimateTextWidth(candidate, fontSize, bold) <= _maxContentWidth) {
          currentLine = candidate;
          continue;
        }

        if (currentLine.trim().isNotEmpty) {
          target.add(_PdfLine(currentLine, bold: bold, fontSize: fontSize));
          currentLine = continuationIndent;
        }

        final withIndent = '$currentLine$word';
        if (_estimateTextWidth(withIndent, fontSize, bold) <= _maxContentWidth) {
          currentLine = withIndent;
        } else {
          // Break single oversized token character-by-character.
          var chunk = currentLine;
          for (final rune in word.runes) {
            final ch = String.fromCharCode(rune);
            if (_estimateTextWidth('$chunk$ch', fontSize, bold) >
                    _maxContentWidth &&
                chunk.trim().isNotEmpty) {
              target.add(_PdfLine(chunk, bold: bold, fontSize: fontSize));
              chunk = '$continuationIndent$ch';
            } else {
              chunk = '$chunk$ch';
            }
          }
          currentLine = chunk;
        }
      }

      if (currentLine.trim().isNotEmpty) {
        target.add(_PdfLine(currentLine, bold: bold, fontSize: fontSize));
      }
    }
  }

  static String _escapePdfText(String input) {
    final normalized = input
        .replaceAll('à', 'a\'')
        .replaceAll('è', 'e\'')
        .replaceAll('é', 'e\'')
        .replaceAll('ì', 'i\'')
        .replaceAll('ò', 'o\'')
        .replaceAll('ù', 'u\'')
        .replaceAll('À', 'A\'')
        .replaceAll('È', 'E\'')
        .replaceAll('É', 'E\'')
        .replaceAll('Ì', 'I\'')
        .replaceAll('Ò', 'O\'')
        .replaceAll('Ù', 'U\'')
        .replaceAll('°', ' ')
        .replaceAll('º', ' ');

    final buffer = StringBuffer();
    for (final codeUnit in normalized.codeUnits) {
      if (codeUnit == 0x5C) {
        buffer.write(r'\\');
      } else if (codeUnit == 0x28) {
        buffer.write(r'\(');
      } else if (codeUnit == 0x29) {
        buffer.write(r'\)');
      } else if (codeUnit >= 32 && codeUnit <= 126) {
        buffer.writeCharCode(codeUnit);
      } else {
        buffer.write(' ');
      }
    }
    return buffer.toString();
  }

  static String _formatDateInt(int dateInt) {
    final s = dateInt.toString();
    if (s.length != 8) return s;
    return '${s.substring(0, 4)}-${s.substring(4, 6)}-${s.substring(6, 8)}';
  }

  /// Generates a PDF 1.4 document bytes containing the study report.
  static Uint8List generateGradesPdf({
    required List<Subject> subjects,
    required Map<String, List<Grade>> gradesBySubject,
    required bool isUniversity,
    double lodeNumericValue = 30.0,
    double lodeDegreeBonus = 0.0,
  }) {
    final lines = <_PdfLine>[];
    _addWrappedLines(
      lines,
      isUniversity
          ? 'GRADES - REPORT CARRIERA UNIVERSITARIA'
          : 'GRADES - REPORT PERCORSO SCOLASTICO',
      bold: true,
      fontSize: 14,
      continuationIndent: '',
    );
    lines.add(const _PdfLine('', fontSize: 10));

    if (isUniversity) {
      final weighted = GradeCalculator.calculateUniversityWeightedAverage(
        subjects,
        gradesBySubject,
        lodeNumericValue: lodeNumericValue,
      );
      final acquiredCfu = GradeCalculator.calculateAcquiredCfu(
        subjects,
        gradesBySubject,
      );
      final plannedCfu = GradeCalculator.calculatePlannedCfu(subjects);
      final allGrades = gradesBySubject.values.expand((e) => e).toList();
      final degreePred = GradeCalculator.calculateDegreePrediction(
        weightedAverage: weighted,
        grades: allGrades,
        lodeDegreeBonus: lodeDegreeBonus,
      );

      _addWrappedLines(
        lines,
        'Media Ponderata: ${weighted?.toStringAsFixed(2) ?? 'N/A'}   |   '
        'CFU Acquisiti: $acquiredCfu / $plannedCfu   |   '
        'Base Laurea: ${degreePred?.toStringAsFixed(2) ?? 'N/A'}/110',
        bold: true,
        fontSize: 10,
        continuationIndent: '',
      );
    } else {
      final perSubject = subjects
          .map((s) => gradesBySubject[s.subjectName] ??
              gradesBySubject[s.subjectName.toUpperCase()] ??
              const <Grade>[])
          .toList();
      final generalAvg = GradeCalculator.calculateSchoolGeneralAverage(perSubject);
      _addWrappedLines(
        lines,
        'Materie: ${subjects.length}   |   Media Generale: ${generalAvg?.toStringAsFixed(2) ?? 'N/A'}',
        bold: true,
        fontSize: 10,
        continuationIndent: '',
      );
    }

    lines.add(const _PdfLine('--------------------------------------------------------------------------------', fontSize: 10));

    for (final subject in subjects) {
      final grades = gradesBySubject[subject.subjectName] ??
          gradesBySubject[subject.subjectName.toUpperCase()] ??
          const <Grade>[];

      if (isUniversity) {
        final single = GradeCalculator.selectSingleUniversityGrade(grades);
        final gradeLabel = single == null
            ? 'Da sostenere'
            : single.isIdoneita
                ? 'Idoneita'
                : single.isLode
                    ? '30 e Lode'
                    : single.grade.toStringAsFixed(0);
        final dateLabel = single != null ? ' (${_formatDateInt(single.date)})' : '';
        _addWrappedLines(
          lines,
          '${subject.subjectName} [${subject.cfu} CFU] - $gradeLabel$dateLabel',
          fontSize: 10,
          continuationIndent: '    ',
        );
      } else {
        final avg = GradeCalculator.calculateSubjectWeightedAverage(grades);
        _addWrappedLines(
          lines,
          '${subject.subjectName} - Media: ${avg?.toStringAsFixed(2) ?? 'N/A'}'
          '${subject.objective != null ? ' (Obiettivo: ${subject.objective})' : ''}',
          bold: true,
          fontSize: 10,
          continuationIndent: '    ',
        );
        for (final g in grades) {
          _addWrappedLines(
            lines,
            '   - ${g.grade} (${g.type}, peso ${g.weight}, ${_formatDateInt(g.date)})'
            '${g.note != null && g.note!.isNotEmpty ? ' - ${g.note}' : ''}',
            fontSize: 9,
            continuationIndent: '     ',
          );
        }
      }
    }

    if (subjects.isEmpty) {
      lines.add(const _PdfLine('Nessun dato registrato.', fontSize: 10));
    }

    // Paginate (~44 lines per A4 portrait page)
    const int maxLinesPerPage = 44;
    final List<List<_PdfLine>> pages = [];
    for (int i = 0; i < lines.length; i += maxLinesPerPage) {
      final end = (i + maxLinesPerPage < lines.length)
          ? i + maxLinesPerPage
          : lines.length;
      pages.add(lines.sublist(i, end));
    }

    return _buildPdfDocument(pages);
  }

  static Uint8List _buildPdfDocument(List<List<_PdfLine>> pages) {
    final objects = <String>[];

    // 1: Catalog, 2: Pages, 3: Helvetica, 4: Helvetica-Bold
    final pageObjIds = <int>[];
    int nextId = 5;
    for (int p = 0; p < pages.length; p++) {
      pageObjIds.add(nextId);
      nextId += 2; // page + content stream
    }

    objects.add('1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n');
    final kidsStr = pageObjIds.map((id) => '$id 0 R').join(' ');
    objects.add(
      '2 0 obj\n<< /Type /Pages /Kids [ $kidsStr ] /Count ${pages.length} >>\nendobj\n',
    );
    objects.add(
      '3 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>\nendobj\n',
    );
    objects.add(
      '4 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >>\nendobj\n',
    );

    for (int p = 0; p < pages.length; p++) {
      final pageId = pageObjIds[p];
      final contentId = pageId + 1;
      final stream = _buildPageStream(pages[p]);
      final streamBytes = latin1.encode(stream);

      objects.add(
        '$pageId 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] '
        '/Resources << /Font << /F1 3 0 R /F2 4 0 R >> >> '
        '/Contents $contentId 0 R >>\nendobj\n',
      );
      objects.add(
        '$contentId 0 obj\n<< /Length ${streamBytes.length} >>\nstream\n$stream\nendstream\nendobj\n',
      );
    }

    final out = BytesBuilder();
    out.add(latin1.encode('%PDF-1.4\n'));

    final offsets = <int>[0]; // object 0 is free
    for (final obj in objects) {
      offsets.add(out.length);
      out.add(latin1.encode(obj));
    }

    final xrefOffset = out.length;
    final xrefBuffer = StringBuffer();
    xrefBuffer.writeln('xref');
    xrefBuffer.writeln('0 ${objects.length + 1}');
    xrefBuffer.writeln('0000000000 65535 f ');
    for (int i = 1; i < offsets.length; i++) {
      xrefBuffer.writeln('${offsets[i].toString().padLeft(10, '0')} 00000 n ');
    }
    xrefBuffer.writeln('trailer');
    xrefBuffer.writeln('<< /Size ${objects.length + 1} /Root 1 0 R >>');
    xrefBuffer.writeln('startxref');
    xrefBuffer.writeln('$xrefOffset');
    xrefBuffer.write('%%EOF');

    out.add(latin1.encode(xrefBuffer.toString()));
    return out.toBytes();
  }

  static String _buildPageStream(List<_PdfLine> pageLines) {
    final sb = StringBuffer();
    sb.writeln('BT');
    double y = 795;
    for (final line in pageLines) {
      final font = line.bold ? '/F2' : '/F1';
      sb.writeln('$font ${line.fontSize} Tf');
      sb.writeln('1 0 0 1 42 ${y.toStringAsFixed(0)} Tm');
      sb.writeln('(${_escapePdfText(line.text)}) Tj');
      y -= line.fontSize + 6;
    }
    sb.write('ET');
    return sb.toString();
  }
}

class _PdfLine {
  final String text;
  final bool bold;
  final int fontSize;

  const _PdfLine(
    this.text, {
    this.bold = false,
    this.fontSize = 10,
  });
}
