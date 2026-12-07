// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';
import '../database_helper.dart';
import '../providers/education_mode_provider.dart';
import '../repository/grades_repository.dart';
import '../services/grade_calculator.dart';
import '../services/widget_service.dart';
import '../utils/date_utils.dart';
import '../utils/grade_colors.dart';

class SubjectDetailPage extends StatefulWidget {
  final String subjectName;

  const SubjectDetailPage({super.key, required this.subjectName});

  @override
  State<SubjectDetailPage> createState() => _SubjectDetailPageState();
}

class _SubjectDetailPageState extends State<SubjectDetailPage> {
  List<Grade> _grades = [];
  String _averagePeriod = 'N/A';
  String _averageFirstPeriod = 'N/A';
  String _objective = 'N/A';
  Subject? _subjectDetails;

  final TextEditingController _dateController = TextEditingController();
  String _selectedType = 'orale';

  String? _gradeErrorText;
  String? _dateErrorText;
  String? _weightErrorText;

  double _passingGrade = 6.0;
  double _maxGrade = 10.0;

  @override
  void initState() {
    super.initState();
    _loadPassingAndMaxGrades();
    _loadSubjectData();
  }

  @override
  void dispose() {
    _dateController.dispose();
    super.dispose();
  }

  Future<void> _loadPassingAndMaxGrades() async {
    final modeProvider = Provider.of<EducationModeProvider>(context, listen: false);
    setState(() {
      _passingGrade = modeProvider.passingGrade;
      _maxGrade = modeProvider.maxGrade;
    });
  }

  Future<void> _loadSubjectData() async {
    final repo = context.read<GradesRepository>();
    final grades = await repo.listGradesForSubject(widget.subjectName);
    final avgPeriod = await repo.returnAverageByPeriodBis(widget.subjectName);
    final details = await repo.getSubjectDetails(widget.subjectName);

    int? firstPeriodStart;
    int? firstPeriodEnd;

    await repo.loadPeriods();
    for (final p in repo.periods) {
      if (p.name == 'first_period') {
        firstPeriodStart = p.startDate;
        firstPeriodEnd = p.endDate;
        break;
      }
    }

    String avg1 = 'N/A';
    if (firstPeriodStart != null && firstPeriodEnd != null) {
      avg1 = await repo.returnAverageByPeriod(
          widget.subjectName, firstPeriodStart, firstPeriodEnd);
    }

    final obj = await repo.returnObjective(widget.subjectName);

    if (mounted) {
      setState(() {
        _grades = grades;
        _averagePeriod = avgPeriod;
        _averageFirstPeriod = avg1;
        _objective = obj;
        _subjectDetails = details;
      });
    }
  }

  Future<void> _selectDate(BuildContext context, TextEditingController controller) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2101),
    );
    if (picked != null) {
      final String formattedDateDisplay = DateFormat('dd-MM-yyyy').format(picked);
      controller.text = formattedDateDisplay;
      setState(() {
        _dateErrorText = null;
      });
    }
  }

  /// Dialogo per la registrazione, modifica o sostituzione (esame ripetuto) del Voto Esame Universitario
  void _showUniExamGradeDialog({Grade? existing, bool isRepeat = false}) {
    double gradeVal = existing != null ? existing.grade.clamp(18.0, 30.0) : 28.0;
    bool isLode = existing?.isLode ?? false;
    bool isIdoneita = existing?.isIdoneita ?? false;
    String selectedUniExamType = existing?.type ?? 'scritto + orale';
    final validTypes = ['orale', 'scritto', 'scritto + orale', 'pratico', 'altro'];
    if (!validTypes.contains(selectedUniExamType.toLowerCase())) {
      selectedUniExamType = 'scritto + orale';
    }

    if (existing?.date != null) {
      _dateController.text = formatIntDateToDisplay(existing!.date);
    } else {
      _dateController.text = DateFormat('dd-MM-yyyy').format(DateTime.now());
    }

    final noteController = TextEditingController(
      text: existing?.note?.replaceAll('30L', '').replaceAll('Idoneità', '').trim() ?? '',
    );

    _dateErrorText = null;

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: Row(
                children: [
                  Icon(Icons.workspace_premium, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(width: 8),
                  Text(
                    existing == null
                        ? 'Registra Voto Esame'
                        : isRepeat
                            ? 'Sostituisci Esito Esame'
                            : 'Modifica Voto Esame',
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Switch Idoneità
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Idoneità / Approvato (senza voto numerico)'),
                      subtitle: const Text('Per tirocini o esami superati senza voto'),
                      value: isIdoneita,
                      onChanged: (val) {
                        setState(() {
                          isIdoneita = val;
                          if (val) isLode = false;
                        });
                      },
                    ),

                    if (!isIdoneita) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Voto Esame: ${gradeVal == 30.0 && isLode ? "30 e Lode" : gradeVal.toInt()}',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Slider(
                        value: gradeVal,
                        min: 18.0,
                        max: 30.0,
                        divisions: 12,
                        label: gradeVal.toInt().toString(),
                        onChanged: (val) {
                          setState(() {
                            gradeVal = val;
                            if (val < 30.0) isLode = false;
                          });
                        },
                      ),
                      if (gradeVal == 30.0)
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('30 e Lode'),
                          value: isLode,
                          onChanged: (val) {
                            setState(() {
                              isLode = val ?? false;
                            });
                          },
                        ),
                    ],

                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedUniExamType,
                      decoration: InputDecoration(
                        labelText: 'Tipologia Esame',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'orale', child: Text('Orale')),
                        DropdownMenuItem(value: 'scritto', child: Text('Scritto')),
                        DropdownMenuItem(value: 'scritto + orale', child: Text('Scritto + Orale')),
                        DropdownMenuItem(value: 'pratico', child: Text('Pratico / Laboratorio')),
                        DropdownMenuItem(value: 'altro', child: Text('Altro / Tirocinio')),
                      ],
                      onChanged: (val) {
                        if (val != null) setState(() => selectedUniExamType = val);
                      },
                    ),

                    const SizedBox(height: 12),
                    TextField(
                      controller: _dateController,
                      decoration: InputDecoration(
                        labelText: 'Data di Verbalizzazione',
                        suffixIcon: const Icon(Icons.calendar_today),
                        errorText: _dateErrorText,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      readOnly: true,
                      onTap: () => _selectDate(context, _dateController),
                    ),

                    const SizedBox(height: 12),
                    TextField(
                      controller: noteController,
                      decoration: InputDecoration(
                        labelText: 'Note (Docente, Note personali)',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Annulla'),
                ),
                FilledButton.icon(
                  onPressed: () async {
                    final dateForSaving = parseDisplayDateToInt(_dateController.text);
                    if (dateForSaving == null) {
                      setState(() => _dateErrorText = 'Seleziona una data valida');
                      return;
                    }

                    String noteText = noteController.text.trim();
                    if (isIdoneita) {
                      noteText = noteText.isEmpty ? 'Idoneità' : 'Idoneità - $noteText';
                    } else if (isLode) {
                      noteText = noteText.isEmpty ? '30L' : '30L - $noteText';
                    }

                    final double finalGrade = isIdoneita ? 30.0 : gradeVal;

                    final repo = context.read<GradesRepository>();
                    GradeOperationResult? opResult;
                    bool success;
                    if (existing == null) {
                      opResult = await repo.addGradeWithResult(
                        widget.subjectName,
                        finalGrade,
                        dateForSaving,
                        1.0,
                        selectedUniExamType,
                        note: noteText,
                        isIdoneita: isIdoneita,
                      );
                      success = opResult == GradeOperationResult.success;
                    } else if (isRepeat) {
                      opResult = await repo.replaceUniversityGrade(
                        widget.subjectName,
                        finalGrade,
                        dateForSaving,
                        1.0,
                        selectedUniExamType,
                        note: noteText,
                        isIdoneita: isIdoneita,
                      );
                      success = opResult == GradeOperationResult.success;
                    } else {
                      success = await repo.editGrade({
                        'grade_id': existing.id,
                        'subject': widget.subjectName,
                        'grade': finalGrade,
                        'date': dateForSaving,
                        'grade_weight': 1.0,
                        'type': selectedUniExamType,
                        'note': noteText,
                        'is_idoneita': isIdoneita ? 1 : 0,
                      });
                    }

                    if (!context.mounted) return;
                    if (success) {
                      Navigator.pop(context, true);
                    } else {
                      final message = opResult == GradeOperationResult.alreadyExists
                          ? 'Esiste già un voto registrato per questo esame: usa Modifica o Sostituisci esito.'
                          : opResult == GradeOperationResult.ambiguousDuplicates
                              ? 'Riconcilia prima i voti duplicati di questo esame.'
                              : 'Impossibile salvare il voto: verifica i dati inseriti.';
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(message)),
                      );
                    }
                  },
                  icon: const Icon(Icons.check),
                  label: const Text('Salva Voto'),
                ),
              ],
            );
          },
        );
      },
    ).then((result) async {
      if (result == true) {
        _loadSubjectData();
        await WidgetService.updateNextExamWidget();
        HapticFeedback.mediumImpact();
      }
    });
  }

  /// Dialogo scuola standard per aggiunta voti multipli
  void _showSchoolGradeDialog({Grade? existing}) {
    final gradeController = TextEditingController(text: existing?.grade.toString());
    if (existing?.date != null) {
      _dateController.text = formatIntDateToDisplay(existing!.date);
    } else {
      _dateController.text = DateFormat('dd-MM-yyyy').format(DateTime.now());
    }

    final weightController = TextEditingController(text: existing?.weight.toString() ?? '1.0');
    _selectedType = existing?.type ?? 'orale';
    final noteController = TextEditingController(text: existing?.note);

    _gradeErrorText = null;
    _dateErrorText = null;
    _weightErrorText = null;

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: Text(existing == null ? 'Aggiungi Voto' : 'Modifica Voto'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: gradeController,
                    decoration: InputDecoration(
                      labelText: 'Voto (range 0 - $_maxGrade)',
                      errorText: _gradeErrorText,
                    ),
                    keyboardType: TextInputType.number,
                  ),
                  TextField(
                    controller: _dateController,
                    decoration: InputDecoration(
                      labelText: 'Data (DD-MM-YYYY)',
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.calendar_today),
                        onPressed: () => _selectDate(context, _dateController),
                      ),
                      errorText: _dateErrorText,
                    ),
                    readOnly: true,
                    onTap: () => _selectDate(context, _dateController),
                  ),
                  TextField(
                    controller: weightController,
                    decoration: InputDecoration(
                      labelText: 'Peso',
                      errorText: _weightErrorText,
                    ),
                    keyboardType: TextInputType.number,
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: _selectedType,
                    decoration: const InputDecoration(labelText: 'Tipo'),
                    items: ['orale', 'scritto', 'pratico', 'altro'].map((String type) {
                      return DropdownMenuItem<String>(
                        value: type,
                        child: Text(type),
                      );
                    }).toList(),
                    onChanged: (String? newValue) {
                      if (newValue != null) {
                        setState(() => _selectedType = newValue);
                      }
                    },
                  ),
                  TextField(
                    controller: noteController,
                    decoration: const InputDecoration(labelText: 'Nota (Opzionale)'),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Annulla'),
                ),
                FilledButton(
                  onPressed: () async {
                    setState(() {
                      _gradeErrorText = null;
                      _dateErrorText = null;
                      _weightErrorText = null;
                    });

                    bool hasError = false;
                    final grade = double.tryParse(gradeController.text);
                    if (gradeController.text.isEmpty ||
                        grade == null ||
                        grade < 0 ||
                        grade > _maxGrade) {
                      setState(() => _gradeErrorText = 'Voto deve essere tra 0 e $_maxGrade');
                      hasError = true;
                    }

                    final dateForSaving = parseDisplayDateToInt(_dateController.text);
                    if (dateForSaving == null) {
                      setState(() => _dateErrorText = 'Data non valida');
                      hasError = true;
                    }

                    final weight = double.tryParse(weightController.text);
                    if (weightController.text.isEmpty || weight == null) {
                      setState(() => _weightErrorText = 'Peso non valido');
                      hasError = true;
                    }

                    if (!hasError) {
                      final repo = context.read<GradesRepository>();
                      final bool success;
                      if (existing == null) {
                        success = await repo.addGrade(
                            widget.subjectName, grade!, dateForSaving!, weight!, _selectedType,
                            note: noteController.text);
                      } else {
                        success = await repo.editGrade({
                          'grade_id': existing.id,
                          'subject': widget.subjectName,
                          'grade': grade!,
                          'date': dateForSaving!,
                          'grade_weight': weight!,
                          'type': _selectedType,
                          'note': noteController.text
                        });
                      }
                      if (!context.mounted) return;
                      if (success) {
                        Navigator.pop(context, true);
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Impossibile salvare il voto.'),
                          ),
                        );
                      }
                    }
                  },
                  child: const Text('Salva'),
                )
              ],
            );
          },
        );
      },
    ).then((result) {
      if (result == true) {
        _loadSubjectData();
      }
    });
  }

  void _showEditCfuDialog() {
    final cfuController = TextEditingController(text: (_subjectDetails?.cfu ?? 6).toString());
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Modifica Crediti (CFU)'),
          content: TextField(
            controller: cfuController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'CFU dell\'insegnamento'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annulla'),
            ),
            FilledButton(
              onPressed: () async {
                final newCfu = int.tryParse(cfuController.text);
                if (newCfu != null && newCfu > 0) {
                  await context.read<GradesRepository>().updateSubjectCfu(widget.subjectName, newCfu);
                  if (context.mounted) Navigator.pop(context);
                  _loadSubjectData();
                }
              },
              child: const Text('Salva'),
            ),
          ],
        );
      },
    );
  }

  void _showEditSubjectNameDialog() {
    final modeProvider = Provider.of<EducationModeProvider>(context, listen: false);
    final isUni = modeProvider.isUniversity;
    final nameController = TextEditingController(text: widget.subjectName);
    String? errorText;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: Text(isUni ? 'Modifica Nome Esame' : 'Modifica Nome Materia'),
              content: TextField(
                controller: nameController,
                decoration: InputDecoration(
                  labelText: isUni ? 'Nuovo nome insegnamento' : 'Nuovo nome materia',
                  errorText: errorText,
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Annulla'),
                ),
                FilledButton(
                  onPressed: () async {
                    final newName = nameController.text.trim();
                    if (newName.isNotEmpty && newName != widget.subjectName) {
                      final repo = context.read<GradesRepository>();
                      final ok = await repo.renameSubject(widget.subjectName, newName);
                      if (ok) {
                        if (context.mounted) {
                          Navigator.pop(context);
                          Navigator.pop(context);
                        }
                      } else {
                        setState(() => errorText = repo.errorMessage ?? 'Errore durante la rinomina');
                      }
                    } else if (newName == widget.subjectName) {
                      setState(() => errorText = 'Il nuovo nome è uguale a quello attuale');
                    } else {
                      setState(() => errorText = 'Il campo non può essere vuoto');
                    }
                  },
                  child: const Text('Salva'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _deleteGrade(int id) async {
    await context.read<GradesRepository>().deleteGrade(id);
    _loadSubjectData();
    await WidgetService.updateNextExamWidget();
    HapticFeedback.lightImpact();
  }

  Future<void> _pickExamDate() async {
    final repo = context.read<GradesRepository>();
    DateTime initial = DateTime.now();
    if (_subjectDetails?.examDate != null) {
      final dateInt = _subjectDetails!.examDate!;
      final y = dateInt ~/ 10000;
      final m = (dateInt ~/ 100) % 100;
      final d = dateInt % 100;
      initial = DateTime(y, m, d);
    }

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
      helpText: 'SELEZIONA DATA PROSSIMO APPELLO',
    );

    if (picked != null) {
      final dateInt = int.parse(DateFormat('yyyyMMdd').format(picked));
      await repo.updateSubjectExamDate(widget.subjectName, dateInt);
      await _loadSubjectData();
      await WidgetService.updateNextExamWidget();
      HapticFeedback.lightImpact();
    }
  }

  Future<void> _clearExamDate() async {
    await context.read<GradesRepository>().updateSubjectExamDate(widget.subjectName, null);
    await _loadSubjectData();
    await WidgetService.updateNextExamWidget();
    HapticFeedback.lightImpact();
  }

  void _confirmDeleteSubject() {
    final modeProvider = Provider.of<EducationModeProvider>(context, listen: false);
    final isUni = modeProvider.isUniversity;

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Conferma Eliminazione'),
          content: Text(
              'Sei sicuro di voler eliminare "${widget.subjectName}" e tutti i relativi dati?'),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Annulla'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              child: Text(isUni ? 'Elimina Esame' : 'Elimina Materia'),
            ),
          ],
        );
      },
    ).then((confirmed) {
      if (confirmed == true) {
        _deleteSubject();
      }
    });
  }

  void _deleteSubject() async {
    await context.read<GradesRepository>().deleteSubject(widget.subjectName);
    if (mounted) Navigator.pop(context);
  }

  Widget _buildStatCard(String label, String value, {VoidCallback? onTap}) {
    Color getColorForValue(String label, String value) {
      if (label == 'Obiettivo' || label == 'CFU') {
        return Colors.blue.withValues(alpha: 0.2);
      }
      return GradeColors.background(value, passingGrade: _passingGrade);
    }

    Color getTextColorForBackground(String label, String value) {
      if (label == 'Obiettivo' || label == 'CFU') {
        return Colors.blue;
      }
      return GradeColors.foreground(value, passingGrade: _passingGrade);
    }

    return Expanded(
      child: Card(
        elevation: 1,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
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
                    color: getColorForValue(label, value),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    value,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: getTextColorForBackground(label, value),
                    ),
                  ),
                )
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSubjectHeaderCard(bool isUni) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Hero(
        tag: widget.subjectName,
        child: Material(
          color: Colors.transparent,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: colorScheme.outlineVariant.withValues(alpha: 0.6),
                width: 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Icon(
                            isUni ? Icons.school_outlined : Icons.menu_book_outlined,
                            size: 16,
                            color: colorScheme.primary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            isUni ? 'INSEGNAMENTO' : 'MATERIA',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colorScheme.primary,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.1,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        widget.subjectName,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          height: 1.25,
                        ),
                        softWrap: true,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.edit_outlined, size: 20),
                      tooltip: isUni ? 'Modifica Nome Esame' : 'Modifica Nome Materia',
                      onPressed: _showEditSubjectNameDialog,
                      visualDensity: VisualDensity.compact,
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, size: 20, color: Colors.red),
                      tooltip: isUni ? 'Elimina Esame' : 'Elimina Materia',
                      onPressed: _confirmDeleteSubject,
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final modeProvider = Provider.of<EducationModeProvider>(context);
    final isUni = modeProvider.isUniversity;

    return Scaffold(
      appBar: AppBar(),
      body: isUni ? _buildUniversityView() : _buildSchoolView(),
    );
  }

  Widget _buildExamDateSection() {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final examDateInt = _subjectDetails?.examDate;

    if (examDateInt == null) {
      return OutlinedButton.icon(
        onPressed: _pickExamDate,
        icon: const Icon(Icons.event_outlined, size: 18),
        label: const Text('Pianifica Data Appello'),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    }

    final year = examDateInt ~/ 10000;
    final month = (examDateInt ~/ 100) % 100;
    final day = examDateInt % 100;
    final examDate = DateTime(year, month, day);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final diff = examDate.difference(today).inDays;

    String countdownLabel;
    Color countdownColor;
    if (diff < 0) {
      countdownLabel = 'Appello passato (${diff.abs()} gg fa)';
      countdownColor = Colors.grey;
    } else if (diff == 0) {
      countdownLabel = 'Appello OGGI!';
      countdownColor = Colors.orange;
    } else if (diff == 1) {
      countdownLabel = 'Appello DOMANI!';
      countdownColor = Colors.amber.shade800;
    } else {
      countdownLabel = 'Tra $diff giorni';
      countdownColor = colorScheme.primary;
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: colorScheme.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.event, color: colorScheme.primary, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Data Appello: ${DateFormat('d MMMM yyyy', 'it_IT').format(examDate)}',
                  style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 2),
                Text(
                  countdownLabel,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: countdownColor,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.edit_calendar, size: 18),
            tooltip: 'Modifica data',
            onPressed: _pickExamDate,
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 18),
            tooltip: 'Rimuovi data',
            onPressed: _clearExamDate,
          ),
        ],
      ),
    );
  }

  /// Vista Università: Scheda Singola Verbalizzazione Esame
  Widget _buildUniversityView() {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final Grade? examGrade = GradeCalculator.selectSingleUniversityGrade(_grades);
    final bool hasGrade = examGrade != null;
    final bool hasDuplicates = _grades.length > 1;
    final bool hasOnlyInvalidLegacy = _grades.isNotEmpty && examGrade == null;

    final bool isLode = examGrade?.isLode ?? false;
    final bool isIdoneita = examGrade?.isIdoneita ?? false;

    String displayGradeText = 'Non verbalizzato';
    if (hasGrade) {
      if (isIdoneita) {
        displayGradeText = 'Idoneità';
      } else if (isLode) {
        displayGradeText = '30L';
      } else {
        displayGradeText = '${examGrade.grade.toInt()} / 30';
      }
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        children: [
          _buildSubjectHeaderCard(true),
          // Scheda CFU Insegnamento
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Card(
              elevation: 1,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: _showEditCfuDialog,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(Icons.school, color: colorScheme.primary, size: 28),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Crediti Formativi (CFU)', style: theme.textTheme.labelMedium),
                            const SizedBox(height: 2),
                            Text(
                              '${_subjectDetails?.cfu ?? 6} CFU',
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: colorScheme.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.edit_outlined, color: colorScheme.outline, size: 20),
                    ],
                  ),
                ),
              ),
            ).animate().fadeIn(duration: 300.ms),
          ),

          // Scheda Stato Esame Singolo
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  elevation: 2,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: BorderSide(
                      color: hasGrade
                          ? Colors.green.withValues(alpha: 0.5)
                          : colorScheme.outlineVariant,
                      width: 1.5,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        // Status Icon & Badge
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: hasGrade
                                ? Colors.green.withValues(alpha: 0.1)
                                : colorScheme.surfaceContainerHigh,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            hasGrade
                                ? Icons.verified
                                : hasOnlyInvalidLegacy
                                    ? Icons.warning_amber_rounded
                                    : Icons.pending_actions,
                            size: 48,
                            color: hasGrade
                                ? Colors.green
                                : hasOnlyInvalidLegacy
                                    ? Colors.orange
                                    : colorScheme.outline,
                          ),
                        ).animate().scale(delay: 100.ms, duration: 400.ms),

                        const SizedBox(height: 16),

                        Text(
                          hasGrade
                              ? 'Esame Sostenuto'
                              : hasOnlyInvalidLegacy
                                  ? 'Dato Legacy Non Valido'
                                  : 'Esame da Sostenere',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: hasGrade
                                ? Colors.green
                                : hasOnlyInvalidLegacy
                                    ? Colors.orange
                                    : colorScheme.onSurface,
                          ),
                        ),

                        const SizedBox(height: 8),

                        if (hasGrade) ...[
                          if (isLode) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [Color(0xFFFFB300), Color(0xFFFF8F00)],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFFFF8F00).withValues(alpha: 0.3),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.workspace_premium, color: Colors.white, size: 28),
                                  SizedBox(width: 8),
                                  Text(
                                    '30 e Lode',
                                    style: TextStyle(
                                      fontSize: 26,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ] else ...[
                            Text(
                              displayGradeText,
                              style: theme.textTheme.displayMedium?.copyWith(
                                fontWeight: FontWeight.bold,
                                color: isIdoneita ? colorScheme.primary : Colors.green,
                              ),
                            ),
                          ],
                          const SizedBox(height: 8),
                          Text(
                            'Data verbalizzazione: ${formatIntDateToDisplay(examGrade.date)}',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          if (examGrade.note != null && examGrade.note!.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: colorScheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'Nota: ${examGrade.note}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ),
                          ],
                        ] else if (hasOnlyInvalidLegacy) ...[
                          Text(
                            'Sono presenti ${_grades.length} record legacy non validi (fuori intervallo 18–30). Archivia e rimuovi questi dati per poter registrare un nuovo voto valido.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 16),
                          _buildExamDateSection(),
                        ] else ...[
                          Text(
                            'Non hai ancora registrato il voto per questo insegnamento.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 16),
                          _buildExamDateSection(),
                        ],

                        const SizedBox(height: 24),

                        // Action Buttons
                        if (hasOnlyInvalidLegacy) ...[
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: () async {
                                final messenger = ScaffoldMessenger.of(context);
                                final ok = await context
                                    .read<GradesRepository>()
                                    .clearInvalidLegacyGradesForSubject(
                                      widget.subjectName,
                                    );
                                if (!mounted) return;
                                if (ok) {
                                  _loadSubjectData();
                                  await WidgetService.updateNextExamWidget();
                                } else {
                                  messenger.showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Impossibile archiviare i dati legacy non validi.',
                                      ),
                                    ),
                                  );
                                }
                              },
                              icon: const Icon(Icons.cleaning_services_outlined),
                              label: const Text('Archivia e Ripulisci Legacy'),
                            ),
                          ),
                        ] else if (hasGrade) ...[
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: hasDuplicates
                                      ? null
                                      : () => _showUniExamGradeDialog(existing: examGrade),
                                  icon: const Icon(Icons.edit, size: 18),
                                  label: const Text('Modifica Voto'),
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: hasDuplicates
                                      ? null
                                      : () => _deleteGrade(examGrade.id!),
                                  icon: const Icon(Icons.delete_outline, size: 18, color: Colors.red),
                                  label: const Text('Elimina Voto', style: TextStyle(color: Colors.red)),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.red,
                                    side: BorderSide(color: Colors.red.withValues(alpha: 0.5)),
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: hasDuplicates
                                  ? null
                                  : () => _showUniExamGradeDialog(
                                        existing: examGrade,
                                        isRepeat: true,
                                      ),
                              icon: const Icon(Icons.sync, size: 18),
                              label: const Text('Sostituisci Esito (Esame Ripetuto)'),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ),
                        ] else ...[
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: () => _showUniExamGradeDialog(),
                              icon: const Icon(Icons.add_task),
                              label: const Text('Registra Voto Esame'),
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ),
                        ],
                        if (_grades.length > 1) ...[
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: colorScheme.errorContainer.withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.warning_amber_rounded, color: colorScheme.error),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Trovati ${_grades.length} voti legacy per questo esame.',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ),
                                TextButton(
                                  onPressed: _showReconcileDuplicatesDialog,
                                  child: const Text('Riconcilia'),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ).animate().fadeIn(delay: 150.ms, duration: 400.ms),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showReconcileDuplicatesDialog() async {
    if (_grades.length <= 1) return;
    final hasValidGrades = _grades.any(GradeCalculator.isValidUniversityGrade);
    int? selectedId =
        GradeCalculator.selectSingleUniversityGrade(_grades)?.id ??
            _grades.first.id;
    await showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Riconcilia voti duplicati'),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Seleziona l\'unico voto da conservare per questo insegnamento. Verrà creato un backup automatico e gli altri ${_grades.length - 1} record duplicati verranno rimossi:',
                  ),
                  const SizedBox(height: 8),
                  ..._grades.map((g) {
                    final isValid = GradeCalculator.isValidUniversityGrade(g);
                    final selectable = !hasValidGrades || isValid;
                    final label = g.isIdoneita
                        ? 'Idoneità'
                        : g.isLode
                            ? '30 e Lode'
                            : g.grade.toStringAsFixed(0);
                    return ListTile(
                      dense: true,
                      enabled: selectable,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        selectedId == g.id
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked,
                        color: !selectable
                            ? Theme.of(context).disabledColor
                            : selectedId == g.id
                                ? Theme.of(context).colorScheme.primary
                                : null,
                      ),
                      title: Text(
                        '$label (${formatIntDateToDisplay(g.date)})${isValid ? '' : ' — Non valido'}',
                      ),
                      subtitle: Text(
                        '${g.type}${g.note != null && g.note!.isNotEmpty ? ' • ${g.note}' : ''}',
                      ),
                      onTap: selectable
                          ? () => setDialogState(() => selectedId = g.id)
                          : null,
                    );
                  }),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Annulla'),
            ),
            if (!hasValidGrades)
              FilledButton(
                onPressed: () async {
                  final ok = await context
                      .read<GradesRepository>()
                      .clearInvalidLegacyGradesForSubject(widget.subjectName);
                  if (!dialogContext.mounted) return;
                  Navigator.pop(dialogContext);
                  if (ok) {
                    _loadSubjectData();
                    await WidgetService.updateNextExamWidget();
                  } else if (mounted) {
                    ScaffoldMessenger.of(this.context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Impossibile archiviare i record non validi.',
                        ),
                      ),
                    );
                  }
                },
                child: const Text('Archivia e Ripulisci'),
              )
            else
              FilledButton(
                onPressed: selectedId == null
                    ? null
                    : () async {
                        final ok = await context
                            .read<GradesRepository>()
                            .reconcileUniversityDuplicateGrades(
                              widget.subjectName,
                              selectedId!,
                            );
                        if (!dialogContext.mounted) return;
                        Navigator.pop(dialogContext);
                        if (ok) {
                          _loadSubjectData();
                          await WidgetService.updateNextExamWidget();
                        } else if (mounted) {
                          ScaffoldMessenger.of(this.context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Impossibile completare la riconciliazione: verifica il voto selezionato.',
                              ),
                            ),
                          );
                        }
                      },
                child: const Text('Conserva selezionato'),
              ),
          ],
        ),
      ),
    );
  }

  /// Vista Scuola: Lista di voti multipli con medie e tipi di voto
  Widget _buildSchoolView() {
    final targetObjective = double.tryParse(_objective);
    final currentAvg = GradeCalculator.calculateSubjectWeightedAverage(_grades);
    final requiredNext = (targetObjective != null && _grades.isNotEmpty)
        ? GradeCalculator.calculateRequiredGradeForSchoolObjective(
            grades: _grades,
            targetObjective: targetObjective,
          )
        : null;

    return Column(
      children: [
        _buildSubjectHeaderCard(false),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _buildStatCard('Media', _averagePeriod),
              _buildStatCard('Media 1Q', _averageFirstPeriod),
              _buildStatCard('Obiettivo', _objective),
            ],
          ),
        ),
        if (targetObjective != null && currentAvg != null && requiredNext != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Card(
              child: ListTile(
                dense: true,
                leading: Icon(
                  currentAvg >= targetObjective ? Icons.check_circle : Icons.flag_outlined,
                  color: currentAvg >= targetObjective
                      ? Colors.green
                      : Theme.of(context).colorScheme.primary,
                ),
                title: Text(
                  currentAvg >= targetObjective
                      ? 'Obiettivo (${targetObjective.toStringAsFixed(1)}) raggiunto!'
                      : requiredNext <= _maxGrade
                          ? 'Prossimo voto (peso 1.0) per obiettivo ${targetObjective.toStringAsFixed(1)}: ${requiredNext.toStringAsFixed(2)}'
                          : 'Per obiettivo ${targetObjective.toStringAsFixed(1)} in un solo voto servirebbe ${requiredNext.toStringAsFixed(2)}',
                ),
              ),
            ),
          ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          child: Text('Voti', style: Theme.of(context).textTheme.titleLarge),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _grades.length,
            itemBuilder: (_, i) {
              final g = _grades[i];
              return Card(
                child: ListTile(
                  title: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: GradeColors.background(g.grade.toString(), passingGrade: _passingGrade),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          g.grade.toString(),
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: GradeColors.foreground(g.grade.toString(), passingGrade: _passingGrade),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text('(${g.type})'),
                    ],
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Data: ${formatIntDateToDisplay(g.date)} - Peso: ${g.weight}'),
                      if (g.note != null && g.note!.isNotEmpty)
                        Text('Nota: ${g.note}',
                            style: const TextStyle(fontStyle: FontStyle.italic)),
                    ],
                  ),
                  onTap: () => _showSchoolGradeDialog(existing: g),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete),
                    onPressed: () => _deleteGrade(g.id!),
                  ),
                ),
              );
            },
          ).animate().fadeIn(delay: 50.ms).slideX(begin: 0.2, end: 0),
        ),
        Padding(
          padding: const EdgeInsets.all(16.0),
          child: FilledButton(
            onPressed: () => _showSchoolGradeDialog(),
            child: const Text('Aggiungi Voto'),
          ),
        ),
      ],
    );
  }
}
