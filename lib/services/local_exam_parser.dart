class ParsedExamItem {
  String title;
  int cfu;
  bool hasExplicitCfu;
  bool isSelected;

  ParsedExamItem({
    required this.title,
    this.cfu = 6,
    this.hasExplicitCfu = false,
    this.isSelected = true,
  });
}

class LocalExamParser {
  /// Analizza il testo copiato da una pagina web universitaria ed estrae la lista degli esami e i relativi CFU.
  /// Supporta formati di portali universitari italiani (Sapienza, Polimi, UniBo, UniPd, PoliTo, UniNa, UniGe, Esse3, Gomp, Cineca).
  static List<ParsedExamItem> parseText(String rawText) {
    if (rawText.trim().isEmpty) return [];

    final List<ParsedExamItem> results = [];
    final Set<String> addedTitles = {};

    final rawLines = rawText
        .split(RegExp(r'[\r\n]+'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    for (int i = 0; i < rawLines.length; i++) {
      final line = rawLines[i];
      if (_isHeaderOrFooter(line) || _isSsdOnlyLine(line) || _isCfuOnlyLine(line)) {
        continue;
      }

      // 1. Parsing riga singola (tabulare o con CFU sulla stessa riga)
      ParsedExamItem? item = _parseTabularLine(line);
      item ??= _parseStandardLine(line);

      // 2. Se l'esame è valido ma il CFU non è stato trovato, fai lookahead sulle righe adiacenti
      if (item != null && !item.hasExplicitCfu) {
        final lookaheadCfu = _findCfuInSubsequentLines(rawLines, i);
        if (lookaheadCfu != null) {
          item.cfu = lookaheadCfu;
          item.hasExplicitCfu = true;
        }
      }

      if (item != null &&
          item.title.length >= 3 &&
          !addedTitles.contains(item.title.toUpperCase())) {
        addedTitles.add(item.title.toUpperCase());
        results.add(item);
      }
    }

    return results;
  }

  /// Cerca i CFU nelle 4 righe immediatamente successive quando il testo è incollato in colonne multilinea
  static int? _findCfuInSubsequentLines(List<String> lines, int currentIndex) {
    for (int offset = 1; offset <= 4; offset++) {
      if (currentIndex + offset >= lines.length) break;
      final nextLine = lines[currentIndex + offset];

      if (nextLine.contains('|') || _isHeaderOrFooter(nextLine)) break;

      final cfu = _extractCfu(nextLine, allowStandaloneNumber: true);
      if (cfu != null) return cfu;
    }
    return null;
  }

  /// Parser specifico per tabelle universitarie (es. Sapienza, Esse3, Gomp)
  static ParsedExamItem? _parseTabularLine(String line) {
    final parts = line.split('\t').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();

    if (parts.length >= 2 || line.contains('|')) {
      final firstCol = parts.first;

      String? title = _extractTitle(firstCol);
      if (title == null || title.length < 3 || _isHeaderOrFooter(title)) return null;

      int? cfu;
      if (parts.length >= 2) {
        final lastCol = parts.last;
        final cfuMatch = RegExp(r'^(\d{1,2})(?:\.00?)?$').firstMatch(lastCol);
        if (cfuMatch != null) {
          final parsed = int.tryParse(cfuMatch.group(1)!);
          if (parsed != null && parsed > 0 && parsed <= 60) {
            cfu = parsed;
          }
        }
      }

      cfu ??= _extractCfu(line);

      return ParsedExamItem(
        title: _formatTitle(title),
        cfu: cfu ?? 6,
        hasExplicitCfu: cfu != null,
        isSelected: true,
      );
    }
    return null;
  }

  /// Parser per righe di testo standard o elenchi
  static ParsedExamItem? _parseStandardLine(String line) {
    final extractedCfu = _extractCfu(line);
    String? title = _extractTitle(line);

    if (title != null && title.length >= 3) {
      return ParsedExamItem(
        title: _formatTitle(title),
        cfu: extractedCfu ?? 6,
        hasExplicitCfu: extractedCfu != null,
        isSelected: true,
      );
    }
    return null;
  }

  static bool _isHeaderOrFooter(String text) {
    final lower = text.toLowerCase();
    final ignoreKeywords = [
      'insegnamento', 'ssd', 'lingua', 'anno', 'semestre', 'cfu', 'cookie', 'privacy',
      'copyright', 'menu', 'navigazione', 'home', 'contatti', 'cerca', 'login',
      'area riservata', 'anno accademico', 'piano di studi', 'corso di laurea',
      'dipartimento', 'università', 'universita', 'orario lezioni', 'ricevimento',
      'segreteria', 'tutti i diritti riservati', 'pagina', 'gruppo opzionale:',
      'altre attività formative:', 'nel caso in cui lo studente'
    ];
    for (var kw in ignoreKeywords) {
      if (lower == kw || lower.startsWith(kw)) {
        return true;
      }
    }
    return false;
  }

  static bool _isSsdOnlyLine(String text) {
    return RegExp(
      r'^[A-Z]{2,5}(?:-[A-Z]{1,4})?\/\d{2}$',
      caseSensitive: false,
    ).hasMatch(text.trim());
  }

  static bool _isCfuOnlyLine(String text) {
    final trimmed = text.trim();
    return RegExp(
      r'^\d{1,2}(?:\.00?)?(?:\s*(?:cfu|c\.f\.u\.|crediti|credito|ects))?$',
      caseSensitive: false,
    ).hasMatch(trimmed);
  }

  static String _cleanTitleFromCodeAndBracket(String text) {
    String cleaned = text;

    // 1. Rimuovi codice prima del pipe (es. "100938 | " o "AAF1102 | ")
    cleaned = cleaned.replaceAll(RegExp(r'^[A-Z0-9_\-]{2,15}\s*\|\s*'), '');

    // 2. Rimuovi blocchi tra parentesi con CFU/ECTS o SSD (es. "(10 CFU)", "[CHIM/03]", "(9 ECTS)", "(CFU 9)")
    cleaned = cleaned.replaceAll(RegExp(r'\[[^\]]*\]'), '');
    cleaned = cleaned.replaceAll(RegExp(r'\(\s*\d{1,2}(?:\.00?)?\s*(?:cfu|ects|crediti)?(?:\s*[\/\\]\s*\d{1,2}\s*(?:cfu|ects|crediti)?)?\s*\)', caseSensitive: false), '');
    cleaned = cleaned.replaceAll(RegExp(r'\(\s*(?:cfu|ects|crediti)\s*\d{1,2}(?:\.00?)?\s*\)', caseSensitive: false), '');

    // 3. Rimuovi parentesi rimaste vuote "()" o "[]"
    cleaned = cleaned.replaceAll(RegExp(r'[\(\[\{]\s*[\)\]\}]'), '');

    // 4. Rimuovi codici insegnamento ALFANUMERICI CON CIFRA iniziale seguiti da trattino/due punti/spazio (es. "089201 - ", "01QZWPM - ", "IN01112233 ")
    cleaned = cleaned.replaceAll(RegExp(r'^(?:[A-Z0-9]*\d[A-Z0-9]*|[A-Z]{2,4}\/[0-9]{2})\s*[\:\-\–\—\s]\s*'), '');

    // 5. Rimuovi punteggiatura residua
    cleaned = cleaned.replaceAll(RegExp(r'^[\s\:\-\–\—\,\.\;\*\|]+|[\s\:\-\–\—\,\.\;\*\|]+$'), '').trim();

    return cleaned;
  }

  static int? _extractCfu(String text, {bool allowStandaloneNumber = false}) {
    // 1. Pattern: Standalone CFU alla fine della riga tabulata (es. "\t6", "\t12", "\t6.00")
    final RegExp tabEndPattern = RegExp(r'\t\s*(\d{1,2})(?:\.00?)?\s*$');
    final tabMatch = tabEndPattern.firstMatch(text);
    if (tabMatch != null) {
      final val = int.tryParse(tabMatch.group(1)!);
      if (val != null && val > 0 && val <= 60) return val;
    }

    // 2. Pattern: "9 CFU", "6 cfu", "12 crediti", "6 C.F.U.", "10.00 crediti", "10 ECTS"
    final RegExp pattern1 = RegExp(r'(\d{1,2})(?:\.00?)?\s*(?:cfu|c\.f\.u\.|crediti|credito|ects)', caseSensitive: false);
    final match1 = pattern1.firstMatch(text);
    if (match1 != null) {
      final val = int.tryParse(match1.group(1)!);
      if (val != null && val > 0 && val <= 60) return val;
    }

    // 3. Pattern: "CFU: 9", "Crediti: 12", "CFU 9", "ECTS: 6"
    final RegExp pattern2 = RegExp(r'(?:cfu|crediti|ects)\s*[:=\-\s]\s*(\d{1,2})(?:\.00?)?', caseSensitive: false);
    final match2 = pattern2.firstMatch(text);
    if (match2 != null) {
      final val = int.tryParse(match2.group(1)!);
      if (val != null && val > 0 && val <= 60) return val;
    }

    // 4. Pattern: "(6)" o "[9]" o "(6.00)" alla fine della riga
    final RegExp pattern3 = RegExp(r'[\(\[\{]\s*(\d{1,2})(?:\.00?)?\s*[\)\]\}]\s*$');
    final match3 = pattern3.firstMatch(text);
    if (match3 != null) {
      final val = int.tryParse(match3.group(1)!);
      if (val != null && val > 0 && val <= 30) return val;
    }

    // 5. Indicazione esplicita anno/semestre seguita da CFU (es. "... 1º 1º 6") oppure numero decimale ".00" (es. "... 9.00")
    final RegExp yearSemCfuPattern = RegExp(r'\d[º°]\s+(\d{1,2})(?:\.00?)?\s*$');
    final yearSemMatch = yearSemCfuPattern.firstMatch(text);
    if (yearSemMatch != null) {
      final val = int.tryParse(yearSemMatch.group(1)!);
      if (val != null && val > 0 && val <= 30) return val;
    }

    final RegExp decimalCfuPattern = RegExp(r'\b(\d{1,2})\.00?\s*$');
    final decimalMatch = decimalCfuPattern.firstMatch(text);
    if (decimalMatch != null) {
      final val = int.tryParse(decimalMatch.group(1)!);
      if (val != null && val > 0 && val <= 30) return val;
    }

    // 6. Numero isolato su riga dedicata (solo durante il lookahead multilinea)
    if (allowStandaloneNumber) {
      final RegExp standalonePattern = RegExp(r'^\s*(\d{1,2})(?:\.00?)?\s*$');
      final standaloneMatch = standalonePattern.firstMatch(text);
      if (standaloneMatch != null) {
        final val = int.tryParse(standaloneMatch.group(1)!);
        if (val != null && val > 0 && val <= 30) return val;
      }
    }

    return null;
  }

  static String? _extractTitle(String text) {
    // Rimuovi prima le espressioni CFU/ECTS così un numero seguito da "CFU" non viene scambiato per un codice corso
    String cleaned = text
        .replaceAll(RegExp(r'\d{1,2}(?:\.00?)?\s*(?:cfu|c\.f\.u\.|crediti|credito|ects)', caseSensitive: false), '')
        .replaceAll(RegExp(r'(?:cfu|crediti|ects)\s*[:=\-\s]\s*\d{1,2}(?:\.00?)?', caseSensitive: false), '');
    cleaned = _cleanTitleFromCodeAndBracket(cleaned);

    // Rimuovi espressioni dei CFU residue dal titolo
    cleaned = cleaned.replaceAll(RegExp(r'[\(\[\{]\s*\d{1,2}(?:\.00?)?\s*[\)\]\}]'), '');

    // Rimuovi note tra parentesi irrilevanti
    cleaned = cleaned.replaceAll(RegExp(r'[\(\[\{][^\)\]\}]*(?:ssd|anno|semestre|obbligatorio|opzionale|propedeutico)[^\)\]\}]*[\)\]\}]', caseSensitive: false), '');

    // Rimuovi indicazioni di anno/semestre come "1º 1º 6" o "1° 2° 12"
    cleaned = cleaned.replaceAll(RegExp(r'\b(?:\d[º°]\s*)+', caseSensitive: false), '');

    // Rimuovi parole chiave di disturbo ed SSD
    cleaned = cleaned.replaceAll(RegExp(r'\b(?:SSD|MAT\/\d+|INF\/\d+|ING\-INF\/\d+|GEO\/\d+|FIS\/\d+|BIO\/\d+|MED\/\d+|CHIM\/\d+|SECS\-P\/\d+)\b', caseSensitive: false), '');
    cleaned = cleaned.replaceAll(RegExp(r'\b(?:anno\s*\d|primo\s*anno|secondo\s*anno|terzo\s*anno|semestre\s*\d)\b', caseSensitive: false), '');
    cleaned = cleaned.replaceAll(RegExp(r'\b(?:obbligatorio|opzionale|corso|insegnamento|docente\s*:[^\-]+)\b', caseSensitive: false), '');

    // Rimuovi parentesi rimaste vuote "()" o "[]"
    cleaned = cleaned.replaceAll(RegExp(r'[\(\[\{]\s*[\)\]\}]'), '');

    // Rimuovi sequenze di anno/semestre + CFU o decimali ".00" alla fine della riga, senza tagliare numeri parte del titolo (es. "Analisi 1")
    cleaned = cleaned.replaceAll(RegExp(r'\s+\d{1,2}\.00?\s*$'), '');
    cleaned = cleaned.replaceAll(RegExp(r'(?:\b\d[º°]\s*)+\d{1,2}\s*$'), '');

    // Pulizia punteggiatura residua ai bordi
    cleaned = cleaned.replaceAll(RegExp(r'^[\s\:\-\–\—\,\.\;\*\|]+|[\s\:\-\–\—\,\.\;\*\|]+$'), '').trim();

    if (cleaned.length < 3) return null;
    return cleaned;
  }

  static String _formatTitle(String title) {
    if (title.isEmpty) return title;
    final words = title.split(RegExp(r'\s+'));
    final formatted = words.map((w) {
      if (w.isEmpty) return w;
      final lower = w.toLowerCase();
      if (['e', 'ed', 'di', 'del', 'della', 'degli', 'delle', 'per', 'a', 'in', 'con'].contains(lower)) {
        return lower;
      }
      if (RegExp(r'^(?:[IVXLCDM]+|IA|DB|OS|AI|IT|ICT)$').hasMatch(w.toUpperCase())) {
        return w.toUpperCase();
      }
      return w[0].toUpperCase() + w.substring(1).toLowerCase();
    }).join(' ');

    return formatted[0].toUpperCase() + formatted.substring(1);
  }
}
