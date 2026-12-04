# 📚 Grades

**Grades** è un'app Flutter per la gestione completa del percorso di studi, progettata sia per la **Scuola** sia per l'**Università**, con archiviazione locale affidabile su SQLite e database separati per ciascuna modalità.

## ✨ Funzionalità principali

### Funzionalità comuni
- 📋 Gestione completa di materie/esami, voti, pesi e obiettivi
- 📈 Grafici interattivi di andamento e distribuzione dei voti
- 📒 Diario, calendario eventi (verifiche, compiti, appelli, consegne) e orario settimanale
- 📄 Esportazione dei dati in **CSV** e **report PDF** stampabile
- 💾 Esportazione e ripristino del database SQLite con verifica di integrità e controllo di modalità
- 🎨 Interfaccia Material 3 con supporto temi chiari/scuri e colori dinamici

### Modalità Scuola
- 📅 Configurazione dei periodi didattici (quadrimestri / trimestri)
- 🧠 Calcolo automatico delle medie ponderate e arrotondate per materia e periodo
- 🎯 Calcolo del voto necessario nella prossima prova per raggiungere l'obiettivo della materia
- 🗂️ Archiviazione dell'anno scolastico con salvataggio di backup

### Modalità Università
- 🎓 Gestione CFU, stato degli esami (`pianificato`, `sostenuto`, `verbalizzato`) e date d'appello
- ⚖️ Calcolo della media ponderata per CFU, media aritmetica, CFU acquisiti e proiezione voto di laurea
- 🔮 **Simulatore del voto di laurea** con esami ipotetici, punti tesi e media necessaria nei CFU residui
- 🏅 Supporto configurabile per **30 e Lode** e gestione delle **Idoneità**
- 📥 Importazione assistita del piano di studi dai principali portali universitari italiani (Esse3, Cineca, Sapienza, Gomp, Polimi, PoliTo, UniBo, UniPd, ecc.)

## 🛠️ Sviluppo e Test

Requisiti: Flutter SDK (`>= 3.4.3 < 4.0.0` Dart SDK).

```bash
flutter pub get
flutter analyze
flutter test
```

## 💾 Backup e Ripristino
I dati di Scuola e Università sono salvati in due database SQLite indipendenti (`grades_school.sqlite3` e `grades_university.sqlite3`). Prima di ogni importazione, il file viene validato (`PRAGMA integrity_check`, controllo tabelle e verifica della modalità di provenienza) e viene creato un punto di ripristino automatico per evitare perdite di dati.

## 🗺️ Roadmap

### Fase 1 — Stabilizzazione
- ✅ Migrazione legacy sicura e migrazioni SQLite versionate e verificabili
- ✅ Test unitari per calcoli (`GradeCalculator`), migrazioni, integrità e backup/ripristino
- ✅ Unicità del voto per insegnamento universitario e pulizia completa di entrambi i database (`clearAllData()`)

### Fase 2 — Consolidamento architetturale
- ✅ Centralizzazione dell'accesso ai dati tramite `GradesRepository` tipizzato
- ✅ Esportazione CSV e test del parser universitario
- ✅ Validazione della modalità di provenienza dei backup e rafforzamento `verifySchema()`

### Fase 3 — Funzionalità generaliste
- ✅ Esportazione PDF (`PdfExportService`)
- ✅ Simulatore del voto di laurea e calcolo voto obiettivo per materia (Scuola)
- ✅ Gestione appelli/sessioni universitarie, diario/calendario migliorato e layout responsive multipiattaforma (`NavigationRail` su tablet/desktop)

### Fase 4 — Sincronizzazione cloud (futura)
- Architettura offline-first, autenticazione, sincronizzazione incrementale e gestione conflitti

## 🙌 Contributi
Contributi, feedback e miglioramenti sono benvenuti! Apri una Issue o manda una Pull Request.
