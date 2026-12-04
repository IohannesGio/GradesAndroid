import 'dart:math';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';
import '../database_helper.dart';
import '../providers/education_mode_provider.dart';
import '../repository/grades_repository.dart';
import '../services/grade_calculator.dart';
import '../utils/grade_colors.dart';
import 'settings_page.dart';

class StatisticsPage extends StatefulWidget {
  const StatisticsPage({super.key});

  @override
  State<StatisticsPage> createState() => _StatisticsPageState();
}

class _StatisticsPageState extends State<StatisticsPage> {
  // — Scuola
  List<Map<String, dynamic>> _historicalOriginalAverages = [];
  List<Map<String, dynamic>> _historicalRoundedAverages = [];
  Map<int, int> _firstPeriodGradeDistribution = {};
  Map<int, int> _secondPeriodGradeDistribution = {};
  Map<String, double> _averagesByType = {};
  Map<String, int> _countsByType = {};
  String? _selectedSubject;
  List<String> _subjectNames = [];

  // — Università
  Map<String, int> _universityGradeDistribution = {};
  String _weightedAverage = 'N/A';
  String _arithmeticAverage = 'N/A';
  int _acquiredCfu = 0;
  String _degreePrediction = 'N/A';
  // Andamento medie nel tempo: liste ordinate per data di {x: esame_n, y: media}
  List<FlSpot> _uniAverageTrend = [];
  List<FlSpot> _uniArithmeticTrend = [];
  List<Subject> _uniSubjects = [];
  Map<String, List<Grade>> _uniGradesBySubject = {};

  bool _isLoading = true;
  double _passingGrade = 6.0;
  double _maxGrade = 10.0;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    final settings = await SettingsPage.loadPassingAndMaxGrades();
    if (!mounted) return;
    final modeProvider = Provider.of<EducationModeProvider>(context, listen: false);
    setState(() {
      _passingGrade = modeProvider.isUniversity ? 18.0 : (settings['passing_grade'] ?? 6.0);
      _maxGrade = modeProvider.isUniversity ? 30.0 : (settings['max_grade'] ?? 10.0);
    });

    if (modeProvider.isUniversity) {
      await _loadUniversityStats();
    } else {
      await _loadSchoolSubjectNames();
    }
  }

  // ─── Università ───────────────────────────────────────────────────────────

  Future<void> _loadUniversityStats() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final modeProvider = Provider.of<EducationModeProvider>(context, listen: false);
      final repo = context.read<GradesRepository>();
      final weightedAvg = await repo.returnWeightedAverage(
        lodeNumericValue: modeProvider.getLodeNumericValue(),
      );
      final arithmeticAvg = await repo.returnArithmeticAverage(
        lodeNumericValue: modeProvider.getLodeNumericValue(),
      );
      final acquiredCfu = await repo.returnAcquiredCfu();
      final degreePred = await repo.returnDegreePrediction(
        lodeNumericValue: modeProvider.getLodeNumericValue(),
        lodeDegreeBonus: modeProvider.lodeRule == 'bonus_degree_0_5'
            ? modeProvider.lodeDegreeBonus
            : 0.0,
      );
      final distribution = await repo.getUniversityGradeDistribution();
      final averagesByType = await repo.getOverallAveragesByType(
        lodeNumericValue: modeProvider.getLodeNumericValue(),
      );
      final countsByType = await repo.getGradeCountByType(null);

      // Calcola andamento media ponderata ed aritmetica nel tempo
      final List<FlSpot> weightedSpots = [];
      final List<FlSpot> arithmeticSpots = [];
      await repo.loadSubjects();
      final fullSubjects = repo.subjects;
      final Map<String, int> subjectCfuMap = {
        for (var s in fullSubjects) s.subjectName.toUpperCase(): s.cfu
      };

      final allGrades = await repo.getAllGradesSortedByDate();
      final lodeVal = modeProvider.getLodeNumericValue();
      double runningWeightedSum = 0;
      double runningWeight = 0;
      double runningArithmeticSum = 0;
      int examIndex = 0;

      for (final g in allGrades) {
        if (!g.isIdoneita && g.grade >= 18) {
          final cfu = subjectCfuMap[g.subjectName.toUpperCase()] ?? 6;
          if (cfu <= 0) continue;
          final val = g.isLode ? lodeVal : g.grade;
          runningWeightedSum += val * cfu;
          runningWeight += cfu;
          runningArithmeticSum += val;
          examIndex++;
          weightedSpots.add(FlSpot(examIndex.toDouble(), runningWeightedSum / runningWeight));
          arithmeticSpots.add(FlSpot(examIndex.toDouble(), runningArithmeticSum / examIndex));
        }
      }

      final Map<String, List<Grade>> gradesBySubject = {};
      for (final g in allGrades) {
        gradesBySubject.putIfAbsent(g.subjectName.toUpperCase(), () => []).add(g);
      }

      if (mounted) {
        setState(() {
          _weightedAverage = weightedAvg;
          _arithmeticAverage = arithmeticAvg;
          _acquiredCfu = acquiredCfu;
          _degreePrediction = degreePred;
          _universityGradeDistribution = distribution;
          _averagesByType = averagesByType;
          _countsByType = countsByType;
          _uniAverageTrend = weightedSpots;
          _uniArithmeticTrend = arithmeticSpots;
          _uniSubjects = fullSubjects;
          _uniGradesBySubject = gradesBySubject;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Errore nel caricamento dati università: $e';
          _isLoading = false;
        });
      }
    }
  }

  // ─── Scuola ───────────────────────────────────────────────────────────────

  Future<void> _loadSchoolSubjectNames() async {
    try {
      final repo = context.read<GradesRepository>();
      await repo.loadSubjects();
      setState(() {
        _subjectNames = List<String>.from(repo.subjectNames);
        _subjectNames.insert(0, 'Tutte le materie');
        _selectedSubject = _subjectNames.first;
      });
      await _loadSchoolChartData();
    } catch (e) {
      setState(() {
        _errorMessage = 'Errore nel caricamento delle materie: $e';
        _isLoading = false;
      });
    }
  }

  Future<void> _loadSchoolChartData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _historicalOriginalAverages = [];
      _historicalRoundedAverages = [];
      _firstPeriodGradeDistribution = {};
      _secondPeriodGradeDistribution = {};
      _averagesByType = {};
      _countsByType = {};
    });

    try {
      final repo = context.read<GradesRepository>();
      final (
        List<Map<String, dynamic>>,
        List<Map<String, dynamic>>
      ) firstPeriodAverages;
      final (
        List<Map<String, dynamic>>,
        List<Map<String, dynamic>>
      ) secondPeriodAverages;

      if (_selectedSubject == 'Tutte le materie') {
        firstPeriodAverages =
            await repo.returnAverageByDatePeriod(periodName: 'first_period');
        secondPeriodAverages =
            await repo.returnAverageByDatePeriod(periodName: 'second_period');
      } else {
        firstPeriodAverages = await repo.returnAverageBySubjectAndPeriod(
            periodName: 'first_period', subjectName: _selectedSubject!);
        secondPeriodAverages = await repo.returnAverageBySubjectAndPeriod(
            periodName: 'second_period', subjectName: _selectedSubject!);
      }

      final Map<int, int> firstCounts;
      final Map<int, int> secondCounts;

      if (_selectedSubject == 'Tutte le materie') {
        firstCounts =
            await repo.returnGradeProportionsByPeriod('first_period');
        secondCounts =
            await repo.returnGradeProportionsByPeriod('second_period');
      } else {
        firstCounts = await repo.returnGradeProportionsByPeriodAndSubject(
            'first_period', _selectedSubject!);
        secondCounts = await repo.returnGradeProportionsByPeriodAndSubject(
            'second_period', _selectedSubject!);
      }

      List<Map<String, dynamic>> combined = [];
      for (var d in firstPeriodAverages.$1) {
        combined.add({...d, 'period': 'first_period', 'type': 'original'});
      }
      for (var d in firstPeriodAverages.$2) {
        combined.add({...d, 'period': 'first_period', 'type': 'rounded'});
      }
      for (var d in secondPeriodAverages.$1) {
        combined.add({...d, 'period': 'second_period', 'type': 'original'});
      }
      for (var d in secondPeriodAverages.$2) {
        combined.add({...d, 'period': 'second_period', 'type': 'rounded'});
      }
      combined.sort((a, b) => (a['date'] as int).compareTo(b['date'] as int));

      final Map<String, double> averagesByType;
      final Map<String, int> countsByType;

      if (_selectedSubject == 'Tutte le materie') {
        averagesByType = await repo.getOverallAveragesByType();
        countsByType = await repo.getGradeCountByType(null);
      } else {
        averagesByType = await repo.getAveragesByType(_selectedSubject!);
        countsByType = await repo.getGradeCountByType(_selectedSubject);
      }

      setState(() {
        _historicalOriginalAverages =
            combined.where((d) => d['type'] == 'original').toList();
        _historicalRoundedAverages =
            combined.where((d) => d['type'] == 'rounded').toList();
        _firstPeriodGradeDistribution = firstCounts;
        _secondPeriodGradeDistribution = secondCounts;
        _averagesByType = averagesByType;
        _countsByType = countsByType;
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Errore nel caricamento dei dati: $e';
          _isLoading = false;
        });
      }
    }
  }

  // ─── Widget: Università ───────────────────────────────────────────────────

  Widget _buildStatCard(String label, String value, {Color? customColor}) {
    Color getColorForValue(String label, String value) {
      if (customColor != null) return customColor.withValues(alpha: 0.2);
      if (label == 'Obiettivo' || label.contains('CFU')) {
        return GradeColors.cfuBackground;
      }
      return GradeColors.background(value, passingGrade: _passingGrade);
    }

    Color getTextColorForBackground(String label, String value) {
      if (customColor != null) return customColor;
      if (label == 'Obiettivo' || label.contains('CFU')) {
        return GradeColors.cfuForeground;
      }
      return GradeColors.foreground(value, passingGrade: _passingGrade);
    }

    return Expanded(
      child: Card(
        elevation: 1,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: Theme.of(context).textTheme.labelMedium),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                decoration: BoxDecoration(
                  color: customColor != null
                      ? customColor.withValues(alpha: 0.2)
                      : getColorForValue(label, value),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  value,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: customColor ?? getTextColorForBackground(label, value),
                  ),
                ),
              )
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUniSummaryCards(EducationModeProvider modeProvider) {
    return Column(
      children: [
        Row(
          children: [
            _buildStatCard('Media Ponderata', _weightedAverage),
            _buildStatCard('Media Aritmetica', _arithmeticAverage),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _buildStatCard('CFU Acquisiti', '$_acquiredCfu CFU'),
            _buildStatCard('Voto Laurea', '$_degreePrediction/110', customColor: Colors.purple),
          ],
        ),
      ],
    );
  }

  Widget _buildUniAverageTrendChart() {
    if (_uniAverageTrend.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Text(
            'Nessun esame con voto numerico registrato per tracciare l\'andamento.',
            style: TextStyle(color: Theme.of(context).disabledColor),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    // Calcola il range Y in base ai punti per un grafico bilanciato ed elegante
    final allY = [..._uniAverageTrend.map((e) => e.y), ..._uniArithmeticTrend.map((e) => e.y)];
    double minVal = allY.reduce(min);
    double maxVal = allY.reduce(max);
    double minY = max(18.0, (minVal - 1.0).floorToDouble());
    double maxY = min(31.0, (maxVal + 1.0).ceilToDouble());
    if (minY >= maxY) maxY = minY + 2.0;

    final primaryColor = Theme.of(context).colorScheme.primary;
    final secondaryColor = Colors.teal;

    return Column(
      children: [
        AspectRatio(
          aspectRatio: 1.6,
          child: Padding(
            padding: const EdgeInsets.only(right: 18, left: 8, top: 24, bottom: 12),
            child: LineChart(
              LineChartData(
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => Colors.black87,
                    getTooltipItems: (touchedSpots) {
                      return touchedSpots.map((spot) {
                        final isWeighted = spot.bar.color == primaryColor;
                        final label = isWeighted ? 'Ponderata' : 'Aritmetica';
                        return LineTooltipItem(
                          '$label: ${spot.y.toStringAsFixed(2)}',
                          TextStyle(
                            color: isWeighted ? Colors.lightBlueAccent : Colors.tealAccent,
                            fontWeight: FontWeight.bold,
                          ),
                        );
                      }).toList();
                    },
                  ),
                ),
                gridData: const FlGridData(show: true),
                titlesData: FlTitlesData(
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      interval: 1,
                      getTitlesWidget: (value, meta) {
                        final idx = value.toInt();
                        if (idx < 1 || idx > _uniAverageTrend.length) {
                          return const SizedBox.shrink();
                        }
                        return SideTitleWidget(
                          meta: meta,
                          space: 4,
                          child: Text(
                            '#$idx',
                            style: const TextStyle(fontSize: 10),
                          ),
                        );
                      },
                    ),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 32,
                      getTitlesWidget: (value, meta) {
                        return Text(
                          value.toStringAsFixed(1),
                          style: const TextStyle(fontSize: 10),
                        );
                      },
                    ),
                  ),
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                ),
                borderData: FlBorderData(
                  show: true,
                  border: Border.all(color: const Color(0xff37434d), width: 1),
                ),
                minX: 1,
                maxX: max(1, _uniAverageTrend.length.toDouble()),
                minY: minY,
                maxY: maxY,
                lineBarsData: [
                  LineChartBarData(
                    spots: _uniAverageTrend,
                    isCurved: true,
                    color: primaryColor,
                    barWidth: 3,
                    isStrokeCapRound: true,
                    dotData: const FlDotData(show: true),
                    belowBarData: BarAreaData(
                      show: true,
                      color: primaryColor.withValues(alpha: 0.10),
                    ),
                  ),
                  LineChartBarData(
                    spots: _uniArithmeticTrend,
                    isCurved: true,
                    color: secondaryColor,
                    barWidth: 3,
                    isStrokeCapRound: true,
                    dotData: const FlDotData(show: true),
                    belowBarData: BarAreaData(
                      show: false,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _buildLegendRow(primaryColor, 'Media Ponderata'),
            const SizedBox(width: 24),
            _buildLegendRow(secondaryColor, 'Media Aritmetica'),
          ],
        ),
      ],
    );
  }



  Widget _buildUniversityGradeDistributionChart() {
    final keys = [
      '18', '19', '20', '21', '22', '23', '24', '25',
      '26', '27', '28', '29', '30', '30L'
    ];

    int maxCount = 0;
    for (var k in keys) {
      final cnt = _universityGradeDistribution[k] ?? 0;
      if (cnt > maxCount) maxCount = cnt;
    }
    // Se tutti i voti sono 0, mostra un grafico vuoto con maxY = 1
    final double maxY = maxCount == 0 ? 1.0 : (maxCount + 1).toDouble();

    final barGroups = List.generate(keys.length, (i) {
      final key = keys[i];
      final count = _universityGradeDistribution[key] ?? 0;
      return BarChartGroupData(
        x: i,
        barRods: [
          BarChartRodData(
            toY: count.toDouble(),
            color: key == '30L' ? Colors.amber[700] : Colors.blueAccent,
            width: 14,
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(4)),
          ),
        ],
      );
    });

    return AspectRatio(
      aspectRatio: 1.6,
      child: Padding(
        padding:
            const EdgeInsets.only(right: 18, left: 8, top: 24, bottom: 12),
        child: BarChart(
          BarChartData(
            barGroups: barGroups,
            barTouchData: BarTouchData(
              touchTooltipData: BarTouchTooltipData(
                getTooltipColor: (_) => Colors.black87,
                getTooltipItem: (g, gi, r, ri) => BarTooltipItem(
                  '${keys[g.x]}: ${r.toY.toInt()}',
                  const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold),
                ),
              ),
            ),
            gridData: const FlGridData(show: true),
            titlesData: FlTitlesData(
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 28,
                  getTitlesWidget: (v, m) => Text(
                    v.toInt().toString(),
                    style: const TextStyle(fontSize: 10),
                  ),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 28,
                  interval: 1,
                  getTitlesWidget: (v, m) {
                    final idx = v.toInt();
                    if (idx < 0 || idx >= keys.length) {
                      return const SizedBox.shrink();
                    }
                    return SideTitleWidget(
                      meta: m,
                      space: 4,
                      child: Text(
                        keys[idx],
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: keys[idx] == '30L'
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: keys[idx] == '30L'
                              ? Colors.amber[800]
                              : null,
                        ),
                      ),
                    );
                  },
                ),
              ),
              rightTitles:
                  const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              topTitles:
                  const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            ),
            borderData: FlBorderData(
              show: true,
              border: Border.all(
                  color: const Color(0xff37434d), width: 1),
            ),
            minY: 0,
            maxY: maxY,
          ),
        ),
      ),
    );
  }

  // ─── Widget: Scuola ───────────────────────────────────────────────────────

  Color _getColorForType(String type) {
    switch (type.toLowerCase().trim()) {
      case 'scritto':
        return Colors.blue;
      case 'orale':
        return Colors.green;
      case 'scritto + orale':
        return Colors.indigo;
      case 'pratico':
      case 'pratico / laboratorio':
        return Colors.orange;
      case 'esame':
        return Colors.blueAccent;
      default:
        return Colors.purple;
    }
  }

  IconData _getIconForType(String type) {
    switch (type.toLowerCase().trim()) {
      case 'scritto':
        return Icons.edit_note;
      case 'orale':
        return Icons.record_voice_over;
      case 'scritto + orale':
        return Icons.assignment_turned_in;
      case 'pratico':
      case 'pratico / laboratorio':
        return Icons.science;
      case 'esame':
        return Icons.workspace_premium;
      default:
        return Icons.grade;
    }
  }

  Widget _buildTypeCard(String type, double average, int count) {
    final color = _getColorForType(type);
    final icon = _getIconForType(type);

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            colors: [
              color.withValues(alpha: 0.12),
              color.withValues(alpha: 0.04)
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: color, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        type.toUpperCase(),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: color,
                        ),
                      ),
                      Text(
                        '$count ${count == 1 ? 'voto' : 'voti'}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).disabledColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Media', style: TextStyle(fontSize: 14)),
                Text(
                  average.toStringAsFixed(2),
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ).animate().fadeIn(duration: 300.ms).slideY(begin: 0.1, end: 0);
  }

  Widget _buildAverageTrendChart(BuildContext context) {
    if (_historicalOriginalAverages.isEmpty &&
        _historicalRoundedAverages.isEmpty) {
      return const Center(
          child: Text('Nessun dato disponibile per il grafico di andamento.'));
    }

    final firstOrig = _historicalOriginalAverages
        .where((d) => d['period'] == 'first_period')
        .toList();
    final firstRound = _historicalRoundedAverages
        .where((d) => d['period'] == 'first_period')
        .toList();
    final secondOrig = _historicalOriginalAverages
        .where((d) => d['period'] == 'second_period')
        .toList();
    final secondRound = _historicalRoundedAverages
        .where((d) => d['period'] == 'second_period')
        .toList();

    List<FlSpot> toSpots(List<Map<String, dynamic>> data) {
      return List.generate(
        data.length,
        (i) => FlSpot(
          i.toDouble(),
          double.parse(
              (data[i]['average_grade'] as double).toStringAsFixed(2)),
        ),
      );
    }

    final firstOrigSpots = toSpots(firstOrig);
    final firstRoundSpots = toSpots(firstRound);
    final secondOrigSpots = toSpots(secondOrig);
    final secondRoundSpots = toSpots(secondRound);

    final allY = [
      ...firstOrigSpots.map((e) => e.y),
      ...firstRoundSpots.map((e) => e.y),
      ...secondOrigSpots.map((e) => e.y),
      ...secondRoundSpots.map((e) => e.y),
    ];
    double minY = 0;
    double maxY = _maxGrade;
    if (allY.isNotEmpty) {
      minY = (allY.reduce((a, b) => a < b ? a : b).floorToDouble() - 1)
          .clamp(0.0, double.infinity);
      maxY = (allY.reduce((a, b) => a > b ? a : b).ceilToDouble() + 1)
          .clamp(0.0, double.infinity);
    }

    final maxPoints = max(firstOrig.length, secondOrig.length);
    final double maxX = (maxPoints > 0 ? maxPoints - 1 : 0).toDouble();

    LineChartBarData buildLine(List<FlSpot> spots, Color color) {
      return LineChartBarData(
        spots: spots,
        isCurved: true,
        color: color,
        barWidth: 2,
        isStrokeCapRound: true,
        dotData: const FlDotData(show: true),
        belowBarData: BarAreaData(show: false),
      );
    }

    return AspectRatio(
      aspectRatio: 1.5,
      child: Padding(
        padding:
            const EdgeInsets.only(right: 18, left: 12, top: 24, bottom: 12),
        child: LineChart(
          LineChartData(
            lineTouchData: LineTouchData(
              touchTooltipData: LineTouchTooltipData(
                getTooltipColor: (_) => Colors.black87,
                getTooltipItems: (spots) => spots
                    .map((s) => LineTooltipItem(
                          s.y.toStringAsFixed(2),
                          TextStyle(
                              color: s.bar.color ?? Colors.white,
                              fontWeight: FontWeight.bold),
                        ))
                    .toList(),
              ),
            ),
            gridData: const FlGridData(show: true),
            titlesData: FlTitlesData(
              leftTitles: AxisTitles(
                  sideTitles:
                      SideTitles(showTitles: true, reservedSize: 40)),
              bottomTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false)),
              rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false)),
              topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false)),
            ),
            borderData: FlBorderData(
              show: true,
              border:
                  Border.all(color: const Color(0xff37434d), width: 1),
            ),
            minX: 0,
            maxX: maxX,
            minY: minY,
            maxY: maxY,
            lineBarsData: [
              buildLine(firstOrigSpots, Colors.blueAccent),
              buildLine(firstRoundSpots, Colors.purpleAccent),
              buildLine(secondOrigSpots, Colors.orangeAccent),
              buildLine(secondRoundSpots, Colors.pinkAccent),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSchoolGradeDistributionChart() {
    if (_firstPeriodGradeDistribution.isEmpty &&
        _secondPeriodGradeDistribution.isEmpty) {
      return const Center(
          child: Text(
              'Nessun dato disponibile per il grafico di distribuzione.'));
    }

    final allGrades = [
      ..._firstPeriodGradeDistribution.keys,
      ..._secondPeriodGradeDistribution.keys
    ];
    final int maxGradeValue =
        allGrades.isNotEmpty ? allGrades.reduce(max) : 10;
    final int effectiveMaxX = max(maxGradeValue, 10);

    final allCounts = [
      ..._firstPeriodGradeDistribution.values,
      ..._secondPeriodGradeDistribution.values
    ];
    final double maxY =
        (allCounts.isNotEmpty ? allCounts.reduce(max).toDouble() : 0) + 1;

    final barGroups = List.generate(effectiveMaxX + 1, (i) {
      return BarChartGroupData(
        x: i,
        barRods: [
          BarChartRodData(
            toY: (_firstPeriodGradeDistribution[i] ?? 0).toDouble(),
            color: Colors.blueAccent,
            width: 7,
          ),
          BarChartRodData(
            toY: (_secondPeriodGradeDistribution[i] ?? 0).toDouble(),
            color: Colors.orangeAccent,
            width: 7,
          ),
        ],
        barsSpace: 2,
      );
    });

    return AspectRatio(
      aspectRatio: 1.5,
      child: Padding(
        padding:
            const EdgeInsets.only(right: 18, left: 12, top: 24, bottom: 12),
        child: BarChart(
          BarChartData(
            barGroups: barGroups,
            barTouchData: BarTouchData(
              touchTooltipData: BarTouchTooltipData(
                getTooltipColor: (_) => Colors.black87,
                getTooltipItem: (g, gi, r, ri) => BarTooltipItem(
                  '${r.toY.toInt()}',
                  const TextStyle(color: Colors.white),
                ),
              ),
            ),
            gridData: const FlGridData(show: true),
            titlesData: FlTitlesData(
              leftTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false)),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 30,
                  interval: 1,
                  getTitlesWidget: (v, m) => SideTitleWidget(
                    meta: m,
                    space: 8,
                    child: Text(
                      '${v.toInt()}',
                      style: const TextStyle(fontSize: 10),
                    ),
                  ),
                ),
              ),
              rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false)),
              topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false)),
            ),
            borderData: FlBorderData(
              show: true,
              border: Border.all(color: const Color(0xff37434d), width: 1),
            ),
            minY: 0,
            maxY: maxY,
          ),
        ),
      ),
    );
  }

  Widget _buildLegendRow(Color color, String label) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        children: [
          Container(width: 16, height: 16, color: color),
          const SizedBox(width: 8),
          Text(label, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    );
  }

  // ─── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final modeProvider = Provider.of<EducationModeProvider>(context);
    final isUni = modeProvider.isUniversity;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _errorMessage != null
                ? Center(child: Text('Errore: $_errorMessage'))
                : RefreshIndicator(
                    onRefresh: () async => isUni
                        ? _loadUniversityStats()
                        : _loadSchoolChartData(),
                    child: isUni
                        ? _buildUniversityBody(modeProvider)
                        : _buildSchoolBody(),
                  ),
      ),
    );
  }

  Widget _buildUniversityBody(EducationModeProvider modeProvider) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // 1. Riepilogo statistiche globali
        _buildUniSummaryCards(modeProvider),

        const SizedBox(height: 12),
        FilledButton.tonalIcon(
          onPressed: () => _showDegreeSimulatorDialog(modeProvider),
          icon: const Icon(Icons.calculate_outlined),
          label: const Text('Simulatore Voto di Laurea'),
        ),

        const SizedBox(height: 24),
        const Divider(thickness: 1),
        const SizedBox(height: 8),

        // 2. Andamento della Media Ponderata
        Text(
          'Andamento della Media Ponderata',
          style: Theme.of(context).textTheme.titleLarge,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        _buildUniAverageTrendChart(),

        const SizedBox(height: 24),
        const Divider(thickness: 1),
        const SizedBox(height: 8),

        // 3. Grafico distribuzione voti
        Text(
          'Distribuzione Voti (18 – 30L)',
          style: Theme.of(context).textTheme.titleLarge,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        _buildUniversityGradeDistributionChart(),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _buildLegendRow(Colors.blueAccent, 'Esami (18 – 30)'),
            const SizedBox(width: 24),
            _buildLegendRow(Colors.amber[700]!, '30 e Lode'),
          ],
        ),

        const SizedBox(height: 24),
        const Divider(thickness: 1),
        const SizedBox(height: 8),

        // 4. Analisi per Tipologia Esame
        Text(
          'Analisi per Tipologia Esame',
          style: Theme.of(context).textTheme.titleLarge,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        if (_averagesByType.isEmpty)
          Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Nessun dato disponibile per tipologia.',
                style: TextStyle(color: Theme.of(context).disabledColor),
              ),
            ),
          )
        else
          Column(
            children: _averagesByType.entries.map((entry) {
              final count = _countsByType[entry.key] ?? 0;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _buildTypeCard(entry.key, entry.value, count),
              );
            }).toList(),
          ),
      ],
    );
  }

  Widget _buildSchoolBody() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Dropdown selezione materia (utile in modalità scuola)
        DropdownButtonFormField<String>(
          initialValue: _selectedSubject,
          decoration: const InputDecoration(
            labelText: 'Seleziona Materia',
            border: OutlineInputBorder(),
          ),
          items: _subjectNames.map((s) {
            return DropdownMenuItem<String>(value: s, child: Text(s));
          }).toList(),
          onChanged: (newValue) {
            if (newValue != null) {
              setState(() => _selectedSubject = newValue);
              _loadSchoolChartData();
            }
          },
        ),

        const SizedBox(height: 24),
        Text(
          _selectedSubject == 'Tutte le materie'
              ? 'Andamento della Media Generale'
              : 'Andamento Media: $_selectedSubject',
          style: Theme.of(context).textTheme.titleLarge,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        _buildAverageTrendChart(context),
        const SizedBox(height: 16),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildLegendRow(Colors.blueAccent, '1° Quadrimestre – Media'),
            _buildLegendRow(Colors.purpleAccent, '1° Quadrimestre – Arrotondata'),
            _buildLegendRow(Colors.orangeAccent, '2° Quadrimestre – Media'),
            _buildLegendRow(Colors.pinkAccent, '2° Quadrimestre – Arrotondata'),
          ],
        ),

        const SizedBox(height: 32),
        const Divider(thickness: 2),
        const SizedBox(height: 16),

        Text(
          'Distribuzione dei Voti',
          style: Theme.of(context).textTheme.titleLarge,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        _buildSchoolGradeDistributionChart(),
        const SizedBox(height: 16),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildLegendRow(Colors.blueAccent, '1° Quadrimestre'),
            _buildLegendRow(Colors.orangeAccent, '2° Quadrimestre'),
          ],
        ),

        const SizedBox(height: 32),
        const Divider(thickness: 2),
        const SizedBox(height: 16),

        Text(
          'Analisi per Tipologia',
          style: Theme.of(context).textTheme.titleLarge,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        if (_averagesByType.isEmpty)
          Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Nessun dato disponibile per tipologia.',
                style:
                    TextStyle(color: Theme.of(context).disabledColor),
              ),
            ),
          )
        else
          Column(
            children: _averagesByType.entries.map((entry) {
              final count = _countsByType[entry.key] ?? 0;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _buildTypeCard(entry.key, entry.value, count),
              );
            }).toList(),
          ),
      ],
    );
  }

  void _showDegreeSimulatorDialog(EducationModeProvider modeProvider) {
    final List<SimulatedExam> simulatedExams = [];
    double thesisPoints = 0.0;
    double targetAvg = 27.0;

    final nameController = TextEditingController(text: 'Esame simulato');
    final cfuController = TextEditingController(text: '6');
    double simGrade = 27.0;
    bool simLode = false;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final lodeVal = modeProvider.getLodeNumericValue();
            final lodeBonus = modeProvider.lodeRule == 'bonus_degree_0_5'
                ? modeProvider.lodeDegreeBonus
                : 0.0;

            final simResult = GradeCalculator.simulateDegreeForecast(
              subjects: _uniSubjects,
              gradesBySubject: _uniGradesBySubject,
              simulatedExams: simulatedExams,
              lodeNumericValue: lodeVal,
              lodeDegreeBonus: lodeBonus,
              thesisPoints: thesisPoints,
            );

            final remainingCfu =
                (modeProvider.targetCfu - simResult.totalCfuEvaluated).clamp(0, 999);
            final requiredAvg = simResult.simulatedWeightedAverage != null
                ? GradeCalculator.calculateRequiredAverageForTarget(
                    currentWeightedAverage: simResult.simulatedWeightedAverage!,
                    currentEvaluatedCfu: simResult.totalCfuEvaluated,
                    remainingCfu: remainingCfu,
                    targetAverage: targetAvg,
                  )
                : null;

            return AlertDialog(
              title: const Text('Simulatore Voto di Laurea'),
              content: SizedBox(
                width: double.maxFinite,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            children: [
                              Text(
                                'Media simulata: ${simResult.simulatedWeightedAverage?.toStringAsFixed(2) ?? 'N/A'}',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Base laurea: ${simResult.simulatedDegreeBase?.toStringAsFixed(2) ?? 'N/A'}/110',
                              ),
                              Text(
                                'Voto stimato (con tesi): ${simResult.simulatedDegreeTotal?.toStringAsFixed(2) ?? 'N/A'}/110',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text('Punti Tesi / Commissione: ${thesisPoints.toStringAsFixed(1)}'),
                      Slider(
                        value: thesisPoints,
                        min: 0,
                        max: 11,
                        divisions: 22,
                        label: thesisPoints.toStringAsFixed(1),
                        onChanged: (v) => setDialogState(() => thesisPoints = v),
                      ),
                      const Divider(),
                      Text(
                        'Aggiungi esame ipotetico',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: TextField(
                              controller: nameController,
                              decoration: const InputDecoration(
                                labelText: 'Esame',
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: cfuController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'CFU',
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Text('Voto: ${simLode ? '30L' : simGrade.toInt()}'),
                          ),
                          Switch(
                            value: simLode,
                            onChanged: (v) => setDialogState(() {
                              simLode = v;
                              if (v) simGrade = 30.0;
                            }),
                          ),
                          const Text('30L'),
                        ],
                      ),
                      if (!simLode)
                        Slider(
                          value: simGrade,
                          min: 18,
                          max: 30,
                          divisions: 12,
                          label: simGrade.toInt().toString(),
                          onChanged: (v) => setDialogState(() => simGrade = v),
                        ),
                      OutlinedButton.icon(
                        onPressed: () {
                          final cfu = int.tryParse(cfuController.text) ?? 6;
                          if (cfu <= 0) return;
                          setDialogState(() {
                            simulatedExams.add(
                              SimulatedExam(
                                name: nameController.text.trim().isEmpty
                                    ? 'Esame ${simulatedExams.length + 1}'
                                    : nameController.text.trim(),
                                cfu: cfu,
                                grade: simLode ? 30.0 : simGrade,
                                isLode: simLode,
                              ),
                            );
                          });
                        },
                        icon: const Icon(Icons.add),
                        label: const Text('Aggiungi alla simulazione'),
                      ),
                      if (simulatedExams.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        ...simulatedExams.asMap().entries.map((entry) {
                          final idx = entry.key;
                          final item = entry.value;
                          return ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text('${item.name} (${item.cfu} CFU)'),
                            subtitle: Text(
                              'Voto: ${item.isLode ? '30 e Lode' : item.grade.toInt()}',
                            ),
                            trailing: IconButton(
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: () => setDialogState(
                                () => simulatedExams.removeAt(idx),
                              ),
                            ),
                          );
                        }),
                      ],
                      if (remainingCfu > 0) ...[
                        const Divider(),
                        Text(
                          'Obiettivo media nei prossimi $remainingCfu CFU: ${targetAvg.toStringAsFixed(1)}',
                        ),
                        Slider(
                          value: targetAvg,
                          min: 18,
                          max: 30,
                          divisions: 24,
                          label: targetAvg.toStringAsFixed(1),
                          onChanged: (v) => setDialogState(() => targetAvg = v),
                        ),
                        if (requiredAvg != null)
                          Text(
                            requiredAvg > 30
                                ? 'Media richiesta: ${requiredAvg.toStringAsFixed(2)} (oltre 30)'
                                : requiredAvg < 18
                                    ? 'Obiettivo già raggiunto (media richiesta: ${requiredAvg.toStringAsFixed(2)})'
                                    : 'Media necessaria nei restanti CFU: ${requiredAvg.toStringAsFixed(2)}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Chiudi'),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
