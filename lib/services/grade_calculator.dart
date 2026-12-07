import '../database_helper.dart';

/// Pure calculation helpers for school and university averages, CFU, and degree forecasts.
class GradeCalculator {
  const GradeCalculator._();

  static const double minUniversityGrade = 18.0;
  static const double maxUniversityGrade = 30.0;

  /// Returns `true` when [g] is a valid finite numeric university grade (`18 <= grade <= 30`, `weight > 0`, not `Idoneità`).
  static bool isValidUniversityNumericGrade(Grade g) {
    return !g.isIdoneita &&
        g.grade.isFinite &&
        g.weight.isFinite &&
        g.weight > 0 &&
        g.grade >= minUniversityGrade &&
        g.grade <= maxUniversityGrade;
  }

  /// Returns `true` when [g] is either an `Idoneità` or a valid numeric university grade (`18..30`).
  static bool isValidUniversityGrade(Grade g) {
    return g.isIdoneita || isValidUniversityNumericGrade(g);
  }

  /// Computes the weighted average for a single subject's grades.
  ///
  /// Excludes grades with `weight <= 0` and non-numeric `Idoneità` entries.
  /// When [lodeNumericValue] is provided, `30 e Lode` grades are mapped to it.
  static double? calculateSubjectWeightedAverage(
    List<Grade> grades, {
    double? lodeNumericValue,
  }) {
    double sum = 0.0;
    double weightSum = 0.0;

    for (final g in grades) {
      if (g.weight.isFinite &&
          g.weight > 0 &&
          g.grade.isFinite &&
          !g.isIdoneita) {
        final gradeValue =
            (lodeNumericValue != null && g.isLode) ? lodeNumericValue : g.grade;
        sum += gradeValue * g.weight;
        weightSum += g.weight;
      }
    }

    if (weightSum <= 0) return null;
    return sum / weightSum;
  }

  /// Restituisce l'unico voto valido per un insegnamento universitario:
  /// filtra prima i voti validi (`18..30` o `Idoneità`) e seleziona il più recente per data/id.
  /// Se tutti i record presenti sono invalidi, restituisce `null`.
  static Grade? selectSingleUniversityGrade(List<Grade> grades) {
    final validGrades = grades.where(isValidUniversityGrade).toList();
    if (validGrades.isEmpty) return null;
    Grade best = validGrades.first;
    for (final g in validGrades.skip(1)) {
      if (g.date > best.date ||
          (g.date == best.date && (g.id ?? 0) > (best.id ?? 0))) {
        best = g;
      }
    }
    return best;
  }

  /// Computes the CFU-weighted university average across [subjects].
  /// Uses at most one valid grade per subject and excludes `Idoneità`.
  static double? calculateUniversityWeightedAverage(
    List<Subject> subjects,
    Map<String, List<Grade>> gradesBySubject, {
    double lodeNumericValue = 30.0,
  }) {
    if (subjects.isEmpty) return null;

    double totalWeightedSum = 0.0;
    int totalCfuEvaluated = 0;

    for (final s in subjects) {
      final grades = gradesBySubject[s.subjectName] ??
          gradesBySubject[s.subjectName.toUpperCase()] ??
          const <Grade>[];
      final singleGrade = selectSingleUniversityGrade(grades);
      if (singleGrade == null || !isValidUniversityNumericGrade(singleGrade)) {
        continue;
      }

      final gradeValue =
          singleGrade.isLode ? lodeNumericValue : singleGrade.grade;
      if (s.cfu > 0) {
        totalWeightedSum += gradeValue * s.cfu;
        totalCfuEvaluated += s.cfu;
      }
    }

    if (totalCfuEvaluated == 0) return null;
    return totalWeightedSum / totalCfuEvaluated;
  }

  /// Computes the university arithmetic average using at most one valid grade per subject (`>= 18`),
  /// excluding `Idoneità` and grades with `weight <= 0`.
  static double? calculateUniversityArithmeticAverage(
    List<Grade> grades, {
    double lodeNumericValue = 30.0,
  }) {
    final Map<String, List<Grade>> bySubject = {};
    for (final g in grades) {
      bySubject.putIfAbsent(g.subjectName.toUpperCase(), () => []).add(g);
    }

    double totalSum = 0.0;
    int count = 0;

    for (final subjectGrades in bySubject.values) {
      final g = selectSingleUniversityGrade(subjectGrades);
      if (g != null && isValidUniversityNumericGrade(g)) {
        final val = g.isLode ? lodeNumericValue : g.grade;
        totalSum += val;
        count++;
      }
    }

    if (count == 0) return null;
    return totalSum / count;
  }

  /// Computes total acquired CFU from subjects with `cfu > 0` whose valid grade is passing (`18..30` or `Idoneità`).
  static int calculateAcquiredCfu(
    List<Subject> subjects,
    Map<String, List<Grade>> gradesBySubject,
  ) {
    int acquiredCfu = 0;
    for (final s in subjects) {
      if (s.cfu <= 0) continue;
      final grades = gradesBySubject[s.subjectName] ??
          gradesBySubject[s.subjectName.toUpperCase()] ??
          const <Grade>[];
      final singleGrade = selectSingleUniversityGrade(grades);
      if (singleGrade != null && isValidUniversityGrade(singleGrade)) {
        acquiredCfu += s.cfu;
      }
    }
    return acquiredCfu;
  }

  /// Computes total planned CFU across all [subjects].
  static int calculatePlannedCfu(List<Subject> subjects) {
    int total = 0;
    for (final s in subjects) {
      total += s.cfu;
    }
    return total;
  }

  /// Computes the degree grade prediction on a 110-point scale plus optional lode bonuses.
  /// Counts at most one lode per subject.
  static double? calculateDegreePrediction({
    required double? weightedAverage,
    required Iterable<Grade> grades,
    double lodeDegreeBonus = 0.0,
  }) {
    if (weightedAverage == null) return null;

    double degreeBase = (weightedAverage * 110) / 30;
    if (lodeDegreeBonus > 0) {
      final Map<String, List<Grade>> bySubject = {};
      for (final g in grades) {
        bySubject.putIfAbsent(g.subjectName.toUpperCase(), () => []).add(g);
      }
      int lodeCount = 0;
      for (final subjectGrades in bySubject.values) {
        final g = selectSingleUniversityGrade(subjectGrades);
        if (g != null && isValidUniversityNumericGrade(g) && g.isLode) {
          lodeCount++;
        }
      }
      degreeBase += lodeCount * lodeDegreeBonus;
    }
    return degreeBase;
  }

  /// Computes the school general average as the mean of non-empty subject averages.
  static double? calculateSchoolGeneralAverage(
    List<List<Grade>> gradesPerSubject,
  ) {
    double sum = 0.0;
    int count = 0;
    for (final grades in gradesPerSubject) {
      final avg = calculateSubjectWeightedAverage(grades);
      if (avg != null) {
        sum += avg;
        count++;
      }
    }
    if (count == 0) return null;
    return sum / count;
  }

  /// Computes the school general average using each subject's rounded average.
  static double? calculateSchoolRoundedGeneralAverage(
    List<List<Grade>> gradesPerSubject,
  ) {
    double sum = 0.0;
    int count = 0;
    for (final grades in gradesPerSubject) {
      final avg = calculateSubjectWeightedAverage(grades);
      if (avg != null) {
        sum += avg.roundToDouble();
        count++;
      }
    }
    if (count == 0) return null;
    return sum / count;
  }

  /// Computes the university grade distribution (`18`..`30` and `30L`),
  /// selecting at most one valid numeric grade per subject and excluding `Idoneità`.
  static Map<String, int> calculateUniversityGradeDistribution(
    Iterable<Grade> grades,
  ) {
    final distribution = <String, int>{
      for (var i = 18; i <= 30; i++) '$i': 0,
      '30L': 0,
    };

    final Map<String, List<Grade>> bySubject = {};
    for (final g in grades) {
      bySubject.putIfAbsent(g.subjectName.toUpperCase(), () => []).add(g);
    }

    for (final subjectGrades in bySubject.values) {
      final g = selectSingleUniversityGrade(subjectGrades);
      if (g == null || !isValidUniversityNumericGrade(g)) continue;
      if (g.isLode) {
        distribution['30L'] = (distribution['30L'] ?? 0) + 1;
      } else {
        final key = g.grade.floor().toString();
        if (distribution.containsKey(key)) {
          distribution[key] = (distribution[key] ?? 0) + 1;
        }
      }
    }
    return distribution;
  }

  /// Returns chronologically ordered unique valid numeric university grades (one per subject).
  static List<Grade> selectChronologicalUniversityNumericGrades(
    Iterable<Grade> allGrades,
  ) {
    final Map<String, List<Grade>> bySubject = {};
    for (final g in allGrades) {
      bySubject.putIfAbsent(g.subjectName.toUpperCase(), () => []).add(g);
    }

    final validGrades = <Grade>[];
    for (final subjectGrades in bySubject.values) {
      final single = selectSingleUniversityGrade(subjectGrades);
      if (single != null && isValidUniversityNumericGrade(single)) {
        validGrades.add(single);
      }
    }

    validGrades.sort((a, b) {
      final byDate = a.date.compareTo(b.date);
      if (byDate != 0) return byDate;
      return (a.id ?? 0).compareTo(b.id ?? 0);
    });
    return validGrades;
  }

  /// Computes weighted averages grouped by grade `type` for university mode,
  /// selecting at most one valid numeric grade (`18..30`) per subject.
  static Map<String, double> calculateUniversityAveragesByType(
    Iterable<Grade> grades, {
    double lodeNumericValue = 30.0,
  }) {
    final Map<String, List<Grade>> bySubject = {};
    for (final g in grades) {
      bySubject.putIfAbsent(g.subjectName.toUpperCase(), () => []).add(g);
    }

    final Map<String, double> typeSum = {};
    final Map<String, double> typeWeightSum = {};

    for (final subjectGrades in bySubject.values) {
      final g = selectSingleUniversityGrade(subjectGrades);
      if (g == null || !isValidUniversityNumericGrade(g)) continue;
      final normType = g.type.trim();
      if (normType.isEmpty) continue;
      final gradeVal = g.isLode ? lodeNumericValue : g.grade;
      typeSum[normType] = (typeSum[normType] ?? 0.0) + (gradeVal * g.weight);
      typeWeightSum[normType] = (typeWeightSum[normType] ?? 0.0) + g.weight;
    }

    final Map<String, double> averages = {};
    for (final type in typeSum.keys) {
      final wSum = typeWeightSum[type] ?? 0.0;
      if (wSum > 0) {
        averages[type] = typeSum[type]! / wSum;
      }
    }
    return averages;
  }

  /// Calculates the grade required on the next school assessment of [nextWeight]
  /// to bring the subject's weighted average to [targetObjective].
  /// Returns `null` if [nextWeight] <= 0.
  static double? calculateRequiredGradeForSchoolObjective({
    required List<Grade> grades,
    required double targetObjective,
    double nextWeight = 1.0,
  }) {
    if (nextWeight <= 0) return null;

    double weightedSum = 0.0;
    double weightSum = 0.0;
    for (final g in grades) {
      if (g.weight > 0 && !g.isIdoneita) {
        weightedSum += g.grade * g.weight;
        weightSum += g.weight;
      }
    }

    if (weightSum <= 0) return targetObjective;
    return ((targetObjective * (weightSum + nextWeight)) - weightedSum) /
        nextWeight;
  }
}
