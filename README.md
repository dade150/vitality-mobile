# diaLog2 (vitality-mobile)

Applicazione mobile in Flutter sviluppata per il prototipo **diaLog2** (tesi di laurea magistrale in Ingegneria Informatica e dell'Automazione), dedicata al supporto quotidiano nell'autogestione del diabete di tipo 2. Il back-end collegato si trova in [vitality-be](https://github.com/dade150/vitality-be).

L'app utilizza Supabase per autenticazione, storage privato dei referti e operazioni CRUD protette da Row-Level Security, delegando al back-end FastAPI la chat in streaming con RAG, l'estrazione dati da testo e allegati, la stima nutrizionale, l'export PDF e le operazioni GDPR.

*Nota: si tratta di un prototipo accademico, non di un dispositivo medico.*

## Funzionalità principali

- **Chat conversazionale (testo e voce):** streaming delle risposte via Server-Sent Events (SSE), interazione vocale bidirezionale locale (`speech_to_text` e `flutter_tts`), allegati foto/PDF e banner di sicurezza sui casi critici.
- **Registrazione assistita con conferma utente:** schede di proposta generate dalla chat o dai referti, modificabili e confermabili prima del salvataggio nel diario.
- **Diario giornaliero e settimanale:** monitoraggio di terapia, glicemia, pressione arteriosa, pasti (con stima nutrizionale assistita) e attività fisica, con riepiloghi e grafici settimanali.
- **Esami clinici e referti:** monitoraggio dei principali parametri ematochimici, caricamento referti con oscuramento preventivo in RAM dei dati anagrafici (Privacy Mask) e visualizzatore interno.
- **Visite e notifiche locali:** calendario appuntamenti e promemoria locali per terapie e visite (`flutter_local_notifications`).
- **Accessibilità e privacy:** tema chiaro e scuro Material 3 con carattere Atkinson Hyperlegible, dimensione testo configurabile, salvataggio cifrato della sessione (`flutter_secure_storage`) e gestione consensi ed export/eliminazione dati GDPR.

## Stack

- Flutter / Dart (target principale Android)
- Gestione stato: `provider`
- Persistenza e autenticazione: `supabase_flutter`, `flutter_secure_storage`
- Voce e notifiche locali: `speech_to_text`, `flutter_tts`, `flutter_local_notifications`

## Struttura del repository

```text
lib/
  main.dart       Entry point, configurazione MultiProvider, rotte e gestione errori
  models/         Entità del dominio e serializzazione JSON
  providers/      Stato reattivo (auth, salute, chat, referti, visite, impostazioni)
  screens/        Schermate organizzate per area (auth, chat, diary, reports, appointments, profile, settings)
  services/       Client HTTP verso vitality-be, Supabase, voce, notifiche, GDPR, gestione errori
  theme/          Temi Material 3 chiaro e scuro
  utils/          Validazione limiti clinici, formattazione date, helper UI
  widgets/        Componenti riutilizzabili (schede proposta, grafici, dialoghi GDPR)
test/             Test unitari su limiti clinici e funzionalità di base
```

## Avvio in locale

Prerequisiti: Flutter SDK (`>= 3.3.0`) e un'istanza attiva di Supabase e [vitality-be](https://github.com/dade150/vitality-be).

Creare il file `config/env.json` (escluso da Git) con i parametri di ambiente:

```json
{
  "SUPABASE_URL": "https://<project-ref>.supabase.co",
  "SUPABASE_ANON_KEY": "<anon-key>",
  "API_BASE_URL": "http://10.0.2.2:8000"
}
```

Installare le dipendenze e avviare l'app:

```bash
flutter pub get
flutter run --dart-define-from-file=config/env.json
```

## Test

```bash
flutter test
```
