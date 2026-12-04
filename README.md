# 📚 Grades

**Grades** è un'app Flutter per la gestione completa del percorso di studi, progettata sia per la **Scuola** sia per l'**Università**, con archiviazione locale affidabile su SQLite e database separati per ciascuna modalità.

## ✨ Funzionalità principali

### Funzionalità comuni
- 📋 Gestione completa di materie/esami, voti, pesi e obiettivi
- 📈 Grafici interattivi di andamento e distribuzione dei voti
- 📒 Diario, calendario eventi (verifiche, compiti, appelli, consegne) e orario settimanale
- 💾 Esportazione e ripristino del database SQLite con verifica di integrità
- 🎨 Interfaccia Material 3 con supporto temi chiari/scuri e colori dinamici

### Modalità Scuola
- 📅 Configurazione dei periodi didattici (quadrimestri / trimestri)
- 🧠 Calcolo automatico delle medie ponderate e arrotondate per materia e periodo
- 🗂️ Archiviazione dell'anno scolastico con salvataggio di backup

### Modalità Università
- 🎓 Gestione CFU, stato degli esami (`pianificato`, `sostenuto`, `verbalizzato`) e date d'appello
- ⚖️ Calcolo della media ponderata per CFU, media aritmetica, CFU acquisiti e proiezione voto di laurea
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
I dati di Scuola e Università sono salvati in due database SQLite indipendenti (`grades_school.sqlite3` e `grades_university.sqlite3`). Prima di ogni importazione, il file viene validato (`PRAGMA integrity_check` e controllo tabelle) e viene creato un punto di ripristino automatico per evitare perdite di dati.

## 🚀 Funzionalità future
- Esportazione report in CSV e PDF
- Miglioramento dei simulatori e degli obiettivi di percorso
- Sincronizzazione cloud offline-first multi-dispositivo

## 🙌 Contributi
Contributi, feedback e miglioramenti sono benvenuti! Apri una Issue o manda una Pull Request.
