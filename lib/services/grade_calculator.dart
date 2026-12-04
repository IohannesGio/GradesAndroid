import '../database_helper.dart';

class SimulatedExam {
  final String name;
  final int cfu;
  final double grade;
  final bool isLode;

  const SimulatedExam({
    required this.name,
    required this.cfu,
    required this.grade,
    this.isLode = false,
  });
}

class DegreeSimulationResult {
  final double? simulatedWeightedAverage;
  final double? simulatedDegreeBase;
  final double? simulatedDegreeTotal;
  final int totalCfuEvaluated;

  const DegreeSimulationResult({
    required this.simulatedWeightedAverage,
    required this.simulatedDegreeBase,
    required this.simulatedDegreeTotal,
    required this.totalCfuEvaluated,
  });
}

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

  /// Restituisce l'unico voto valido per un insegnamento universitario
  /// (in presenza di più record legacy, seleziona il più recente per data/id).
  static Grade? selectSingleUniversityGrade(List<Grade> grades) {
    if (grades.isEmpty) return null;
    Grade best = grades.first;
    for (final g in grades.skip(1)) {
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
      if (singleGrade == null || singleGrade.isIdoneita || singleGrade.weight <= 0) {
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
      if (g != null && g.weight > 0 && !g.isIdoneita && g.grade >= 18) {
        final val = g.isLode ? lodeNumericValue : g.grade;
        totalSum += val;
        count++;
      }
    }

    if (count == 0) return null;
    return totalSum / count;
  }

  /// Computes total acquired CFU from subjects whose valid grade is passing (`>= 18` or `Idoneità`).
  static int calculateAcquiredCfu(
    List<Subject> subjects,
    Map<String, List<Grade>> gradesBySubject,
  ) {
    int acquiredCfu = 0;
    for (final s in subjects) {
      final grades = gradesBySubject[s.subjectName] ??
          gradesBySubject[s.subjectName.toUpperCase()] ??
          const <Grade>[];
      final singleGrade = selectSingleUniversityGrade(grades);
      if (singleGrade != null && (singleGrade.isIdoneita || singleGrade.grade >= 18)) {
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
        if (g != null && g.isLode && !g.isIdoneita) {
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

  /// Simulates the university weighted average and degree grade including hypothetical [simulatedExams]
  /// and optional [thesisPoints].
  static DegreeSimulationResult simulateDegreeForecast({
    required List<Subject> subjects,
    required Map<String, List<Grade>> gradesBySubject,
    List<SimulatedExam> simulatedExams = const [],
    double lodeNumericValue = 30.0,
    double lodeDegreeBonus = 0.0,
    double thesisPoints = 0.0,
  }) {
    double totalWeightedSum = 0.0;
    int totalCfuEvaluated = 0;
    int lodeCount = 0;

    for (final s in subjects) {
      final grades = gradesBySubject[s.subjectName] ??
          gradesBySubject[s.subjectName.toUpperCase()] ??
          const <Grade>[];
      final singleGrade = selectSingleUniversityGrade(grades);
      if (singleGrade == null || singleGrade.isIdoneita || singleGrade.weight <= 0) {
        continue;
      }
      final gradeValue =
          singleGrade.isLode ? lodeNumericValue : singleGrade.grade;
      if (s.cfu > 0) {
        totalWeightedSum += gradeValue * s.cfu;
        totalCfuEvaluated += s.cfu;
      }
      if (singleGrade.isLode) {
        lodeCount++;
      }
    }

    for (final sim in simulatedExams) {
      if (sim.cfu <= 0) continue;
      final val = sim.isLode ? lodeNumericValue : sim.grade;
      totalWeightedSum += val * sim.cfu;
      totalCfuEvaluated += sim.cfu;
      if (sim.isLode) {
        lodeCount++;
      }
    }

    if (totalCfuEvaluated == 0) {
      return const DegreeSimulationResult(
        simulatedWeightedAverage: null,
        simulatedDegreeBase: null,
        simulatedDegreeTotal: null,
        totalCfuEvaluated: 0,
      );
    }

    final simulatedAvg = totalWeightedSum / totalCfuEvaluated;
    double degreeBase = (simulatedAvg * 110) / 30;
    if (lodeDegreeBonus > 0) {
      degreeBase += lodeCount * lodeDegreeBonus;
    }

    return DegreeSimulationResult(
      simulatedWeightedAverage: simulatedAvg,
      simulatedDegreeBase: degreeBase,
      simulatedDegreeTotal: degreeBase + thesisPoints,
      totalCfuEvaluated: totalCfuEvaluated,
    );
  }

  /// Calculates the required average across [remainingCfu] to reach [targetAverage].
  /// Returns `null` if [remainingCfu] <= 0.
  static double? calculateRequiredAverageForTarget({
    required double currentWeightedAverage,
    required int currentEvaluatedCfu,
    required int remainingCfu,
    required double targetAverage,
  }) {
    if (remainingCfu <= 0) return null;
    if (currentEvaluatedCfu <= 0) return targetAverage;
    final totalCfu = currentEvaluatedCfu + remainingCfu;
    return ((targetAverage * totalCfu) - (currentWeightedAverage * currentEvaluatedCfu)) /
        remainingCfu;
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
