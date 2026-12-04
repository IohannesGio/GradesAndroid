import '../database_helper.dart';

/// Pure calculation helpers for school and university averages, CFU, and degree forecasts.
class GradeCalculator {
  const GradeCalculator._();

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
      if (g.weight > 0 && !g.isIdoneita) {
        final gradeValue =
            (lodeNumericValue != null && g.isLode) ? lodeNumericValue : g.grade;
        sum += gradeValue * g.weight;
        weightSum += g.weight;
      }
    }

    if (weightSum <= 0) return null;
    return sum / weightSum;
  }

  /// Computes the CFU-weighted university average across [subjects].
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
      if (grades.isEmpty) continue;

      final subjectAvg = calculateSubjectWeightedAverage(
        grades,
        lodeNumericValue: lodeNumericValue,
      );
      if (subjectAvg != null && s.cfu > 0) {
        totalWeightedSum += subjectAvg * s.cfu;
        totalCfuEvaluated += s.cfu;
      }
    }

    if (totalCfuEvaluated == 0) return null;
    return totalWeightedSum / totalCfuEvaluated;
  }

  /// Computes the university arithmetic average of passed numeric grades (`>= 18`),
  /// excluding `Idoneità` and grades with `weight <= 0`.
  static double? calculateUniversityArithmeticAverage(
    List<Grade> grades, {
    double lodeNumericValue = 30.0,
  }) {
    double totalSum = 0.0;
    int count = 0;

    for (final g in grades) {
      if (g.weight > 0 && !g.isIdoneita && g.grade >= 18) {
        final val = g.isLode ? lodeNumericValue : g.grade;
        totalSum += val;
        count++;
      }
    }

    if (count == 0) return null;
    return totalSum / count;
  }

  /// Computes total acquired CFU from subjects with at least one passing grade (`>= 18` or `Idoneità`).
  static int calculateAcquiredCfu(
    List<Subject> subjects,
    Map<String, List<Grade>> gradesBySubject,
  ) {
    int acquiredCfu = 0;
    for (final s in subjects) {
      final grades = gradesBySubject[s.subjectName] ??
          gradesBySubject[s.subjectName.toUpperCase()] ??
          const <Grade>[];
      if (grades.any((g) => g.isIdoneita || g.grade >= 18)) {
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
  static double? calculateDegreePrediction({
    required double? weightedAverage,
    required Iterable<Grade> grades,
    double lodeDegreeBonus = 0.0,
  }) {
    if (weightedAverage == null) return null;

    double degreeBase = (weightedAverage * 110) / 30;
    if (lodeDegreeBonus > 0) {
      int lodeCount = 0;
      for (final g in grades) {
        if (g.isLode && !g.isIdoneita) {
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
}
