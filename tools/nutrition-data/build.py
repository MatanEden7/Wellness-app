#!/usr/bin/env python3
"""Rebuilds Packages/WellnessKit/Sources/WellnessCatalog/Resources/food_micronutrients.json.

Usage:
    python3 tools/nutrition-data/build.py <path to unzipped USDA SR Legacy CSV folder>

Download (6 MB, public domain):
    https://fdc.nal.usda.gov/fdc-datasets/FoodData_Central_sr_legacy_food_csv_2018-04.zip

For every catalog food, `usda_mapping.py` names its USDA FoodData Central (SR Legacy)
record. Values come from that record. Where USDA did not analyse a field, or the food
has no USDA equivalent, the value falls back to `estimates.py` and the entry says so
('est' / 'src: estimate'), so every number in the app is traceable.
"""
import csv, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
RES = os.path.join(ROOT, "Packages/WellnessKit/Sources/WellnessCatalog/Resources")
sys.path.insert(0, HERE)
from estimates import D as ESTIMATES          # id -> (kcal per 100 g or None, [14 values per 100 g])
from usda_mapping import M as MAPPING, SCALED

ORDER = ["vitaminA", "vitaminC", "vitaminD", "vitaminE", "vitaminK", "vitaminB6", "vitaminB12",
         "folate", "calcium", "iron", "magnesium", "zinc", "potassium", "sodium"]
# USDA nutrient ids (nutrient.csv)
NUTRIENT_IDS = {"1008": "kcal", "1106": "vitaminA", "1105": "retinol", "1162": "vitaminC", "1114": "vitaminD",
                "1109": "vitaminE", "1185": "vitaminK", "1175": "vitaminB6", "1178": "vitaminB12",
                "1190": "folate", "1087": "calcium", "1089": "iron", "1090": "magnesium", "1095": "zinc",
                "1092": "potassium", "1093": "sodium"}

# Share of an *estimated* food's vitamin A that is preformed retinol (0 for plants).
def estimated_retinol_share(food):
    i, c = int(food["id"]), food["category"]
    if c in ("vegetables", "fruit", "legumes", "nutsAndSeeds"): return 0
    if c == "grains": return 1.0 if i == 143 else 0
    if c == "protein": return 0 if i in (8, 43, 44, 45) else 1.0
    if c == "dairy": return 1.0
    if c == "fatsAndOils": return 1.0 if i in (41, 187, 188) else 0
    if c == "condiments": return 1.0 if i in (189, 195) else 0
    if c == "beverages": return 1.0 if i in (50, 51, 131) else 0
    if c == "snacksAndSweets": return 0 if i in (215, 221, 218, 219, 220, 222, 77) else 1.0
    if c == "preparedDishes":
        return {57: 0, 61: 0, 62: 0.5, 63: 1, 64: 1, 65: 0.5, 226: 0.8, 227: 0.8, 228: 0.5, 229: 0.3, 230: 0, 231: 1, 232: 0.7}[i]
    if c == "supplements": return 1.0
    if c == "fastFood": return 0 if i in (105, 109) else 0.8
    raise SystemExit(f"no retinol rule for category {c}")

def main(usda_dir):
    foods = {r["fdc_id"]: r["description"] for r in csv.DictReader(open(os.path.join(usda_dir, "food.csv")))}
    values = {}
    for r in csv.DictReader(open(os.path.join(usda_dir, "food_nutrient.csv"))):
        key = NUTRIENT_IDS.get(r["nutrient_id"])
        if key: values.setdefault(r["fdc_id"], {})[key] = float(r["amount"])
    lowered = {k: v.lower() for k, v in foods.items()}
    catalog = {int(f["id"]): f for f in json.load(open(os.path.join(RES, "starter_foods.json")))}
    assert set(MAPPING) == set(catalog) == set(ESTIMATES), "mapping, estimates and catalog must cover the same ids"

    def resolve(query):
        if query.startswith("fdc:"): return query[4:]
        q = query.lower()
        exact = [k for k, v in lowered.items() if v == q]
        if exact: return exact[0]
        partial = [k for k, v in lowered.items() if q in v]
        if not partial: raise SystemExit(f"no USDA record matches: {query}")
        return min(partial, key=lambda k: len(foods[k]))

    out = {}
    for cid, food in sorted(catalog.items()):
        est_kcal, est = ESTIMATES[cid]
        est_retinol = round(est[0] * estimated_retinol_share(food), 1)
        query = MAPPING[cid]
        if query is None:
            entry = {"per100": est, "retinol": est_retinol, "src": "estimate"}
            if est_kcal is not None: entry["kcal100"] = est_kcal
            out[str(cid)] = entry
            continue
        fdc = resolve(query)
        usda = values[fdc]
        ratio = food["kcal"] / usda["kcal"] if cid in SCALED and usda.get("kcal") else 1.0
        per100, gaps = [], []
        for i, name in enumerate(ORDER):
            if name in usda: per100.append(round(usda[name] * ratio, 3))
            else: per100.append(est[i]); gaps.append(name)
        if "retinol" in usda: retinol = round(usda["retinol"] * ratio, 2)
        else: retinol = est_retinol; gaps.append("retinol")
        entry = {"per100": per100, "retinol": retinol, "src": f"usda:{fdc}" + ("~scaled" if cid in SCALED else "")}
        if food["unit"] not in ("100g", "ml"): entry["kcal100"] = usda["kcal"]
        if gaps: entry["est"] = gaps
        out[str(cid)] = entry

    about = ("Vitamin and mineral content per 100 g (per 100 ml for drinks). 'src' says where each food's values come from: "
             "'usda:<FDC id>' = USDA FoodData Central, SR Legacy (April 2018), lab-analysed reference data; '~scaled' = a derived "
             "product scaled from that record by energy; 'estimate' = no USDA equivalent (regional products, mixed dishes), "
             "approximated from comparable foods. 'est' lists single fields USDA did not analyse for that food, filled with an "
             "estimate. 'retinol' is preformed vitamin A in µg; only it counts toward vitamin A's upper limit. 'kcal100' is "
             "energy per 100 g for foods whose catalog unit is not 100g/ml. Generated by tools/nutrition-data/build.py; do not edit by hand.")
    lines = ["{", '"_about": ' + json.dumps(about) + ",", '"nutrients": ' + json.dumps(ORDER) + ",", '"foods": {']
    items = list(out.items())
    for j, (i, v) in enumerate(items):
        lines.append(f'"{i}": ' + json.dumps(v) + ("," if j < len(items) - 1 else ""))
    lines += ["}", "}"]
    path = os.path.join(RES, "food_micronutrients.json")
    open(path, "w").write("\n".join(lines) + "\n")
    usda_count = sum(1 for e in out.values() if e["src"].startswith("usda"))
    print(f"wrote {path}: {usda_count} USDA-sourced foods, {len(out) - usda_count} estimates")

if __name__ == "__main__":
    if len(sys.argv) != 2: raise SystemExit(__doc__)
    main(sys.argv[1])
