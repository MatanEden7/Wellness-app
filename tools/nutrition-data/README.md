# Nutrition data

Builds `Packages/WellnessKit/Sources/WellnessCatalog/Resources/food_micronutrients.json`,
the vitamin and mineral content of every catalog food.

## Sources

| What | Source | Status |
|---|---|---|
| Food values (211 of 235 foods) | **USDA FoodData Central, SR Legacy** (April 2018): lab-analysed reference data, public domain | Each food carries its FDC id (`"src": "usda:<id>"`) |
| Food values (24 foods) | Estimates (`estimates.py`) for foods USDA doesn't list: Israeli products (Bamba, Bisli, bourekas, jachnun, malawach, labneh, white cheese), mixed dishes (shakshuka, sabich, shawarma), protein supplements, oat milk, and corn flakes (fortification differs by country) | `"src": "estimate"` |
| Single fields USDA didn't analyse | Estimate for that field only | Listed in the entry's `"est"` |
| Daily goals and upper limits | **Dietary Reference Intakes** (US National Academies / Health Canada); sodium and potassium are the 2019 revision | Pinned by `MicronutrientReferenceTableTests` |

The DRIs are set by expert committees from systematic evidence reviews. The 2019 sodium
and potassium values (including sodium's Chronic Disease Risk Reduction intake) rest on a
commissioned systematic review with meta-analyses.

## Rules encoded

- Vitamin A's upper limit counts **preformed retinol only**, so each food stores its
  retinol separately (USDA nutrient 1105).
- Vitamin E, folate and magnesium upper limits apply to supplements or synthetic forms
  only, so no food limit is set.
- Sodium is a ceiling (CDRR). "Perfect" for sodium is at or under the Adequate Intake.
- The status bands (low under 80%, on track 80–99%, **perfect 100–150%**, more than needed
  above 150%) are a product choice layered on top of the DRIs, not a published standard.

## Rebuild

```bash
curl -LO https://fdc.nal.usda.gov/fdc-datasets/FoodData_Central_sr_legacy_food_csv_2018-04.zip
unzip FoodData_Central_sr_legacy_food_csv_2018-04.zip
python3 tools/nutrition-data/build.py FoodData_Central_sr_legacy_food_csv_2018-04
```

To add a catalog food: add its id to `usda_mapping.py` (a USDA description, `fdc:<id>`,
or `None`) and a fallback row to `estimates.py`, then rebuild. The build fails if any
catalog id is missing from either file.

## Known limits

- Values are for typical US samples; local products and fortification can differ.
- Custom foods have no vitamin data (the app shows the share of calories covered).
- Supplements the user takes aren't counted.
- Bioavailability isn't modelled (for example iron from plants is absorbed less well).
