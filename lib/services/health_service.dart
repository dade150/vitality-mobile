import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/activity_entry.dart';
import '../models/meal_entry.dart';
import '../models/therapy_item.dart';
import '../models/vital_readings.dart';
import '../utils/clinical_bounds.dart';
import 'error_handler.dart';

/// Registrazione di un'assunzione di terapia (riga di `therapy_logs`).
class TherapyLog {
  final String id;
  final String therapyId;
  final DateTime takenAt;

  const TherapyLog({required this.id, required this.therapyId, required this.takenAt});
}

/// Accesso a Supabase per il Diario.
///
/// Sicurezza:
/// - `user_id` NON viene mai inviato: lo imposta il database
///   (`default auth.uid()`), e la RLS verifica che coincida con l'utente.
/// - Update e delete controllano che almeno una riga sia stata toccata:
///   se la RLS blocca l'operazione Supabase non dà errore ma 0 righe.
/// - Gli insert NON fanno lo stesso controllo: con la RLS un insert negato
///   genera errore (quindi viene già intercettato), mentre un `.select()`
///   subito dopo l'insert può restituire vuoto se manca la policy di lettura
///   e farebbe fallire un salvataggio in realtà riuscito.
/// - I valori vengono validati anche qui (oltre che nella UI e nei CHECK
///   del database).
class HealthService {
  HealthService([SupabaseClient? client]) : _db = client ?? Supabase.instance.client;

  final SupabaseClient _db;

  // Tipi di attività: etichetta dell'app -> enum del database.
  static const Map<String, String> _activityToDb = {
    'Camminata': 'CAMMINATA',
    'Corsa': 'CORSA',
    'Nuoto': 'NUOTO',
    'Ciclismo': 'BICICLETTA',
    'Ginnastica': 'PALESTRA',
    'Altro': 'ALTRO',
  };
  static final Map<String, String> _activityFromDb = {
    for (final e in _activityToDb.entries) e.value: e.key,
  };

  /// Etichette mostrate nella UI: sono le chiavi di [_activityToDb], così
  /// l'elenco del menu e i valori scritti nel database non possono divergere.
  static final List<String> activityLabels = List.unmodifiable(_activityToDb.keys);

  static String activityToDb(String label) {
    final trimmed = label.trim();
    if (_activityToDb.containsKey(trimmed)) return _activityToDb[trimmed]!;
    final upper = trimmed.toUpperCase();
    if (_activityFromDb.containsKey(upper)) return upper;
    return 'ALTRO';
  }

  static String activityFromDb(String? dbValue) =>
      _activityFromDb[(dbValue ?? '').trim().toUpperCase()] ?? 'Altro';

  // Intensità attività: etichetta dell'app -> enum del database (`intensity_enum`).
  static const Map<String, String> _intensityToDb = {
    'Leggera': 'LEGGERA',
    'Moderata': 'MODERATA',
    'Intensa': 'INTENSA',
  };
  static final Map<String, String> _intensityFromDb = {
    for (final e in _intensityToDb.entries) e.value: e.key,
  };

  /// Etichette intensità mostrate nella UI per tutte le attività fisiche.
  static final List<String> intensityLabels = List.unmodifiable(_intensityToDb.keys);

  static String intensityToDb(String label) {
    final trimmed = label.trim();
    if (_intensityToDb.containsKey(trimmed)) return _intensityToDb[trimmed]!;
    final upper = trimmed.toUpperCase();
    if (_intensityFromDb.containsKey(upper)) return upper;
    return 'MODERATA';
  }

  static String intensityFromDb(String? dbValue) =>
      _intensityFromDb[(dbValue ?? '').trim().toUpperCase()] ?? 'Moderata';

  static String _iso(DateTime d) => d.toUtc().toIso8601String();

  /// 0 righe toccate = la riga non c'è più (lista obsoleta, doppia
  /// eliminazione) oppure la RLS non consente l'operazione: Supabase non
  /// genera errore ma restituisce un result set vuoto. E' una condizione
  /// "attesa" che l'utente può capire, quindi viene lanciata come
  /// [AppFailure] non imprevisto: il messaggio finisce nel form/snackbar
  /// invece che nella schermata di errore.
  static void _requireAffected(List<dynamic> rows) {
    if (rows.isEmpty) {
      throw const AppFailure(
        'L\'elemento non esiste più o non puoi modificarlo.',
        cause: 'nessuna riga interessata (record assente o bloccato da RLS)',
      );
    }
  }

  // ------------------------------------------------- Conversioni da PostgREST
  //
  // I valori arrivano come `dynamic`: una riga anche solo parzialmente
  // malformata non deve far fallire l'intero caricamento del Diario (e non
  // deve produrre id fittizi come la stringa "null").

  static String? _str(dynamic v) => v?.toString();

  /// Id di riga: `null` se assente o inutilizzabile, mai la stringa "null".
  static String? _id(dynamic v) {
    final s = v?.toString();
    return (s == null || s.isEmpty || s == 'null') ? null : s;
  }

  static int _int(dynamic v, [int orElse = 0]) {
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '') ?? orElse;
  }

  static bool _bool(dynamic v) => v == true;

  // ------------------------------------------------------------ Validazioni

  static void _checkGlucose(double v) {
    if (!ClinicalBounds.isValidGlucose(v)) {
      throw ArgumentError(
        'glicemia fuori range (${ClinicalBounds.glucoseMin.toInt()}..${ClinicalBounds.glucoseMax.toInt()} mg/dL)',
      );
    }
  }

  static void _checkPressure(int sys, int dia) {
    if (!ClinicalBounds.isValidPressure(sys, dia)) {
      throw ArgumentError(
        'pressione fuori range (sistolica ${ClinicalBounds.bpSystolicMin}..${ClinicalBounds.bpSystolicMax}, '
        'diastolica ${ClinicalBounds.bpDiastolicMin}..${ClinicalBounds.bpDiastolicMax}, max > min)',
      );
    }
  }

  static void _checkMeal(String description, int calories, [int? carbsGrams]) {
    if (description.trim().isEmpty || description.length > 500) {
      throw ArgumentError('descrizione pasto non valida');
    }
    if (calories < ClinicalBounds.mealCaloriesMin || calories > ClinicalBounds.mealCaloriesMax) {
      throw ArgumentError('calorie fuori range');
    }
    if (carbsGrams != null &&
        (carbsGrams < ClinicalBounds.mealCarbsMin || carbsGrams > ClinicalBounds.mealCarbsMax)) {
      throw ArgumentError(
        'carboidrati fuori range (${ClinicalBounds.mealCarbsMin}..${ClinicalBounds.mealCarbsMax} g)',
      );
    }
  }

  static void _checkActivity(int minutes, int steps) {
    if (minutes < ClinicalBounds.activityDurationMin ||
        minutes > ClinicalBounds.activityDurationMax) {
      throw ArgumentError('durata fuori range');
    }
    if (steps < ClinicalBounds.activityStepsMin || steps > ClinicalBounds.activityStepsMax) {
      throw ArgumentError('passi fuori range');
    }
  }

  /// "8:00" / "08:00" -> "08:00"; null se non valido.
  static String? normalizeTime(String input) {
    final m = RegExp(r'^([01]?\d|2[0-3]):([0-5]\d)$').firstMatch(input.trim());
    if (m == null) return null;
    return '${m.group(1)!.padLeft(2, '0')}:${m.group(2)}';
  }

  // ------------------------------------------------- Glicemia e pressione

  Future<({List<GlucoseReading> glucose, List<BloodPressureReading> pressure})> fetchVitals(
      DateTime since) async {
    final rows = await _db
        .from('diabetes_data')
        .select('id, metric_type, metric_value, measured_at')
        .inFilter('metric_type', ['GLICEMIA', 'PRESSIONE'])
        .gte('measured_at', _iso(since))
        .order('measured_at', ascending: true);

    final glucose = <GlucoseReading>[];
    final pressure = <BloodPressureReading>[];

    for (final r in rows) {
      final time = DateTime.tryParse(_str(r['measured_at']) ?? '')?.toLocal();
      final raw = _str(r['metric_value']);
      final type = _str(r['metric_type']);
      final id = _id(r['id']);
      if (time == null || raw == null || type == null || id == null) continue;

      if (type == 'GLICEMIA') {
        final v = double.tryParse(raw);
        if (v != null) glucose.add(GlucoseReading(id: id, time: time, value: v));
      } else if (type == 'PRESSIONE') {
        final parts = raw.split('/');
        if (parts.length != 2) continue;
        final s = int.tryParse(parts[0].trim());
        final d = int.tryParse(parts[1].trim());
        if (s != null && d != null) {
          pressure.add(BloodPressureReading(id: id, time: time, systolic: s, diastolic: d));
        }
      }
    }
    return (glucose: glucose, pressure: pressure);
  }

  static String _fmtGlucose(double v) => v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(1);

  Future<void> insertGlucose(double value, DateTime at, {int? sourceReportId}) async {
    _checkGlucose(value);
    await _db.from('diabetes_data').insert({
      'metric_type': 'GLICEMIA',
      'metric_value': _fmtGlucose(value),
      'measured_at': _iso(at),
      if (sourceReportId != null) 'source_report_id': sourceReportId,
    });
  }

  Future<void> updateGlucose(String id, double value, {DateTime? at}) async {
    _checkGlucose(value);
    final data = <String, dynamic>{
      'metric_value': _fmtGlucose(value),
      if (at != null) 'measured_at': _iso(at),
    };
    final rows = await _db
        .from('diabetes_data')
        .update(data)
        .eq('id', id)
        .eq('metric_type', 'GLICEMIA')
        .select('id');
    _requireAffected(rows);
  }

  Future<void> insertPressure(int sys, int dia, DateTime at, {int? sourceReportId}) async {
    _checkPressure(sys, dia);
    await _db.from('diabetes_data').insert({
      'metric_type': 'PRESSIONE',
      'metric_value': '$sys/$dia',
      'measured_at': _iso(at),
      if (sourceReportId != null) 'source_report_id': sourceReportId,
    });
  }

  Future<void> updatePressure(String id, int sys, int dia, {DateTime? at}) async {
    _checkPressure(sys, dia);
    final data = <String, dynamic>{
      'metric_value': '$sys/$dia',
      if (at != null) 'measured_at': _iso(at),
    };
    final rows = await _db
        .from('diabetes_data')
        .update(data)
        .eq('id', id)
        .eq('metric_type', 'PRESSIONE')
        .select('id');
    _requireAffected(rows);
  }

  /// Elimina una misurazione (glicemia o pressione).
  Future<void> deleteVital(String id) async {
    final rows = await _db
        .from('diabetes_data')
        .delete()
        .eq('id', id)
        .inFilter('metric_type', ['GLICEMIA', 'PRESSIONE'])
        .select('id');
    _requireAffected(rows);
  }

  // ------------------------------------------------------------------ Pasti

  Future<List<MealEntry>> fetchMeals(DateTime since) async {
    final rows = await _db
        .from('meals')
        .select('id, meal_type, description, calories, carbs_grams, is_estimated, meal_at')
        .gte('meal_at', _iso(since))
        .order('meal_at', ascending: true);

    final out = <MealEntry>[];
    for (final r in rows) {
      final date = DateTime.tryParse(_str(r['meal_at']) ?? '')?.toLocal();
      final id = _id(r['id']);
      if (date == null || id == null) continue;
      final dbType = _str(r['meal_type']) ?? '';
      out.add(MealEntry(
        id: id,
        date: date,
        type: MealTypeLabel.fromDb(dbType, date),
        description: _str(r['description']) ?? '',
        calories: _int(r['calories']),
        carbsGrams: r['carbs_grams'] != null ? _int(r['carbs_grams']) : null,
        isEstimated: _bool(r['is_estimated']),
      ));
    }
    return out;
  }

  Future<void> insertMeal(MealEntry e) async {
    _checkMeal(e.description, e.calories, e.carbsGrams);
    await _db.from('meals').insert({
      'meal_type': e.type.dbValue,
      'description': e.description.trim(),
      'calories': e.calories,
      if (e.carbsGrams != null) 'carbs_grams': e.carbsGrams,
      'is_estimated': e.isEstimated,
      'meal_at': _iso(e.date),
    });
  }

  Future<void> updateMeal(
    String id, {
    required String description,
    required int calories,
    int? carbsGrams,
    required bool isEstimated,
    DateTime? at,
  }) async {
    _checkMeal(description, calories, carbsGrams);
    final data = <String, dynamic>{
      'description': description.trim(),
      'calories': calories,
      'is_estimated': isEstimated,
      if (carbsGrams != null) 'carbs_grams': carbsGrams,
      if (at != null) 'meal_at': _iso(at),
    };
    final rows = await _db
        .from('meals')
        .update(data)
        .eq('id', id)
        .select('id');
    _requireAffected(rows);
  }

  Future<void> deleteMeal(String id) async {
    final rows = await _db.from('meals').delete().eq('id', id).select('id');
    _requireAffected(rows);
  }

  // -------------------------------------------------------------- Attività

  Future<List<ActivityEntry>> fetchActivities(DateTime since) async {
    final rows = await _db
        .from('physical_activities')
        .select('id, activity_type, duration_minutes, intensity, steps, activity_at')
        .gte('activity_at', _iso(since))
        .order('activity_at', ascending: true);

    final out = <ActivityEntry>[];
    for (final r in rows) {
      final date = DateTime.tryParse(_str(r['activity_at']) ?? '')?.toLocal();
      final id = _id(r['id']);
      if (date == null || id == null) continue;
      final type = activityFromDb(_str(r['activity_type']));
      out.add(ActivityEntry(
        id: id,
        date: date,
        type: type,
        minutes: _int(r['duration_minutes']),
        intensity: intensityFromDb(_str(r['intensity'])),
        steps: type == 'Camminata' ? _int(r['steps']) : 0,
      ));
    }
    return out;
  }

  Future<void> insertActivity(ActivityEntry e) async {
    final effectiveSteps = e.isWalking ? e.steps : 0;
    _checkActivity(e.minutes, effectiveSteps);
    await _db.from('physical_activities').insert({
      'activity_type': activityToDb(e.type),
      'duration_minutes': e.minutes,
      'intensity': intensityToDb(e.intensity),
      'steps': effectiveSteps > 0 ? effectiveSteps : null,
      'activity_at': _iso(e.date),
    });
  }

  Future<void> updateActivity(
    String id, {
    required int minutes,
    required int steps,
    String? intensity,
    String? type,
    DateTime? at,
  }) async {
    final effectiveSteps = (type != null && type != 'Camminata') ? 0 : steps;
    _checkActivity(minutes, effectiveSteps);
    final data = <String, dynamic>{
      if (type != null) 'activity_type': activityToDb(type),
      'duration_minutes': minutes,
      if (intensity != null) 'intensity': intensityToDb(intensity),
      'steps': effectiveSteps > 0 ? effectiveSteps : null,
      if (at != null) 'activity_at': _iso(at),
    };
    final rows = await _db
        .from('physical_activities')
        .update(data)
        .eq('id', id)
        .select('id');
    _requireAffected(rows);
  }

  Future<void> deleteActivity(String id) async {
    final rows = await _db.from('physical_activities').delete().eq('id', id).select('id');
    _requireAffected(rows);
  }

  // ---------------------------------------------------------------- Terapia

  /// Terapie attive. `taken` viene impostato dal provider in base ai log.
  Future<List<TherapyItem>> fetchTherapies() async {
    final rows = await _db
        .from('therapies')
        .select('id, drug_name, scheduled_time, frequency')
        .eq('is_active', true)
        .order('scheduled_time', ascending: true, nullsFirst: false)
        .order('id', ascending: true);

    final out = <TherapyItem>[];
    for (final r in rows) {
      final id = _id(r['id']);
      if (id == null) continue;
      final freq = _str(r['frequency'])?.trim();
      out.add(TherapyItem(
        id: id,
        name: _str(r['drug_name']) ?? '',
        time: _hhmm(r['scheduled_time']),
        frequency: (freq != null && freq.isNotEmpty) ? freq : TherapyItem.defaultFrequency,
      ));
    }
    return out;
  }

  static String _hhmm(dynamic v) {
    final s = v?.toString() ?? '';
    return s.length >= 5 ? s.substring(0, 5) : '--:--';
  }

  Future<void> insertTherapy({
    required String name,
    required String time,
    String frequency = TherapyItem.defaultFrequency,
  }) async {
    final n = name.trim();
    if (n.isEmpty || n.length > 100) throw ArgumentError('nome terapia non valido');
    final t = normalizeTime(time);
    if (t == null) throw ArgumentError('orario non valido');
    final cleanFreq = frequency.trim().isEmpty ? TherapyItem.defaultFrequency : frequency.trim();
    await _db.from('therapies').insert({
      // La schermata di configurazione non raccoglie ancora tipo/dosaggio
      // (colonne NOT NULL): valori di ripiego.
      'therapy_type': 'ALTRO',
      'drug_name': n,
      'dosage': '-',
      'frequency': cleanFreq,
      'scheduled_time': t,
      'is_active': true,
    });
  }

  Future<void> updateTherapy(
    String id, {
    String? name,
    String? time,
    String? frequency,
  }) async {
    final data = <String, dynamic>{};
    if (name != null && name.trim().isNotEmpty) {
      if (name.trim().length > 100) throw ArgumentError('nome terapia non valido');
      data['drug_name'] = name.trim();
    }
    if (time != null && time.trim().isNotEmpty) {
      final t = normalizeTime(time);
      if (t == null) throw ArgumentError('orario non valido');
      data['scheduled_time'] = t;
    }
    if (frequency != null && frequency.trim().isNotEmpty) {
      data['frequency'] = frequency.trim();
    }
    if (data.isEmpty) return;
    final rows = await _db.from('therapies').update(data).eq('id', id).select('id');
    _requireAffected(rows);
  }

  /// Disattiva la terapia (soft delete): lo storico delle assunzioni resta.
  Future<void> deactivateTherapy(String id) async {
    final rows =
        await _db.from('therapies').update({'is_active': false}).eq('id', id).select('id');
    _requireAffected(rows);
  }

  Future<List<TherapyLog>> fetchTherapyLogs(DateTime since) async {
    final rows = await _db
        .from('therapy_logs')
        .select('id, therapy_id, taken_at')
        .eq('status', 'taken')
        .gte('taken_at', _iso(since))
        .order('taken_at', ascending: true);

    final out = <TherapyLog>[];
    for (final r in rows) {
      final at = DateTime.tryParse(_str(r['taken_at']) ?? '')?.toLocal();
      final id = _id(r['id']);
      final therapyId = _id(r['therapy_id']);
      if (at == null || id == null || therapyId == null) continue;
      out.add(TherapyLog(id: id, therapyId: therapyId, takenAt: at));
    }
    return out;
  }

  Future<void> insertTherapyLog(String therapyId, DateTime at, {String status = 'taken'}) async {
    final raw = therapyId.trim();
    if (raw.isEmpty || raw == 'null') throw ArgumentError('id terapia non valido');
    final normalizedStatus = status == 'skipped' ? 'skipped' : 'taken';
    // L'id arriva come String dal fetch: se è numerico (bigint) si riconverte,
    // altrimenti si invia così com'è (uuid) e a convertire è il database.
    final Object id = int.tryParse(raw) ?? raw;
    await _db.from('therapy_logs').insert({
      'therapy_id': id,
      'taken_at': _iso(at),
      'status': normalizedStatus,
    });
  }

  Future<void> deleteTherapyLogs(List<String> ids) async {
    if (ids.isEmpty) return;
    final rows = await _db.from('therapy_logs').delete().inFilter('id', ids).select('id');
    _requireAffected(rows);
  }
}