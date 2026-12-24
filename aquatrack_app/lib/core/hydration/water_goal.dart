/// Pure, evidence-based daily drink goal calculation (ADR-0012).
///
/// Computes a daily DRINKS target (ml, excluding water from food). Mirrors
/// `aquatrack_backend/app/services/water_goal.py` so the Flutter preview always
/// equals what the server saves.
library;

import 'dart:math' as math;

// EFSA fluid Adequate Intakes (drinks only, ~80% of total water AI; valid for
// moderate ambient temperature and PAL 1.6) — Gandy 2015, Table 1
// (https://pmc.ncbi.nlm.nih.gov/articles/PMC4473081/).
const int efsaAdultMaleMl = 2000;
const int efsaAdultFemaleMl = 1600;
const int efsaChild9To13MaleMl = 1600;
const int efsaChild9To13FemaleMl = 1500;
const int efsaChild4To8Ml = 1200;
const int efsaAdultMinAge = 14;
const int efsaChild9To13MinAge = 9;
const int efsaPregnancyAddMl = 300;
const int efsaLactationAddMl = 700;
const double efsaBaselinePal = 1.6;

// Weight and activity slopes from Yamada et al. 2022, Science, Eq. 1
// (https://doi.org/10.1126/science.abm8668), scaled by 0.68 = 0.85 (share of
// water turnover from food and drink, Yamada) x 0.80 (share from drinks, EFSA):
// 14.34 * 0.68 = 9.7512 -> 9.75; 1076 * 0.68 = 731.68 -> 730.
const double weightSlopeMlPerKg = 9.75;
const double activitySlopeMlPerPal = 730.0;

// Product judgement: reference adult weights, PAL cap, hot/humid Vietnam
// climate allowance, rounding step, and adult goal clamp.
const double refWeightMaleKg = 70.0;
const double refWeightOtherKg = 60.0;
const double maxPal = 2.4;
const int climateAllowanceMl = 300;
const int adultMinGoalMl = 1500;
const int adultMaxGoalMl = 4000;
const int roundStepMl = 50;

// Product judgement: Physical Activity Level (PAL) mapped to activity answers.
const Map<String, double> activityPal = {
  'sedentary': 1.4,
  'light': 1.5,
  'moderate': 1.6,
  'active': 1.8,
  'athlete': 2.1,
};
const String defaultActivity = 'moderate';

// Product judgement: occupational PAL increment added to activity PAL.
const Map<String, double> jobPalIncrement = {
  'office': 0.0,
  'mixed': 0.05,
  'field': 0.1,
  'manual': 0.3,
  'sport': 0.3,
};
const String defaultJob = 'office';

// Alias maps unifying onboarding IDs and legacy /water-profile enum values.
const Map<String, String> activityAliases = {
  'very_active': 'athlete',
};
const Map<String, String> jobAliases = {
  'outdoor': 'field',
};
const Map<String, String> healthAliases = {
  // Legacy schema mistranslated "Bệnh thận" (kidney) as "neurological".
  'neurological': 'kidney',
};
const Map<String, String> veggieAliases = {
  'medium': 'mid',
};

const Set<String> medicalAdviceConditions = {'kidney', 'heart'};

/// Single named contribution (ml) to the computed daily drink goal.
class WaterGoalPart {
  final String id;
  final int ml;

  const WaterGoalPart({required this.id, required this.ml});

  @override
  bool operator ==(Object other) =>
      other is WaterGoalPart && other.id == id && other.ml == ml;

  @override
  int get hashCode => Object.hash(id, ml);
}

/// Computed daily drink target with transparent breakdown and medical flag.
class WaterGoalResult {
  final int totalMl;
  final List<WaterGoalPart> breakdown;
  final bool needsMedicalAdvice;

  const WaterGoalResult({
    required this.totalMl,
    required this.breakdown,
    required this.needsMedicalAdvice,
  });
}

String _rawId(String? value) => (value ?? '').trim().toLowerCase();

String normalizeActivityLevel(String? value) {
  final raw = _rawId(value);
  final mapped = activityAliases[raw] ?? raw;
  return activityPal.containsKey(mapped) ? mapped : defaultActivity;
}

String normalizeJobType(String? value) {
  final raw = _rawId(value);
  final mapped = jobAliases[raw] ?? raw;
  return jobPalIncrement.containsKey(mapped) ? mapped : defaultJob;
}

String normalizeVeggieIntake(String? value) {
  final raw = _rawId(value);
  final mapped = veggieAliases[raw] ?? raw;
  return (mapped == 'low' || mapped == 'mid' || mapped == 'high')
      ? mapped
      : 'mid';
}

Set<String> normalizeHealthConditions(Iterable<String>? values) {
  if (values == null) return const {};
  final result = <String>{};
  for (final item in values) {
    final raw = _rawId(item);
    if (raw.isEmpty) continue;
    result.add(healthAliases[raw] ?? raw);
  }
  return result;
}

double _snap6(double value) => (value * 1000000).round() / 1000000.0;

int _roundNearest50HalfUp(double value) {
  final snapped = _snap6(value);
  return ((snapped / roundStepMl) + 0.5).floor() * roundStepMl;
}

int _roundHalfUpSigned(double value) {
  final snapped = _snap6(value);
  final magnitude = (snapped.abs() + 0.5).floor();
  return snapped < 0 ? -magnitude : magnitude;
}

int _baseForAgeAndSex(int age, bool isMale) {
  if (age >= efsaAdultMinAge) {
    return isMale ? efsaAdultMaleMl : efsaAdultFemaleMl;
  }
  if (age >= efsaChild9To13MinAge) {
    return isMale ? efsaChild9To13MaleMl : efsaChild9To13FemaleMl;
  }
  return efsaChild4To8Ml;
}

/// Calculate daily DRINKS target (ml) from body, activity, and health inputs.
WaterGoalResult calculateWaterGoal({
  required String? gender,
  required int age,
  required double weightKg,
  String? activityLevel = defaultActivity,
  String? jobType = defaultJob,
  Iterable<String>? healthConditions,
}) {
  final isMale = _rawId(gender) == 'male';
  final conditions = normalizeHealthConditions(healthConditions);
  final needsMedicalAdvice =
      conditions.any(medicalAdviceConditions.contains);

  final base = _baseForAgeAndSex(age, isMale);

  // Kidney/heart disease (any age) and children (<14) use the plain EFSA base
  // with no personal adjustments and no 1500 ml adult floor.
  if (needsMedicalAdvice || age < efsaAdultMinAge) {
    return WaterGoalResult(
      totalMl: base,
      breakdown: [WaterGoalPart(id: 'base', ml: base)],
      needsMedicalAdvice: needsMedicalAdvice,
    );
  }

  final actKey = normalizeActivityLevel(activityLevel);
  final jobKey = normalizeJobType(jobType);
  final combinedPal =
      ((activityPal[actKey]! + jobPalIncrement[jobKey]!) * 100).round() / 100.0;
  final pal = math.min(maxPal, combinedPal);

  final refWeight = isMale ? refWeightMaleKg : refWeightOtherKg;
  final weightAdj = (weightKg - refWeight) * weightSlopeMlPerKg;
  final activityAdj = _snap6((pal - efsaBaselinePal) * activitySlopeMlPerPal);

  final personalDelta = weightAdj + activityAdj;
  final personalBody = math.max(base.toDouble(), base + personalDelta);
  var rawTotal = personalBody + climateAllowanceMl;

  final parts = <WaterGoalPart>[WaterGoalPart(id: 'base', ml: base)];
  if (personalDelta > 0) {
    final weightMl = _roundHalfUpSigned(weightAdj);
    final activityMl = _roundHalfUpSigned(activityAdj);
    if (weightMl != 0) {
      parts.add(WaterGoalPart(id: 'weight', ml: weightMl));
    }
    if (activityMl != 0) {
      parts.add(WaterGoalPart(id: 'activity', ml: activityMl));
    }
  }

  parts.add(const WaterGoalPart(id: 'climate', ml: climateAllowanceMl));

  if (conditions.contains('lactating')) {
    rawTotal += efsaLactationAddMl;
    parts.add(const WaterGoalPart(id: 'lactating', ml: efsaLactationAddMl));
  } else if (conditions.contains('pregnant')) {
    rawTotal += efsaPregnancyAddMl;
    parts.add(const WaterGoalPart(id: 'pregnant', ml: efsaPregnancyAddMl));
  }

  final rounded = _roundNearest50HalfUp(rawTotal);
  final totalMl = rounded.clamp(adultMinGoalMl, adultMaxGoalMl);

  return WaterGoalResult(
    totalMl: totalMl,
    breakdown: List.unmodifiable(parts),
    needsMedicalAdvice: false,
  );
}
