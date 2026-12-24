# Wafubi — Evidence-Based Daily Drink Goal Formula

The daily goal in Wafubi is a target for **drinks only** (water, tea, coffee, juice, smoothie, sports drink, etc.), excluding water obtained from food (~20% of total water intake under EFSA assumptions).

One pure function implements this specification in both codebases:
- Backend: `aquatrack_backend/app/services/water_goal.py` (used by both `OnboardingService` and `WaterFormulaService`)
- Flutter: `aquatrack_app/lib/core/hydration/water_goal.dart` (used by the onboarding preview and info sheet)
- Shared proof vectors: `docs/water-goal-vectors.json`

---

## 1. Healthy Adults and Teenagers (Age ≥ 14)

```text
base     = 2000 (male) | 1600 (female, other, or unknown)      # EFSA fluid AI
weight   = (weight_kg - (70 male | 60 otherwise)) * 9.75       # 14.34 * 0.68
activity = (pal - 1.6) * 730                                   # 1076 * 0.68, rounded
climate  = 300                                                 # hot, humid Vietnam
personal = max(base, base + weight + activity) + climate

if lactating:  + 700   (if both pregnant and lactating are selected, add only 700)
elif pregnant: + 300

goal = round_nearest_50_half_up(personal + life_stage)
goal = clamp(goal, 1500, 4000)
```

### Physical Activity Level (`pal`)

`pal = min(2.4, activity_pal + job_increment)`

| Activity ID (and alias) | Vietnamese label | `activity_pal` |
|---|---|---|
| `sedentary` | Ít vận động | 1.4 |
| `light` | Nhẹ nhàng | 1.5 |
| `moderate` (default / unknown) | Vừa phải | 1.6 |
| `active` | Năng động | 1.8 |
| `athlete` (`very_active`) | Rất năng động / VĐV | 2.1 |

| Job ID (and alias) | Vietnamese label | `job_increment` |
|---|---|---|
| `office` (default / unknown) | Văn phòng | +0.00 |
| `mixed` | Hỗn hợp | +0.05 |
| `field` (`outdoor`) | Ngoài trời | +0.10 |
| `manual` | Tay chân | +0.30 |
| `sport` | Thể thao chuyên nghiệp | +0.30 |

---

## 2. Children (Age < 14)

| Age | Male | Female / Other / Unknown |
|---|---|---|
| 9–13 | 1,600 ml | 1,500 ml |
| ≤ 8 (EFSA 4–8, applied to younger ages if entered) | 1,200 ml | 1,200 ml |

Children receive the plain EFSA fluid base only: **no** weight, activity, climate, or pregnancy/lactation adjustment, and **no** 1,500 ml adult floor.

---

## 3. Kidney Disease or Heart Disease (Any Age)

When `kidney` (or legacy alias `neurological`) or `heart` is selected:
- **No** personal adjustments (no weight, activity, climate, or pregnancy/lactation).
- The goal equals the plain EFSA base for that age and sex (2,000 / 1,600 / 1,500 / 1,200 ml).
- The result sets `needs_medical_advice = true`.
- The app must state clearly that this number is only a general reference for healthy people — **not** a treatment limit — and that the user must follow the fluid amount prescribed by their doctor.

---

## 4. Fields That Do Not Affect the Goal

These inputs are still accepted and stored for backwards compatibility with older app versions and habit tracking, but they **do not** modify the daily drink goal:
- `coffee_cups_per_day` (regular coffee drinkers are not dehydrated by moderate coffee intake)
- `alcohol_units_per_day`
- `veggie_intake` (`low`, `mid` / `medium`, `high`)
- `diabetes`, `hypertension`, `gout`

### Supported ID Aliases

| Legacy / Alternate ID | Canonical ID |
|---|---|
| `very_active` | `athlete` |
| `outdoor` | `field` |
| `medium` | `mid` |
| `neurological` | `kidney` |

Unknown activity falls back to `moderate`; unknown job falls back to `office`; unknown gender uses the non-male base (`1600` / `1500` ml). Unknown values never crash.

---

## 5. Drink Hydration Factors

One identical table is used on both backend (`HYDRATION_FACTORS`) and Flutter (`AppConstants.hydrationCoeff` / `DrinkType`). Changes apply only to new or edited logs; historical logs are never rewritten.

| `liquid_type` | Factor | Basis |
|---|---|---|
| `water` | `1.00` | Reference |
| `tea` | `1.00` | Same urine output as water (Maughan et al. 2016) |
| `coffee` | `1.00` | No dehydration in regular drinkers (Killer et al. 2014; Maughan et al. 2016) |
| `sports_drink` | `1.00` | Same urine output as water (Maughan et al. 2016) |
| `juice` | `0.90` | **Approximation** of water content |
| `smoothie` | `0.85` | **Approximation** of water content |
| `other` | `0.90` | **Approximation** of water content |

---

## 6. Worked Examples

- **Nam · 28 tuổi · 60 kg · Vừa phải · Văn phòng**:
  `base = 2000`, `weight = (60 - 70) * 9.75 = -97.5`, `activity = 0` → `max(2000, 1902.5) + 300 = 2300 ml`.
- **Nam · 28 tuổi · 75 kg · Năng động · Hỗn hợp**:
  `base = 2000`, `weight = +48.75`, `pal = 1.8 + 0.05 = 1.85 → activity = +182.5`, `climate = +300` → `2531.25 → 2550 ml`.
- **Nam · 28 tuổi · 100 kg · VĐV · Thể thao**:
  `base = 2000`, `weight = +292.5`, `pal = min(2.4, 2.1 + 0.3) = 2.4 → activity = +584`, `climate = +300` → `3176.5 → 3200 ml`.
- **Nữ · 28 tuổi · 60 kg · Vừa phải · Văn phòng · Mang thai + Cho con bú**:
  `base = 1600`, `climate = +300`, `lactating (overrides pregnant) = +700` → `2600 ml`.
- **Nam · 40 tuổi · 85 kg · Năng động · Tay chân · Bệnh thận**:
  `base = 2000 ml`, `needs_medical_advice = true`.

---

## 7. Sources

- **EFSA Fluid Adequate Intakes** (men 2.0 L, women 1.6 L, boys/girls 9–13 1.6/1.5 L, ages 4–8 1.2 L, ≥14 as adults, pregnancy +0.3 L, lactation +0.6–0.7 L; valid for moderate temperature and PAL 1.6), Table 1 of Gandy 2015: https://pmc.ncbi.nlm.nih.gov/articles/PMC4473081/
- **Weight and activity slopes & heat demand**: Yamada et al. 2022, *Science*, Eq. 1 (*n* = 5,604; explains 47.1% of water-turnover variance): https://doi.org/10.1126/science.abm8668
- **Drink-share scaling factor (`0.68`)**: `0.85` (share of total water turnover coming from food + drink, Yamada et al. 2022) × `0.80` (share of food + drink taken as drinks, EFSA column in Gandy 2015).
- **Coffee hydration**: Killer et al. 2014, *PLoS ONE* — coffee does not dehydrate regular drinkers: https://doi.org/10.1371/journal.pone.0084154
- **Beverage hydration equivalence**: Maughan et al. 2016, *AJCN* — tea, coffee, cola, orange juice, lager, and sports drink produced the same urine output as water: https://doi.org/10.3945/ajcn.115.114769

## 8. Product Judgement (Not Directly From Literature)

The following choices are our own product engineering judgements rather than direct values from the papers above:
- Reference adult weights (`70 kg` male, `60 kg` female/other) used to center the Yamada weight slope around the EFSA fluid AI.
- Mapping of onboarding activity answers to PAL values (`1.4`, `1.5`, `1.6`, `1.8`, `2.1`) and the `2.4` combined PAL cap.
- Occupational PAL increments (`0.0`, `0.05`, `0.1`, `0.3`, `0.3`).
- Flat `+300 ml` climate allowance for hot, humid Vietnam (adults/teens ≥ 14).
- Flooring `base + weight + activity` at the EFSA fluid AI (`base`) so lighter/sedentary adults do not drop below the EFSA reference before adding climate.
- Adult safety clamp `[1500, 4000] ml` and nearest-50 ml half-up rounding.
- Drink water-content approximations: `juice = 0.90`, `smoothie = 0.85`, `other = 0.90`.
- General safety guidance shown in the app: treat the target as a guide, listen to thirst, and avoid drinking more than ~1 L per hour.
