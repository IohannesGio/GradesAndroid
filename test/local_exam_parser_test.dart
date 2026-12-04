import 'package:flutter_test/flutter_test.dart';
import 'package:grades/services/local_exam_parser.dart';

void main() {
  group('LocalExamParser - Supported Portals & Formats', () {
    test('parses Esse3 / Cineca tabular lines with decimal CFU', () {
      const input = '''
Insegnamento\tSSD\tCFU
100938 - ANALISI MATEMATICA 1\tMAT/05\t12.00
100939 - FISICA GENERALE 2\tFIS/01\t9.00
''';

      final items = LocalExamParser.parseText(input);
      expect(items, hasLength(2));

      expect(items[0].title, equals('Analisi Matematica 1'));
      expect(items[0].cfu, equals(12));
      expect(items[0].hasExplicitCfu, isTrue);

      expect(items[1].title, equals('Fisica Generale 2'));
      expect(items[1].cfu, equals(9));
      expect(items[1].hasExplicitCfu, isTrue);
    });

    test('parses Sapienza / Gomp pipe-separated lines', () {
      const input = '''
100938 | Programmazione 1 | 9 CFU
AAF1102 | Lingua Inglese | 3 ECTS
''';

      final items = LocalExamParser.parseText(input);
      expect(items, hasLength(2));

      expect(items[0].title, equals('Programmazione 1'));
      expect(items[0].cfu, equals(9));
      expect(items[0].hasExplicitCfu, isTrue);

      expect(items[1].title, equals('Lingua Inglese'));
      expect(items[1].cfu, equals(3));
      expect(items[1].hasExplicitCfu, isTrue);
    });

    test('parses Polimi / PoliTo format with brackets and codes', () {
      const input = '''
089201 - BASI DI DATI (8 CFU)
01QZWPM - Algoritmi e Strutture Dati [10 ECTS]
''';

      final items = LocalExamParser.parseText(input);
      expect(items, hasLength(2));

      expect(items[0].title, equals('Basi di Dati'));
      expect(items[0].cfu, equals(8));
      expect(items[0].hasExplicitCfu, isTrue);

      expect(items[1].title, equals('Algoritmi e Strutture Dati'));
      expect(items[1].cfu, equals(10));
      expect(items[1].hasExplicitCfu, isTrue);
    });

    test('parses multi-line column layout using lookahead', () {
      const input = '''
Sistemi Operativi
ING-INF/05
9
Architettura degli Elaboratori
6 CFU
''';

      final items = LocalExamParser.parseText(input);
      expect(items, hasLength(2));

      expect(items[0].title, equals('Sistemi Operativi'));
      expect(items[0].cfu, equals(9));
      expect(items[0].hasExplicitCfu, isTrue);

      expect(items[1].title, equals('Architettura degli Elaboratori'));
      expect(items[1].cfu, equals(6));
      expect(items[1].hasExplicitCfu, isTrue);
    });
  });

  group('LocalExamParser - False Positive Prevention & Unknown CFU', () {
    test('does not mistake trailing course number for CFU', () {
      const input = '''
Analisi Matematica 1
Fisica 2
''';

      final items = LocalExamParser.parseText(input);
      expect(items, hasLength(2));

      expect(items[0].title, equals('Analisi Matematica 1'));
      expect(items[0].hasExplicitCfu, isFalse);
      expect(items[0].cfu, equals(6));

      expect(items[1].title, equals('Fisica 2'));
      expect(items[1].hasExplicitCfu, isFalse);
      expect(items[1].cfu, equals(6));
    });

    test('ignores headers, footers, and deduplicates subjects', () {
      const input = '''
Piano di studi
Area riservata
Basi di Dati - 8 CFU
BASI DI DATI (8 CFU)
Copyright Università
''';

      final items = LocalExamParser.parseText(input);
      expect(items, hasLength(1));
      expect(items[0].title, equals('Basi di Dati'));
      expect(items[0].cfu, equals(8));
    });
  });
}
