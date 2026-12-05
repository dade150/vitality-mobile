/// Unica fonte di verità per i limiti di validazione clinici e fisiologici lato Front-End.
///
/// Allineata 1:1 con:
/// - I vincoli `CHECK` PostgreSQL (`sql/20261205_schema_cleanup_bounds_input_mode.sql`).
/// - Le costanti Python Back-End (`vitality-be/src/vitality_be/core/clinical_bounds.py`).
class ClinicalBounds {
  ClinicalBounds._();

  // Glicemia (mg/dL)
  static const double glucoseMin = 20.0;
  static const double glucoseMax = 800.0;

  // Pressione arteriosa (mmHg, con vincolo sistolica > diastolica)
  static const int bpSystolicMin = 50;
  static const int bpSystolicMax = 300;
  static const int bpDiastolicMin = 30;
  static const int bpDiastolicMax = 200;

  // Esami clinici (`diabetes_data`)
  static const double hba1cMin = 3.0;
  static const double hba1cMax = 22.0;
  static const double egfrMin = 1.0;
  static const double egfrMax = 200.0;
  static const double uacrMin = 0.0;
  static const double uacrMax = 10000.0;
  static const double totalCholesterolMin = 40.0;
  static const double totalCholesterolMax = 600.0;
  static const double hdlMin = 10.0;
  static const double hdlMax = 150.0;
  static const double ldlMin = 10.0;
  static const double ldlMax = 450.0;
  static const double triglyceridesMin = 20.0;
  static const double triglyceridesMax = 3000.0;

  // Profilo antropometrico (`profile`)
  static const double weightKgMin = 20.0;
  static const double weightKgMax = 300.0;
  static const int heightCmMin = 50;
  static const int heightCmMax = 250;

  // Diario alimentare (`meals`)
  static const int mealCaloriesMin = 0;
  static const int mealCaloriesMax = 10000;
  static const int mealCarbsMin = 0;
  static const int mealCarbsMax = 1000;

  // Diario attività fisica (`physical_activities`)
  static const int activityDurationMin = 1;
  static const int activityDurationMax = 1440;
  static const int activityStepsMin = 0;
  static const int activityStepsMax = 200000;

  // ------------------------------------------------------------- Validatori

  static double? parseDouble(String? raw) {
    if (raw == null) return null;
    final v = double.tryParse(raw.trim().replaceAll(',', '.'));
    return (v == null || v.isNaN || v.isInfinite) ? null : v;
  }

  static bool isValidGlucose(double v) =>
      !v.isNaN && !v.isInfinite && v >= glucoseMin && v <= glucoseMax;

  static String? validateGlucose(double? v) {
    if (v == null || !isValidGlucose(v)) {
      return 'Inserisci un valore valido (${glucoseMin.toInt()} .. ${glucoseMax.toInt()} mg/dL)';
    }
    return null;
  }

  static String? validateGlucoseText(String? raw) => validateGlucose(parseDouble(raw));

  static bool isValidPressure(int sys, int dia) =>
      sys >= bpSystolicMin &&
      sys <= bpSystolicMax &&
      dia >= bpDiastolicMin &&
      dia <= bpDiastolicMax &&
      sys > dia;

  static String? validatePressure(num? sys, num? dia) {
    if (sys == null || dia == null) return 'Compila entrambi i valori';
    if (sys < bpSystolicMin || sys > bpSystolicMax) {
      return 'Massima (sistolica): valore tra $bpSystolicMin e $bpSystolicMax mmHg';
    }
    if (dia < bpDiastolicMin || dia > bpDiastolicMax) {
      return 'Minima (diastolica): valore tra $bpDiastolicMin e $bpDiastolicMax mmHg';
    }
    if (sys <= dia) {
      return 'La massima (sistolica) deve essere maggiore della minima (diastolica)';
    }
    return null;
  }

  /// Estrae sistolica e diastolica da una stringa `"120/80"`, `"120-80"`, `"120 / 80"`.
  static ({int systolic, int diastolic})? parsePressureString(String? raw) {
    final cleaned = (raw ?? '').trim();
    final match = RegExp(r'^(\d{2,3})\s*[/\\-]\s*(\d{2,3})$').firstMatch(cleaned);
    if (match == null) return null;
    final sys = int.tryParse(match.group(1)!);
    final dia = int.tryParse(match.group(2)!);
    if (sys == null || dia == null) return null;
    return (systolic: sys, diastolic: dia);
  }

  /// Valida una pressione inserita come stringa `"120/80"`.
  static String? validatePressureString(String? raw) {
    final parsed = parsePressureString(raw);
    if (parsed == null) {
      return 'Formato Sistolica/Diastolica (es. 120/80)';
    }
    return validatePressure(parsed.systolic, parsed.diastolic);
  }

  static bool isValidWeight(double v) =>
      !v.isNaN && !v.isInfinite && v >= weightKgMin && v <= weightKgMax;

  static String? validateWeight(double? v) {
    if (v == null || !isValidWeight(v)) {
      return 'Peso non valido (${weightKgMin.toInt()} .. ${weightKgMax.toInt()} kg)';
    }
    return null;
  }

  static bool isValidHeight(int v) => v >= heightCmMin && v <= heightCmMax;

  static String? validateHeight(int? v) {
    if (v == null || !isValidHeight(v)) {
      return 'Altezza non valida ($heightCmMin .. $heightCmMax cm)';
    }
    return null;
  }

  static String? validateMealCalories(int? v) {
    if (v == null || v < mealCaloriesMin || v > mealCaloriesMax) {
      return 'Calorie: valore tra $mealCaloriesMin e $mealCaloriesMax kcal';
    }
    return null;
  }

  static String? validateMealCarbs(int? v, {bool optional = true}) {
    if (v == null) {
      return optional ? null : 'Carboidrati: valore tra $mealCarbsMin e $mealCarbsMax g';
    }
    if (v < mealCarbsMin || v > mealCarbsMax) {
      return 'Carboidrati: valore tra $mealCarbsMin e $mealCarbsMax g';
    }
    return null;
  }

  static String? validateActivityDuration(int? v) {
    if (v == null || v < activityDurationMin || v > activityDurationMax) {
      return 'Durata: valore tra $activityDurationMin e $activityDurationMax minuti';
    }
    return null;
  }

  static String? validateActivitySteps(int? v, {bool optional = true}) {
    if (v == null) {
      return optional ? null : 'Passi: valore tra $activityStepsMin e $activityStepsMax';
    }
    if (v < activityStepsMin || v > activityStepsMax) {
      return 'Passi: valore tra $activityStepsMin e $activityStepsMax';
    }
    return null;
  }
}
