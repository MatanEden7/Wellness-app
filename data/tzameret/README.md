# Tzameret — Israeli national nutrition database

Source: Ministry of Health, "מאגר התזונה הלאומי הישראלי" on data.gov.il
(dataset `nutrition-database`), open licence for reuse with credit to the source.
Credit in the app: "מאגר צמרת, משרד הבריאות".

| File | Content | Here |
|---|---|---|
| `moh_mitzrachim.csv` | 4,624 foods and recipes, 85 columns, per 100 g | yes (downloaded 2026-12-13) |
| `moh_matkonim_11.7.2022.csv` | recipe ingredients and amounts | yes (2026-12-13) |
| `moh_yehidot_mida.csv` | units of measure (108 units: cup, spoon, slice, pita…) | yes (2026-12-13) |
| `moh_yehidot_mida_lemitzrachim.csv` | weight per unit per food (household measures) | yes (2026-12-13) |

Raw input for the catalog import (`tools/` script → `WellnessCatalog` resources); the app never reads these files.

Build: `python3 tools/tzameret/build.py` reads `moh_mitzrachim.csv`, `moh_yehidot_mida.csv` and
`moh_yehidot_mida_lemitzrachim.csv` and writes `tzameret_foods.json` plus `tools/tzameret/REPORT.md`
(counts, drop reasons, starter matches). The recipe-ingredient file is not used yet.
