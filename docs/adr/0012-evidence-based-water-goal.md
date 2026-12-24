# ADR-0012: One Evidence-Based Daily Drink Goal Formula

- Status: Accepted
- Date: 2026-12-24

## Context

Wafubi previously computed a user's daily water goal in **three different ways**:

1. `aquatrack_backend/app/services/onboarding_service.py` — `weight * 35 * activity_mul * work_mul * veg_mul + coffee*120 + alcohol*200`, with a broken rounding expression (`int(((goal / 50) + 0.5) * 50)` added 25 ml instead of rounding to 50), an uncapped upper bound (a 100 kg athlete with job `sport` received 7,585 ml/day), and an arbitrary 1,800 ml cap for kidney disease.
2. `aquatrack_backend/app/services/water_formula_service.py` — an additive formula (`weight * 35 * gender + weight * activity_add + job_add + health_add + veggie_add + coffee + alcohol`) used by `/api/v1/water-profile/*` and described in the in-app info sheet, even though onboarding never called it.
3. `aquatrack_app/lib/features/onboarding/body_info_screen.dart` — a third copy inside `calculateGoal()` that diverged from `WaterFormulaService` and rounded differently from `OnboardingService`.

In addition:
- "Bệnh thận" (kidney disease) had been mistranslated as `NEUROLOGICAL` / "Bệnh thần kinh" across `WaterFormulaService`, `app/schemas/water_profile.py`, `water_formula_info_sheet.dart`, and `lib/core/models/water_profile.dart`.
- `PUT /api/v1/users/profile` called `OnboardingService.validate_onboarding_data()` without inspecting the user's saved profile, overwriting saved gender, age, activity, and health conditions with defaults on partial updates.
- Coffee and tea were penalized as diuretics (both in the goal formula and in drink hydration factors), contradicting controlled hydration trials (Killer et al. 2014; Maughan et al. 2016), and backend/Flutter drink factors disagreed on tea, juice, and smoothie.

## Decision

1. **One pure formula per language, proven identical by shared test vectors.**
   - Backend: `aquatrack_backend/app/services/water_goal.py` (`calculate_water_goal`), pure with no DB imports. Both `OnboardingService` and `WaterFormulaService` delegate to it.
   - Flutter: `aquatrack_app/lib/core/hydration/water_goal.dart` (`calculateWaterGoal`), used by `BodyInfoScreen` preview, `EditBodyInfoScreen` medical notice, and `WaterFormulaInfoSheet` worked example.
   - Shared proof: `docs/water-goal-vectors.json` (~27 hand-derived cases) loaded and asserted by both `aquatrack_backend/tests/test_water_goal.py` and `aquatrack_app/test/unit/core/hydration/water_goal_test.dart`.

2. **Evidence-based drinks-only target.**
   - Goal represents **drinks only** (excluding food water), anchored to EFSA Fluid Adequate Intakes (Gandy 2015, Table 1) and adjusted for weight and combined PAL using Yamada et al. 2022 (*Science*, Eq. 1) scaled by `0.68` (`0.85 * 0.80`), plus a `+300 ml` hot/humid Vietnam allowance, EFSA pregnancy (`+300`) / lactation (`+700`, non-stacking), nearest-50 half-up rounding, and a `[1500, 4000] ml` adult clamp.
   - Children (`< 14`) receive only the plain EFSA base (`1600`/`1500` for 9–13, `1200` for ≤ 8) with no adjustments and no 1,500 ml floor.
   - All product-judgement parameters (70/60 kg reference weights, PAL mappings, job increments, 300 ml climate allowance, EFSA base floor, 1500/4000 clamp) are documented explicitly in `aquatrack_backend/aquatrack-water-formula.md`.

3. **Medical safety for kidney and heart disease.**
   - Replace `neurological` / "Bệnh thần kinh" with `kidney` / "Bệnh thận" everywhere while keeping `neurological` accepted as a backwards-compatible alias.
   - When `kidney` or `heart` is selected (any age), skip all personal adjustments, return the plain EFSA base for age and sex, and set `needs_medical_advice = true`. Display a doctor notice next to the goal stating it is a general reference, never a treatment limit, and to follow the doctor's prescribed volume.

4. **Drop unsubstantiated diet/condition modifiers without breaking older clients.**
   - Coffee, alcohol, vegetables, diabetes, hypertension, and gout no longer change the goal, but remain accepted and stored for backwards compatibility.
   - Unify both enum ID families via aliases (`very_active` → `athlete`, `outdoor` → `field`, `medium` → `mid`, `neurological` → `kidney`) with safe defaults for unknown values.

5. **Align drink hydration factors across server and app.**
   - `water`: 1.0, `tea`: 1.0, `coffee`: 1.0, `sports_drink`: 1.0 (Killer et al. 2014; Maughan et al. 2016); `juice`: 0.9, `smoothie`: 0.85, `other`: 0.9 (water-content approximations). Applies to new and edited logs only; existing logs are untouched.

6. **Preserve saved fields on partial profile updates and do not migrate existing goals.**
   - `OnboardingService.validate_onboarding_data` merges incoming fields over the existing user's saved values and falls back to defaults only where the user has no value.
   - Existing users' stored `daily_goal_ml` values are not altered by migration; a user's goal updates only when they save body info or invoke `POST /water-profile/calculate`.

## Consequences

**Positive**
- Onboarding preview, `PUT /users/profile`, `/water-profile/*`, and the in-app formula info sheet all agree on one formula, guaranteed by cross-language vector tests.
- Eliminates extreme 7 L+ targets, the +25 ml rounding bug, the "bệnh thần kinh" mistranslation, and the partial-update data-clobbering bug.
- Drink factors and goal calculations are grounded in peer-reviewed hydration research with clear separation between literature constants and product judgement.

**Negative / Trade-offs**
- Legacy `/water-profile/calculate` response keeps `job_add`, `veggie_add`, `coffee_add`, and `alcohol_add` as `0` for schema compatibility until older clients are retired.
- Existing users keep their previously calculated goals until they edit body info, so older and newly onboarded users may temporarily see goals from different formula generations.
- Onboarding still asks the diet questions (vegetables, coffee, alcohol) even though they no longer change the goal; removing or repurposing those steps is deferred to a dedicated UX pass.

## Revisit when

- Older app builds no longer call legacy `/water-profile/*` endpoints or send `very_active`/`outdoor`/`medium`/`neurological`, allowing legacy enum aliases and zeroed breakdown fields to be retired.
- Dynamic weather/climate integration replaces the fixed `+300 ml` Vietnam climate allowance.
- Product decides to remove or repurpose the diet step in onboarding.
