import 'dart:convert';
import 'dart:io';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:file_selector/file_selector.dart';
import 'package:share_plus/share_plus.dart';
import 'package:provider/provider.dart';
import '../providers/education_mode_provider.dart';
import '../repository/grades_repository.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();

  static Future<Map<String, double>> loadPassingAndMaxGrades() async {
    final prefs = await SharedPreferences.getInstance();
    final passingGrade = prefs.getDouble('passing_grade') ?? 6.0;
    final maxGrade = prefs.getDouble('max_grade') ?? 10.0;
    return {'passing_grade': passingGrade, 'max_grade': maxGrade};
  }
}

class _SettingsPageState extends State<SettingsPage> {
  DateTime? _firstPeriodStart;
  DateTime? _firstPeriodEnd;
  DateTime? _secondPeriodStart;
  DateTime? _secondPeriodEnd;

  final DateFormat _displayFormat = DateFormat('dd-MM-yyyy');
  final DateFormat _saveFormat = DateFormat('yyyyMMdd');

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    await _loadPeriods();
  }

  DateTime? _parseYyyyMmDd(int? value) {
    if (value == null) return null;
    final s = value.toString();
    if (s.length != 8) return null;
    try {
      return DateTime.parse(
        '${s.substring(0, 4)}-${s.substring(4, 6)}-${s.substring(6, 8)}',
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadPeriods() async {
    final repo = context.read<GradesRepository>();
    await repo.loadPeriods();

    DateTime? firstStart;
    DateTime? firstEnd;
    DateTime? secondStart;
    DateTime? secondEnd;

    for (final p in repo.periods) {
      if (p.name == 'first_period') {
        firstStart = _parseYyyyMmDd(p.startDate);
        firstEnd = _parseYyyyMmDd(p.endDate);
      } else if (p.name == 'second_period') {
        secondStart = _parseYyyyMmDd(p.startDate);
        secondEnd = _parseYyyyMmDd(p.endDate);
      }
    }

    // One-shot migration from legacy SharedPreferences if SQLite periods are empty.
    if (firstStart == null && firstEnd == null && secondStart == null && secondEnd == null) {
      final prefs = await SharedPreferences.getInstance();
      final pFirstStart = prefs.getString('first_period_start');
      final pFirstEnd = prefs.getString('first_period_end');
      final pSecondStart = prefs.getString('second_period_start');
      final pSecondEnd = prefs.getString('second_period_end');
      if (pFirstStart != null && pFirstEnd != null) {
        try {
          firstStart = _displayFormat.parse(pFirstStart);
          firstEnd = _displayFormat.parse(pFirstEnd);
          await repo.setPeriod(
            'first_period',
            int.parse(_saveFormat.format(firstStart)),
            int.parse(_saveFormat.format(firstEnd)),
          );
        } catch (_) {}
      }
      if (pSecondStart != null && pSecondEnd != null) {
        try {
          secondStart = _displayFormat.parse(pSecondStart);
          secondEnd = _displayFormat.parse(pSecondEnd);
          await repo.setPeriod(
            'second_period',
            int.parse(_saveFormat.format(secondStart)),
            int.parse(_saveFormat.format(secondEnd)),
          );
        } catch (_) {}
      }
    }

    if (mounted) {
      setState(() {
        _firstPeriodStart = firstStart;
        _firstPeriodEnd = firstEnd;
        _secondPeriodStart = secondStart;
        _secondPeriodEnd = secondEnd;
      });
    }
  }

  void _confirmChangeMode(EducationMode newMode) {
    final modeProvider = Provider.of<EducationModeProvider>(context, listen: false);
    final targetModeName = newMode == EducationMode.university ? 'Università' : 'Scuola';

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('⚠️ Conferma Cambio Percorso'),
        content: Text(
          'Passare a "$targetModeName" comporterà il RESET COMPLETO DI TUTTI I DATI dell\'applicazione per garantire la coerenza dei voti e delle materie.\n\nSei sicuro di voler proseguire?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Annulla'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              Navigator.pop(dialogContext);
              await modeProvider.setEducationMode(newMode, resetData: true);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Percorso impostato su $targetModeName. Dati resettati.')),
                );
                _loadSettings();
              }
            },
            child: const Text('Resetta e Cambia'),
          ),
        ],
      ),
    );
  }

  void _confirmRestartOnboarding() {
    final modeProvider = Provider.of<EducationModeProvider>(context, listen: false);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('⚠️ Riavvia Configurazione Iniziale'),
        content: const Text(
          'Riavviare la configurazione guidata comporterà il RESET COMPLETO DEI DATI attuali.\n\nVuoi continuare?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annulla'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              Navigator.pop(context);
              await modeProvider.resetAllDataAndRestartOnboarding();
            },
            child: const Text('Riavvia e Resetta'),
          ),
        ],
      ),
    );
  }

  Future<DateTime?> _selectDateInDialog(BuildContext context, DateTime? initialDate) async {
    return await showDatePicker(
      context: context,
      initialDate: initialDate ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2101),
    );
  }

  Future<void> _showEditPeriodDialog(String periodName, DateTime? currentStart,
      DateTime? currentEnd, Function(DateTime?, DateTime?) onSave) async {
    DateTime? selectedStart = currentStart;
    DateTime? selectedEnd = currentEnd;
    String? errorText;

    await showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: Text('Modifica $periodName'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    title: const Text('Data Inizio'),
                    subtitle: Text(selectedStart != null
                        ? _displayFormat.format(selectedStart!)
                        : 'Seleziona data'),
                    trailing: const Icon(Icons.calendar_today),
                    onTap: () async {
                      final picked = await _selectDateInDialog(context, selectedStart);
                      if (picked != null) {
                        setState(() {
                          selectedStart = picked;
                          errorText = null;
                        });
                      }
                    },
                  ),
                  ListTile(
                    title: const Text('Data Fine'),
                    subtitle: Text(selectedEnd != null
                        ? _displayFormat.format(selectedEnd!)
                        : 'Seleziona data'),
                    trailing: const Icon(Icons.calendar_today),
                    onTap: () async {
                      final picked = await _selectDateInDialog(context, selectedEnd);
                      if (picked != null) {
                        setState(() {
                          selectedEnd = picked;
                          errorText = null;
                        });
                      }
                    },
                  ),
                  if (errorText != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8.0),
                      child: Text(
                        errorText!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                            fontSize: 12),
                      ),
                    ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Annulla'),
                ),
                FilledButton(
                  onPressed: () async {
                    if (selectedStart == null || selectedEnd == null) {
                      setState(() {
                        errorText =
                            'Seleziona sia la data di inizio che la data di fine.';
                      });
                      return;
                    }
                    if (selectedStart!.isAfter(selectedEnd!)) {
                      setState(() {
                        errorText =
                            'La data di inizio non può essere successiva alla data di fine.';
                      });
                      return;
                    }

                    final int startInt = int.parse(_saveFormat.format(selectedStart!));
                    final int endInt = int.parse(_saveFormat.format(selectedEnd!));

                    final result = await context.read<GradesRepository>().setPeriod(
                        periodName.contains('Primo') || periodName.contains('1°')
                            ? 'first_period'
                            : 'second_period',
                        startInt,
                        endInt);

                    if (result == 'invalid dates') {
                      setState(() {
                        errorText =
                            'Date non valide o si sovrappongono con l\'altro periodo.';
                      });
                    } else if (result == true) {
                      onSave(selectedStart, selectedEnd);
                      if (context.mounted) Navigator.pop(context);
                    } else {
                      setState(() {
                        errorText = 'Errore nel salvataggio delle date.';
                      });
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

  void _handleExportDatabase() async {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Esportazione del database in corso...')),
    );
    final result = await context.read<GradesRepository>().exportDatabase();
    if (mounted) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result)));
    }
  }

  void _handleExportCsv() async {
    final repo = context.read<GradesRepository>();
    final isUni = context.read<EducationModeProvider>().isUniversity;
    final messenger = ScaffoldMessenger.of(context);

    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      const SnackBar(content: Text('Esportazione CSV in corso...')),
    );

    try {
      final csv = await repo.exportGradesCsv(isUniversity: isUni);
      if (csv.isEmpty) {
        if (mounted) {
          messenger.hideCurrentSnackBar();
          messenger.showSnackBar(
            const SnackBar(content: Text('Nessun dato da esportare in CSV.')),
          );
        }
        return;
      }

      final fileName = isUni ? 'grades_universita.csv' : 'grades_scuola.csv';
      if (Platform.isLinux || Platform.isWindows || Platform.isMacOS) {
        final saveLocation = await getSaveLocation(suggestedName: fileName);
        final path = saveLocation?.path;
        if (path == null) {
          if (mounted) {
            messenger.hideCurrentSnackBar();
            messenger.showSnackBar(
              const SnackBar(content: Text('Esportazione annullata.')),
            );
          }
          return;
        }
        await File(path).writeAsString(csv, flush: true);
        if (mounted) {
          messenger.hideCurrentSnackBar();
          messenger.showSnackBar(
            SnackBar(content: Text('CSV esportato in:\n$path')),
          );
        }
      } else {
        final xFile = XFile.fromData(
          utf8.encode(csv),
          mimeType: 'text/csv',
          name: fileName,
        );
        await SharePlus.instance.share(
          ShareParams(files: [xFile], text: 'Esportazione CSV ($fileName)'),
        );
        if (mounted) {
          messenger.hideCurrentSnackBar();
        }
      }
    } catch (e) {
      if (mounted) {
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          SnackBar(content: Text('Errore durante l\'esportazione CSV: $e')),
        );
      }
    }
  }

  void _handleExportPdf() async {
    final repo = context.read<GradesRepository>();
    final modeProvider = context.read<EducationModeProvider>();
    final isUni = modeProvider.isUniversity;
    final messenger = ScaffoldMessenger.of(context);

    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      const SnackBar(content: Text('Esportazione PDF in corso...')),
    );

    try {
      final pdfBytes = await repo.exportGradesPdf(
        isUniversity: isUni,
        lodeNumericValue: modeProvider.getLodeNumericValue(),
        lodeDegreeBonus: modeProvider.lodeRule == 'bonus_degree_0_5'
            ? modeProvider.lodeDegreeBonus
            : 0.0,
      );
      if (pdfBytes.isEmpty) {
        if (mounted) {
          messenger.hideCurrentSnackBar();
          messenger.showSnackBar(
            const SnackBar(content: Text('Impossibile generare il PDF.')),
          );
        }
        return;
      }

      final fileName = isUni ? 'report_universita.pdf' : 'report_scuola.pdf';
      if (Platform.isLinux || Platform.isWindows || Platform.isMacOS) {
        final saveLocation = await getSaveLocation(suggestedName: fileName);
        final path = saveLocation?.path;
        if (path == null) {
          if (mounted) {
            messenger.hideCurrentSnackBar();
            messenger.showSnackBar(
              const SnackBar(content: Text('Esportazione annullata.')),
            );
          }
          return;
        }
        await File(path).writeAsBytes(pdfBytes, flush: true);
        if (mounted) {
          messenger.hideCurrentSnackBar();
          messenger.showSnackBar(
            SnackBar(content: Text('PDF esportato in:\n$path')),
          );
        }
      } else {
        final xFile = XFile.fromData(
          pdfBytes,
          mimeType: 'application/pdf',
          name: fileName,
        );
        await SharePlus.instance.share(
          ShareParams(files: [xFile], text: 'Report PDF ($fileName)'),
        );
        if (mounted) {
          messenger.hideCurrentSnackBar();
        }
      }
    } catch (e) {
      if (mounted) {
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          SnackBar(content: Text('Errore durante l\'esportazione PDF: $e')),
        );
      }
    }
  }

  void _handleImportDatabase() async {
    final repo = context.read<GradesRepository>();
    try {
      final XTypeGroup typeGroup = XTypeGroup(
        label: 'Database SQLite',
        extensions: ['sqlite3'],
      );
      final XFile? file = await openFile(acceptedTypeGroups: [typeGroup]);
      if (file == null) return;

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Importazione in corso...')),
        );
      }

      final result = await repo.importDatabase(file.path);

      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result)));
        if (result.contains('successo')) {
          _loadSettings();
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Errore durante l\'importazione: $e')),
        );
      }
    }
  }

  void _handleClearData() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Conferma eliminazione'),
        content: const Text(
          'Sei sicuro di voler eliminare tutti i dati? Questa azione non può essere annullata.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annulla'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              final success = await context.read<GradesRepository>().clearAllData();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(success
                        ? 'Tutti i dati sono stati eliminati.'
                        : 'Errore durante l\'eliminazione dei dati.'),
                  ),
                );
              }
              if (success) {
                _loadSettings();
              }
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Elimina'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final modeProvider = Provider.of<EducationModeProvider>(context);
    final isUni = modeProvider.isUniversity;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: ListView(
          children: [
            // --- SECTION 1: PERCORSO DI STUDI ---
            Row(
              children: [
                Icon(isUni ? Icons.account_balance : Icons.school,
                    color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Text('Percorso di Studi', style: Theme.of(context).textTheme.titleLarge),
              ],
            ),

            const SizedBox(height: 8),

            Card(
              elevation: 1,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(
                          isUni ? Icons.school : Icons.menu_book,
                          size: 32,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isUni ? 'Modalità Università' : 'Modalità Scuola',
                                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                isUni
                                    ? 'Libretto esami, voti 18-30L, CFU e media ponderata'
                                    : 'Materie scolastiche, voti 0-10 e quadrimestri',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.swap_horiz),
                            label: Text(isUni ? 'Passa a Scuola' : 'Passa a Università'),
                            onPressed: () {
                              _confirmChangeMode(isUni
                                  ? EducationMode.school
                                  : EducationMode.university);
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextButton.icon(
                            icon: const Icon(Icons.restart_alt),
                            label: const Text('Riavvia Configurazione Iniziale'),
                            onPressed: _confirmRestartOnboarding,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            if (isUni) ...[
              const SizedBox(height: 12),
              Card(
                elevation: 1,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.workspace_premium, color: Theme.of(context).colorScheme.primary),
                          const SizedBox(width: 8),
                          Text(
                            'Regola "30 e Lode"',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        initialValue: modeProvider.lodeRule,
                        decoration: InputDecoration(
                          labelText: 'Calcolo della Lode',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        ),
                        items: const [
                          DropdownMenuItem(value: 'equal_30', child: Text('30L = 30 (Standard)')),
                          DropdownMenuItem(value: 'equal_31', child: Text('30L = 31 nella media')),
                          DropdownMenuItem(value: 'equal_32', child: Text('30L = 32 nella media')),
                          DropdownMenuItem(value: 'bonus_degree_0_5', child: Text('30L = +0.50 punti su voto laurea')),
                          DropdownMenuItem(value: 'custom', child: Text('Valore Personalizzato')),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            modeProvider.setLodeRule(val);
                          }
                        },
                      ),
                      if (modeProvider.lodeRule == 'custom') ...[
                        const SizedBox(height: 12),
                        TextFormField(
                          initialValue: modeProvider.lodeCustomValue.toString(),
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Valore numerico custom (es. 31.5)',
                          ),
                          onChanged: (val) {
                            final parsed = double.tryParse(val);
                            if (parsed != null) {
                              modeProvider.setLodeRule('custom', customValue: parsed);
                            }
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],

            if (!isUni) ...[
              const SizedBox(height: 24),

              // --- SECTION 2: PERIODI / QUADRIMESTRI ---
              Row(
                children: [
                  Icon(Icons.calendar_month,
                      color: Theme.of(context).colorScheme.primary),
                  const SizedBox(width: 8),
                  Text('Periodi / Quadrimestri',
                      style: Theme.of(context).textTheme.titleLarge),
                ],
              ),

              const SizedBox(height: 8),

              Card(
                elevation: 1,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () {
                    _showEditPeriodDialog(
                      'Primo Quadrimestre',
                      _firstPeriodStart,
                      _firstPeriodEnd,
                      (newStart, newEnd) {
                        setState(() {
                          _firstPeriodStart = newStart;
                          _firstPeriodEnd = newEnd;
                        });
                      },
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Row(
                      children: [
                        Icon(Icons.date_range, color: Theme.of(context).colorScheme.primary),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Primo Quadrimestre',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Inizio: ${_firstPeriodStart != null ? _displayFormat.format(_firstPeriodStart!) : 'Non impostato'}',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                              Text(
                                'Fine: ${_firstPeriodEnd != null ? _displayFormat.format(_firstPeriodEnd!) : 'Non impostato'}',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              Card(
                elevation: 1,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () {
                    _showEditPeriodDialog(
                      'Secondo Quadrimestre',
                      _secondPeriodStart,
                      _secondPeriodEnd,
                      (newStart, newEnd) {
                        setState(() {
                          _secondPeriodStart = newStart;
                          _secondPeriodEnd = newEnd;
                        });
                      },
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Row(
                      children: [
                        Icon(Icons.date_range, color: Theme.of(context).colorScheme.primary),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Secondo Quadrimestre',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Inizio: ${_secondPeriodStart != null ? _displayFormat.format(_secondPeriodStart!) : 'Non impostato'}',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                              Text(
                                'Fine: ${_secondPeriodEnd != null ? _displayFormat.format(_secondPeriodEnd!) : 'Non impostato'}',
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],

            const SizedBox(height: 24),

            // --- SECTION 3: GESTIONE DATI ---
            Row(
              children: [
                Icon(Icons.data_usage, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Text('Gestione Dati', style: Theme.of(context).textTheme.titleLarge),
              ],
            ),

            const SizedBox(height: 8),

            Card(
              elevation: 1,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: ListTile(
                leading: Icon(Icons.backup, color: Theme.of(context).colorScheme.primary),
                title: const Text('Esporta Database'),
                subtitle: const Text('Salva un backup del database'),
                onTap: _handleExportDatabase,
              ),
            ),
            const SizedBox(height: 8),
            Card(
              elevation: 1,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: ListTile(
                leading: Icon(Icons.table_view, color: Theme.of(context).colorScheme.primary),
                title: const Text('Esporta Dati in CSV'),
                subtitle: const Text('Esporta materie e voti in formato CSV'),
                onTap: _handleExportCsv,
              ),
            ),
            const SizedBox(height: 8),
            Card(
              elevation: 1,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: ListTile(
                leading: Icon(Icons.picture_as_pdf, color: Theme.of(context).colorScheme.primary),
                title: const Text('Esporta Report PDF'),
                subtitle: const Text('Genera un riepilogo stampabile in PDF'),
                onTap: _handleExportPdf,
              ),
            ),
            const SizedBox(height: 8),
            Card(
              elevation: 1,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: ListTile(
                leading: Icon(Icons.download, color: Theme.of(context).colorScheme.primary),
                title: const Text('Importa Database'),
                subtitle: const Text('Ripristina un backup SQLite'),
                onTap: _handleImportDatabase,
              ),
            ),
            const SizedBox(height: 8),
            Card(
              elevation: 1,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: ListTile(
                leading: const Icon(Icons.delete_forever, color: Colors.red),
                title: const Text('Elimina Tutti i Dati', style: TextStyle(color: Colors.red)),
                subtitle: const Text('Cancella l\'intero database dell\'app'),
                onTap: _handleClearData,
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}
