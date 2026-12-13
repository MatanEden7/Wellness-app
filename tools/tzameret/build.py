#!/usr/bin/env python3
"""Builds the Tzameret food catalog resource from the Ministry of Health CSV.

    python3 tools/tzameret/build.py

Reads  data/tzameret/moh_mitzrachim.csv            (4,624 foods, per 100 g)
Writes Packages/WellnessKit/Sources/WellnessCatalog/Resources/tzameret_foods.json
       tools/tzameret/REPORT.md                   (counts per drop reason, starter matches)

Stdlib only and deterministic: the same CSV always gives byte-identical output.

Source: "מאגר צמרת, משרד הבריאות" (Israeli national nutrition database,
data.gov.il dataset `nutrition-database`), open licence, credit required.

Curation ("curate, don't dump"): a row is dropped when it would confuse someone
logging what they ate — infant and medical nutrition, nutrition-survey composites,
industrial / raw ingredients, rows whose weight includes inedible parts (pits,
shells, peel), drinking water (the water tracker covers it), rows with missing
macros, and rows whose energy disagrees badly with 4·P + 4·C + 9·F + 7·alcohol.
Cooked dishes and recipes are kept: they are the Israeli home-cooking gap.

Household measures (unit, slice, cup, spoon…) come from `moh_yehidot_mida.csv` (names)
and `moh_yehidot_mida_lemitzrachim.csv` (grams per measure, keyed by the food's `Code`).
"""
from __future__ import annotations

import csv
import json
import re
import sys
import unicodedata
from collections import Counter, OrderedDict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CSV_PATH = ROOT / "data/tzameret/moh_mitzrachim.csv"
STARTER_PATH = ROOT / "Packages/WellnessKit/Sources/WellnessCatalog/Resources/starter_foods.json"
OUT_PATH = ROOT / "Packages/WellnessKit/Sources/WellnessCatalog/Resources/tzameret_foods.json"
REPORT_PATH = ROOT / "tools/tzameret/REPORT.md"
UNITS_PATH = ROOT / "data/tzameret/moh_yehidot_mida.csv"
FOOD_UNITS_PATH = ROOT / "data/tzameret/moh_yehidot_mida_lemitzrachim.csv"

# Household measures offered per food, best first (at most MAX_UNITS). Grams (700)
# and kilograms (2000) are implicit; big packs, jars and cartons are left out.
# English names are ours (the database has Hebrew unit names only).
UNIT_PRIORITY = OrderedDict([
    ("100", "unit"), ("103", "medium unit"), ("102", "small unit"), ("104", "large unit"),
    ("101", "very small unit"), ("105", "very large unit"),
    ("500", "slice"), ("502", "medium slice"), ("501", "thin slice"), ("503", "thick slice"),
    ("800", "portion"), ("802", "medium portion"), ("801", "small portion"), ("803", "large portion"),
    ("200", "cup"), ("201", "measuring cup"), ("207", "cup, chopped"), ("205", "cup, cubed"),
    ("206", "cup, sliced"), ("208", "cup, mashed"), ("202", "mug"),
    ("300", "tablespoon"), ("301", "level tablespoon"), ("302", "heaped tablespoon"),
    ("308", "measuring tablespoon"),
    ("400", "teaspoon"), ("401", "level teaspoon"), ("402", "heaped teaspoon"),
    ("600", "cup (container)"), ("603", "medium cup (container)"), ("602", "small cup (container)"),
    ("604", "large cup (container)"), ("601", "very small cup (container)"),
    ("905", "single-serve pack"), ("903", "bag"), ("901", "pack"), ("902", "bar"),
    ("1104", "can"), ("1101", "small bottle"), ("1100", "bottle"),
    ("1207", "square / cube"), ("1204", "ball"), ("1205", "wedge"), ("1206", "triangle"),
    ("1208", "finger"), ("1202", "stick"), ("1203", "leaf"), ("1229", "small fillet"),
    ("1230", "medium fillet"), ("1231", "large fillet"), ("1211", "clove"), ("1210", "tablet"),
    ("1006", "compote bowl"), ("1005", "soup bowl"), ("1004", "soup plate"),
    ("204", "wine glass"), ("209", "small wine glass"),
])
MAX_UNITS = 5

CREDIT = "מאגר צמרת, משרד הבריאות"

# App micronutrient key -> Tzameret column. Units already match the app's
# (`Micronutrient.unit`): µg for A (RE), D, K, B12, folate; mg for the rest.
MICRO_COLUMNS = OrderedDict([
    ("vitaminA", "vitamin_a_re"),
    ("vitaminC", "vitamin_c"),
    ("vitaminD", "vitamin_d"),
    ("vitaminE", "vitamin_e"),
    ("vitaminK", "vitamin_k"),
    ("vitaminB6", "vitamin_b6"),
    ("vitaminB12", "vitamin_b12"),
    ("folate", "folate"),
    ("calcium", "calcium"),
    ("iron", "iron"),
    ("magnesium", "magnesium"),
    ("zinc", "zinc"),
    ("potassium", "potassium"),
    ("sodium", "sodium"),
])

# Drop reasons, in the order they are checked (a row gets the first that applies).
REASONS = OrderedDict([
    ("survey", "nutrition-survey composite (FFQ-…), not a real food"),
    ("infant", "infant formula, breast milk, baby food"),
    ("medical", "enteral / medical nutrition, meal-replacement and protein supplements"),
    ("industrial", "industrial or raw ingredient (additives, starch syrups, shortening, yeast…)"),
    ("inedible", "weight includes inedible parts (pit, shell, peel, bones)"),
    ("water", "drinking water (the water tracker covers it)"),
    ("missingMacros", "energy or a macro is missing"),
    ("energyMismatch", "energy disagrees badly with 4·P + 4·C + 9·F + 7·alcohol"),
    ("starterDuplicate", "same food as a starter food (the starter is kept)"),
])

INFANT_HE = re.compile(r'תמ"ל|חלב אם|לתינוק|תינוקות|\bפעוטות\b')
INFANT_EN = re.compile(r"infant|for bab(y|ies)|\bbaby\b(?! (kale|corn|carrot|spinach|leaves))|milk, human|"
                       r"porridge.*(materna|b&d)|semolina, uncooked, powder, b&d", re.I)
MEDICAL_HE = re.compile(r'תמ"י|תוסף לארוחה|תוסף חלבון|תחליף לארוחה|תחליף או תוספת לארוחה')
MEDICAL_EN = re.compile(r"medical (formula|food)|meal (supplement|replacement)|protein supplement|"
                        r"ensure|pediasure|dietary fiber", re.I)
INDUSTRIAL_HE = re.compile(r"לתעשי")  # "for industry" (not "מהתעשיה" = store-bought)
INDUSTRIAL_EN = re.compile(
    r"^dextrose$|glucose syrup|maltodextrin|monosodi|lecithin|shortening|hydrogenated|"
    r"^oil, palm|soy protein isolate|protein concentrate|^gums,|pectin|cocoa mass|^alcohol$|"
    r"bee pollen|hydrolyzed|^yeast, |baking (powder|soda)|gelatin, powder|^whey, |dried whey|"
    r"for industry", re.I)
INEDIBLE_HE = re.compile(r"עם גלעין|עם גלעינים|קליפה לא נאכלה|עם חלקים שאינם ראויים|"
                         r"עם קליפה וגבעול|עם קליפה וקצוות|עם קליפה וגרעינים|עם עלים וגבעול|"
                         r"עם עצמות|עם עצם|עם קליפה, ללא מלח|בקליפה")
INEDIBLE_EN = re.compile(r"with pits?\b|with pip|in shell|shell not eaten|skin not consumed|"
                         r"inedible|with bones?\b|with shell|with skin and top|with peel and seeds|"
                         r"with leaves or stalk", re.I)
WATER_EN = re.compile(r"^water\s*(,|$)", re.I)


def num(value: str) -> float | None:
    value = (value or "").strip()
    if not value:
        return None
    try:
        return float(value)
    except ValueError:
        return None


def tidy(name: str) -> str:
    """Official name with whitespace fixed — nothing reworded."""
    name = re.sub(r"\s+", " ", name.replace(" ", " ")).strip()
    name = re.sub(r"\s+,", ",", name)
    name = re.sub(r",(?=\S)", ", ", name)
    name = re.sub(r",\s*,", ",", name)
    name = re.sub(r"\(\s+", "(", name)
    name = re.sub(r"\s+\)", ")", name)
    return name.strip(" ,")


FINALS = str.maketrans("ךםןףץ", "כמנפצ")


def search_key(text: str) -> str:
    """Mirror of `FoodSearch.normalize` (Swift) — used here only to find starter duplicates."""
    text = unicodedata.normalize("NFD", text)
    text = "".join(c for c in text if not ("֑" <= c <= "ׇ" and c not in "־"))
    text = text.lower().translate(FINALS)
    text = re.sub(r"[\"'`׳״’‘”“]", "", text)
    text = re.sub(r"[^\w%]+", " ", text)
    text = text.replace("יי", "י").replace("וו", "ו")
    return re.sub(r"\s+", " ", text).strip()


def drop_reason(row: dict, he: str, en: str) -> str | None:
    if row["smlmitzrach"].startswith("9000") or he.startswith("FFQ") or en.startswith("FFQ"):
        return "survey"
    if INFANT_HE.search(he) or INFANT_EN.search(en):
        return "infant"
    if MEDICAL_HE.search(he) or MEDICAL_EN.search(en):
        return "medical"
    if INDUSTRIAL_HE.search(he) or INDUSTRIAL_EN.search(en):
        return "industrial"
    # `edible` / `psolet` (waste %) on a single food mean its weight includes parts
    # not eaten. On a recipe (makor 4) `psolet` is preparation waste of the
    # ingredients, and the values are already per 100 g of the dish as eaten.
    psolet, edible = num(row["psolet"]), num(row["edible"])
    recipe = row["makor"].strip() == "4"
    if (not recipe and (psolet or 0) >= 1) or (edible is not None and 0 < edible < 1) \
            or INEDIBLE_HE.search(he) or INEDIBLE_EN.search(en):
        return "inedible"
    if WATER_EN.search(en):
        return "water"
    p, f, c, e = (num(row[k]) for k in ("protein", "total_fat", "carbohydrates", "food_energy"))
    if None in (p, f, c, e):
        return "missingMacros"
    if not energy_plausible(row, p, f, c, e):
        return "energyMismatch"
    return None


def energy_plausible(row: dict, p: float, f: float, c: float, e: float) -> bool:
    alcohol = num(row["alcohol"]) or 0
    fiber = num(row["total_dietary_fiber"]) or 0
    polyols = num(row["sugar_alcohols"]) or 0
    # Carbohydrate may or may not include fiber and polyols depending on the source
    # (USDA-derived rows count them in, label rows often don't), so accept any value
    # between the two readings, plus a tolerance.
    high = 4 * p + 4 * c + 9 * f + 7 * alcohol + 2 * fiber
    low = 4 * p + 4 * max(0.0, c - fiber - polyols) + 9 * f + 7 * alcohol
    tolerance = max(25.0, 0.2 * max(e, high))
    return low - tolerance <= e <= high + tolerance


# ---------------------------------------------------------------- category / tags

def category(code: str, he: str, en: str) -> str:
    two = code[:2]
    first = code[:1]
    if two == "34" or he.startswith("סלט ביצים"):
        return "preparedDishes"
    if he.startswith("מרק") or en.lower().startswith("soup"):
        return "preparedDishes"
    if he.startswith("רוטב") or en.lower().startswith(("sauce", "spices", "dressing", "salad dressing")):
        return "condiments"
    if first == "1":
        return "dairy"
    if two in ("21", "22", "23", "24", "25", "26", "31", "32", "33", "59"):
        return "protein"
    if two in ("27", "28"):
        return "preparedDishes"
    if two == "41":
        return "legumes"
    if two in ("42", "43", "44"):
        return "nutsAndSeeds"
    if two in ("53", "54"):
        return "snacksAndSweets"
    if two == "58":
        return "preparedDishes"
    if first == "5":
        return "grains"
    if two == "64" or en.lower().startswith(("juice", "nectar")):
        return "beverages"
    if first == "6":
        return "fruit"
    if first == "7":
        return "vegetables"
    if two == "83":
        return "condiments"
    if first == "8":
        return "fatsAndOils"
    if two in ("92", "93", "94"):
        return "beverages"
    if two == "91":
        return "snacksAndSweets"
    if two == "95":
        return "condiments"
    return "other"


def guarded(pattern: str, flags: int = re.I) -> re.Pattern:
    """An exclusion that only matches at a word start ("oat milk" must not hit "goat milk")."""
    return re.compile(r"(?<![A-Za-z\u05d0-\u05ea])(?:" + pattern + ")", flags | re.I)


def rx(words: str) -> re.Pattern:
    return re.compile(r"\b(" + words + r")", re.I)


MEAT_EN = rx(r"beef|chicken|turkey|lamb|veal|pork|goat|meat\b|sausage|salami|pastrami|liver|"
             r"\bham\b|bacon|duck|goose|hamburger|shawarma|kebab|frankfurter|hot dog|bologna|"
             r"meatball|cholent|giblets|gizzard|tongue|schnitzel|shnitzel|kubbe|kibbe|"
             r"big mac|mcchicken|nuggets|mutton|rabbit|quail|pigeon|venison|spleen|testicle|"
             r"sweetbread|offal|chorizo|jerky|corned")
MEAT_HE = re.compile(r"בשר|עוף|הודו|בקר|כבש|טלה|עגל|חזיר|נקניק|פסטרמה|סלמי|קבב|שווארמה|"
                     r"המבורגר|כבד|חמין|קציצות|ציר בקר|ציר עוף|פרגית|שוקיים|כנפיים|אווז|ברווז")
NOT_MEAT = guarded(r"(chicken|beef|meat|bbq)[- ]flavou?r|flavou?r(ed)?,? (chicken|beef|meat)|"
                   r"meatless|meat substitute|imitation|vegetarian|vegan|soy (protein|chunks|crumbles|"
                   r"granules|schnitzel|burger|patty)|seitan|vegetable (schnitzel|patty)|"
                   r"בטעם (עוף|בשר|בקר)|כמו בקר|צמחוני|טבעוני|טבעול|ללא בשר|שבבי סויה|"
                   r"שניצל (ירק|תירס|סויה|תפו)|liver, (vegetarian|imitation)")
FISH_EN = rx(r"fish|tuna|salmon|sardine|herring|anchov|mackerel|\bcod\b|carp|tilapia|trout|"
             r"\bbass\b|mullet|\bsole\b|hake|gefilte|sea bream|denis|halibut|flounder|pollock|"
             r"caviar|roe|surimi|sushi|whitefish|grouper|perch|plaice|filet-o-fish|bream|"
             r"barramundi|mahi|swordfish|lox")
SHELLFISH_EN = rx(r"shrimp|prawn|crab|lobster|squid|calamari|mussel|clam|oyster|scallop|"
                  r"octopus|seafood|crayfish")
DAIRY_EN = rx(r"milk|cheese|butter|cream|yogh?urt|leben|lebe?n|labane|labneh|whey|kefir|"
              r"ice cream|dairy|ghee|cottage|feta|mozzarella|parmesan|bechamel|custard|"
              r"latte|cappuccino|milkshake|lassi|ricotta|mascarpone|halloumi|tzfatit|"
              r"bulgarian|camembert|brie|gouda|edam|emmental|cheddar|pudding|sahlab|sachleb|"
              r"blintz|cheesecake|casein|curd|quark|chocolate, milk|milk chocolate|kashkaval")
DAIRY_HE = re.compile(r"חלב(?!ה|ון)|גבינ|חמאה|שמנת|יוגורט|לבן\b|לאבנה|קפיר|גלידה|קוטג|מעדן|"
                      r"פודינג|סחלב|מוצרלה|פטה|ריקוטה|צפתית|בולגרית|לאטה|קפוצ'ינו")
NOT_DAIRY = guarded(r"non-?dairy|parve|פרווה|soy milk|soymilk|almond milk|rice milk|oat milk|"
                       r"coconut milk|coconut cream|cream substitute|peanut butter|nut butter|"
                       r"almond butter|cocoa butter|butter ?flavou?r|butternut|"
                       r"cream of tartar|חלב סויה|חלב שקדים|חלב אורז|חלב קוקוס|חלב שיבולת|"
                       r"חמאת בוטנים|חמאת שקדים|חמאת אגוזי|חמאת קקאו|בטעם חמאה|טעם חמאה")
EGG_EN = rx(r"eggs?\b|omelet|omelette|mayonnaise|shakshuka|challah|meringue|custard|"
            r"frittata|quiche|kugel|egg ?noodle|eclair|pancake|waffle|crepe|blintz|"
            r"french toast|sponge|cake|brownie|muffin|madeleine|souffle|schnitzel|shnitzel|"
            r"breaded|coated|latke|fritter|sufganiya|donut|doughnut|hamantasch|rugelach|"
            r"burekas|bourekas|bagel|cookie|biscuit")
EGG_HE = re.compile(r"ביצ|חביתה|שקשוקה|מיונז|חלה|מרנג|קוגל|פשטיד|עוגה|עוגת|עוגיות|עוגייה|"
                    r"שניצל|לביבות|סופגני|פנקייק|קרפ|בלינצ'ס")
GLUTEN_EN = rx(r"wheat|flour|bread|pasta|spaghetti|macaroni|noodle|couscous|bulgu?r|burghul|"
               r"barley|rye|spelt|semolina|pita|pitta|bagel|cracker|cookie|cake|pastry|\bpie\b|"
               r"burekas|bourekas|pizza|matzo|matza|matzah|cereal|breaded|coated|schnitzel|shnitzel|"
               r"crouton|kubbe|kibbe|ptitim|malawach|jachnun|kubana|kubaneh|challah|seitan|beer|"
               r"freekeh|farro|dumpling|pretzel|waffle|pancake|crepe|blintz|biscuit|toast|\bbun\b|"
               r"\broll\b|sambous|lahoh|oats?\b|oatmeal|granola|muesli|wafer|croissant|donut|"
               r"doughnut|rugelach|hamantasch|baklava|kadaif|knafeh|lasagn|ravioli|tortellini|"
               r"gnocchi|dough|phyllo|filo|tortilla|lavash|laffa|wrap|sandwich|burger|"
               r"bamba|bissli|soy sauce|malt|brownie|muffin|eclair|tart|strudel|kugel|"
               r"sufganiya|focaccia|calzone|knish|kreplach|vareniki|pelmeni|empanada")
GLUTEN_HE = re.compile(r"קמח|לחם|פסטה|ספגטי|מקרוני|אטריות|קוסקוס|בורגול|שעורה|שיפון|כוסמין|"
                       r"סולת|פיתה|בייגל|קרקר|עוגיות|עוגה|עוגת|מאפה|פאי|בורקס|פיצה|מצה|"
                       r"דגני בוקר|שניצל|קובה|פתיתים|מלאווח|ג'חנון|קובנה|חלה|בירה|פריקה|"
                       r"כופתאות|בייגלה|ופל|פנקייק|קרפ|בלינצ'ס|טוסט|לחמניי|שיבולת שועל|"
                       r"גרנולה|מוזלי|קרואסון|סופגני|רוגלך|אוזני המן|בקלאווה|קדאיף|כנאפה|"
                       r"לזניה|רביולי|ניוקי|בצק|פילו|טורטייה|לאפה|כריך|סנדוויץ|המבורגר|"
                       r"במבה|ביסלי|רוטב סויה|לביבות|קוגל|פשטידה|קציצות|שטרודל|כיסונ|"
                       r"סמבוסק|חצ'פורי|פוקצ'ה|קלצונה|פריכיות כוסמין")
NOT_GLUTEN = guarded(r"gluten[- ]free|ללא גלוטן|rice (flour|noodle|cake|bread)|corn ?(flour|bread|tortilla)|"
                        r"קמח אורז|קמח תירס|אטריות אורז|פריכיות אורז|קמח שקדים|קמח חומוס|"
                        r"almond flour|chickpea flour|potato flour|קמח תפוחי אדמה|buckwheat|כוסמת|"
                        r"cream of tartar", re.I)
NUTS_EN = rx(r"almond|walnut|pecan|hazelnut|filbert|cashew|pistachio|macadamia|brazil ?nut|"
             r"pine nut|\bnuts?\b|peanut|praline|marzipan|nougat|baklava|bamba|nutella|"
             r"gianduja|frangipane")
NUTS_HE = re.compile(r"שקד|אגוז|פקאן|לוז|קשיו|פיסטוק|מקדמיה|צנובר|בוטנ|פרלין|מרציפן|נוגט|"
                     r"בקלאווה|במבה|נוטלה")
NOT_NUTS = guarded(r"nutmeg|coconut|אגוז מוסקט|butternut|קוקוס|tiger ?nut|water chestnut", re.I)
SOY_EN = rx(r"soy|soya|tofu|edamame|tempeh|miso|soybean")
SOY_HE = re.compile(r"סויה|טופו|אדממה|טמפה|מיסו|טבעול")
NOT_SOY = guarded(r"soy(bean)? oil|soya oil|שמן סויה", re.I)
SESAME_EN = rx(r"sesame|tahini|tehina|halva|halvah|za'?atar|hummus|houmous|baba ghanou?sh|"
               r"sabich|jerusalem bagel|ka'?ak")
SESAME_HE = re.compile(r"שומשום|טחינה|חלבה|זעתר|חומוס(?! גרגרים)|באבא גנוש|סביח|כעך")
NOT_SESAME = guarded(r"chickpeas?,|גרגרי חומוס", re.I)
LEGUME_EN = rx(r"beans?\b|lentil|chickpea|\bpeas?\b|split pea|hummus|houmous|falafel|soy|tofu|"
               r"peanut|fava|\bful\b|mung|edamame|tempeh|lupin|bamba|mejadra|majadra|cowpea")
LEGUME_HE = re.compile(r"שעועית|עדשים|חומוס|אפונה|פלאפל|סויה|טופו|בוטנ|פול\b|מש\b|תורמוס|"
                       r"מג'דרה|במבה|לוביה|טבעול")
NOT_LEGUME = guarded(r"green beans?|string beans?|beans?, (green|string|yellow|wax)|"
                        r"שעועית ירוקה|שעועית צהובה|soy(bean)? oil|שמן סויה|vanilla bean|"
                        r"coffee bean|cocoa bean|jelly bean", re.I)
GRAIN_EN = rx(r"rice|corn|maize|oats?\b|oatmeal|quinoa|buckwheat|millet|sorghum|teff|amaranth|"
              r"popcorn|polenta|cornflakes|cereal|granola|muesli")
GRAIN_HE = re.compile(r"אורז|תירס|שיבולת שועל|קינואה|כוסמת|דוחן|סורגום|טף|פופקורן|פולנטה|"
                      r"קורנפלקס|דגני|גרנולה|מוזלי|דייסה|דייסת")
NOT_GRAIN = guarded(r"cornstarch-free|corned|peppercorn|unicorn|corn oil|שמן תירס", re.I)
PROCESSED_EN = rx(r"sausage|salami|hot dog|frankfurter|bologna|pastrami|deli|luncheon|"
                  r"chips|crisps|candy|candies|soft drink|cola|margarine|instant|powder|"
                  r"snack|wafer|cookie|biscuit|cracker|chocolate|ketchup|mayonnaise|"
                  r"nuggets|bamba|bissli|energy drink|ice cream|syrup|jelly|marshmallow|"
                  r"cornflakes|cereal|spread|frozen meal|ready meal|mcdonald|burger king|"
                  r"pizza hut|domino|kfc|sweetener")
PROCESSED_HE = re.compile(r"נקניק|סלמי|פסטרמה|חטיף|ממתק|סוכרי|משקה קל|מרגרינה|אינסטנט|נמס|"
                          r"עוגיות|ופל|שוקולד|קטשופ|מיונז|נאגטס|במבה|ביסלי|גלידה|סירופ|ג'לי|"
                          r"מרשמלו|דגני בוקר|ממרח|מקדונלדס|בורגר קינג|ארוחה קפואה|ממתיק")


def tags_for(code: str, he: str, en: str, makor: str, carbs: float, cat: str) -> list[str]:
    tags: set[str] = set()
    two = code[:2]
    text = f"{he} | {en}"
    meaty = two in ("21", "22", "23", "24", "25") or \
        ((MEAT_EN.search(en) or MEAT_HE.search(he)) and not NOT_MEAT.search(text))
    if meaty:
        tags.add("meat")
    if two == "26" or FISH_EN.search(en) or re.search(r"(^|\s)דג(\s|,|ים|י\s)|טונה|סלמון|סרדין|"
                                                         r"מקרל|הרינג|בקלה|אמנון|לברק|דניס|"
                                                         r"פורל|קרפיון|בורי|ממולאים דג|סושי", he):
        tags.add("fish")
    if SHELLFISH_EN.search(en) or re.search(r"שרימפס|סרטן|לובסטר|קלמרי|דיונון|מולים|צדפ|"
                                            r"תמנון|פירות ים", he):
        tags.update(("fish", "shellfish"))
    dairy = (code[:1] == "1" and not NOT_DAIRY.search(text)) or \
        ((DAIRY_EN.search(en) or DAIRY_HE.search(he)) and not NOT_DAIRY.search(text))
    if dairy:
        tags.update(("dairy", "animalProduct"))
    if code[:1] == "3" or ((EGG_EN.search(en) or EGG_HE.search(he))
                           and not re.search(r"eggplant|חציל|egg[- ]free|ללא ביצים|טבעוני|vegan",
                                             text, re.I)):
        tags.update(("eggs", "animalProduct"))
    if re.search(r"honey|gelatin|דבש|ג'לטין", text, re.I) and not re.search(r"honeydew|מלון", text, re.I):
        tags.add("animalProduct")
    if (GLUTEN_EN.search(en) or GLUTEN_HE.search(he)) and not NOT_GLUTEN.search(text):
        tags.add("gluten")
    if (NUTS_EN.search(en) or NUTS_HE.search(he) or two == "42") and not NOT_NUTS.search(text):
        tags.add("nuts")
    if (SOY_EN.search(en) or SOY_HE.search(he)) and not NOT_SOY.search(text):
        tags.add("soy")
    if (SESAME_EN.search(en) or SESAME_HE.search(he)) and not NOT_SESAME.search(text):
        tags.add("sesame")
    if (two == "41" or LEGUME_EN.search(en) or LEGUME_HE.search(he)) and not NOT_LEGUME.search(text):
        tags.add("legume")
    if (code[:1] == "5" and two not in ("53", "54", "59")) or \
            ((GRAIN_EN.search(en) or GRAIN_HE.search(he)) and not NOT_GRAIN.search(text)) or \
            "gluten" in tags and cat in ("grains", "snacksAndSweets", "preparedDishes"):
        tags.add("grain")
    # Carb-dense per 100 g; spices and dried herbs are eaten by the pinch, so not them.
    if carbs >= 15 and not (cat == "condiments" and re.match(r"תבלינים|spices", f"{he}|{en}", re.I)):
        tags.add("highCarb")
    if makor in ("2", "3") and cat in ("snacksAndSweets", "beverages", "condiments", "fatsAndOils",
                                       "preparedDishes") \
            or PROCESSED_EN.search(en) or PROCESSED_HE.search(he):
        tags.add("processed")
    order = ["dairy", "gluten", "nuts", "eggs", "shellfish", "soy", "sesame",
             "meat", "fish", "animalProduct", "grain", "legume", "highCarb", "processed"]
    return [t for t in order if t in tags]


def rounded(x: float | None, places: int = 2) -> float | None:
    if x is None:
        return None
    r = round(x, places)
    return 0.0 if r == 0 else r


def load_units() -> tuple[dict[str, str], dict[str, list[tuple[str, float]]]]:
    """Unit names (Hebrew) and, per food `Code`, its household measures in grams."""
    with UNITS_PATH.open(encoding="utf-8-sig", newline="") as fh:
        names = {r["smlmida"].strip(): tidy(r["shmmida"]) for r in csv.DictReader(fh)}
    rank = {code: i for i, code in enumerate(UNIT_PRIORITY)}
    per_food: dict[str, dict[str, float]] = {}
    with FOOD_UNITS_PATH.open(encoding="utf-8-sig", newline="") as fh:
        for r in csv.DictReader(fh):
            unit, grams = r["mida"].strip(), num(r["mishkal"])
            if unit not in rank or grams is None or not 0 < grams < 2000:
                continue
            per_food.setdefault(r["mmitzrach"].strip(), {}).setdefault(unit, grams)
    out = {}
    for food, units in per_food.items():
        ordered = sorted(units.items(), key=lambda kv: rank[kv[0]])
        # Same weight under two names (e.g. "slice" = "medium slice"): keep the first.
        picked, weights = [], set()
        for unit, grams in ordered:
            if round(grams, 1) in weights:
                continue
            weights.add(round(grams, 1))
            picked.append((unit, grams))
        out[food] = picked[:MAX_UNITS]
    return names, out


def main() -> int:
    with CSV_PATH.open(encoding="utf-8-sig", newline="") as fh:
        rows = list(csv.DictReader(fh))
    unit_names, food_units = load_units()
    used_units: Counter = Counter()
    starters = json.loads(STARTER_PATH.read_text(encoding="utf-8"))
    starter_by_key: dict[str, dict] = {}
    for s in starters:
        starter_by_key.setdefault(search_key(s["nameHe"]), s)
    starter_by_en = {s["name"].strip().lower(): s for s in starters}

    kept: list[dict] = []
    dropped: dict[str, list[tuple[str, str]]] = {k: [] for k in REASONS}
    starter_matches: list[tuple[str, str, str]] = []
    seen_codes: set[str] = set()
    seen_names: set[str] = set()
    duplicates = 0

    for row in rows:
        code = row["smlmitzrach"].strip()
        he = tidy(row["shmmitzrach"])
        en = tidy(row["english_name"])
        if not code or not he or code in seen_codes:
            duplicates += 1
            continue
        seen_codes.add(code)
        reason = drop_reason(row, he, en)
        if reason is None:
            starter = starter_by_key.get(search_key(he)) or starter_by_en.get(en.lower())
            if starter is not None:
                reason = "starterDuplicate"
                starter_matches.append((code, he, f'{starter["id"]} {starter["nameHe"]}'))
        if reason:
            dropped[reason].append((code, he))
            continue
        key = search_key(he)
        if key in seen_names:
            duplicates += 1
            continue
        seen_names.add(key)

        p, f, c, e = (num(row[k]) for k in ("protein", "total_fat", "carbohydrates", "food_energy"))
        cat = category(code, he, en)
        micro = [rounded(num(row[col]), 3) for col in MICRO_COLUMNS.values()]
        re_value = num(row["vitamin_a_re"])
        carotene = num(row["carotene"]) or 0
        retinol = None if re_value is None else rounded(max(0.0, re_value - carotene / 6), 1)
        food = OrderedDict()
        food["id"] = f"tz-{code}"
        food["nameHe"] = he
        if en:
            food["name"] = en
        food["kcal"] = rounded(e, 1)
        food["protein"] = rounded(p)
        food["carbs"] = rounded(c)
        food["fat"] = rounded(f)
        fiber = num(row["total_dietary_fiber"])
        if fiber is not None:
            food["fiber"] = rounded(fiber)
        alcohol = num(row["alcohol"]) or 0
        if alcohol > 0:
            food["alcohol"] = rounded(alcohol)
        polyols = num(row["sugar_alcohols"]) or 0
        if polyols > 0:
            food["polyols"] = rounded(polyols)
        food["category"] = cat
        tags = tags_for(code, he, en, row["makor"].strip(), c, cat)
        if tags:
            food["tags"] = tags
        units = food_units.get(row["Code"].strip(), [])
        if units:
            food["units"] = [[unit, rounded(grams, 1)] for unit, grams in units]
            used_units.update(unit for unit, _ in units)
        food["micro"] = micro
        if retinol is not None:
            food["retinol"] = retinol
        kept.append(food)

    kept.sort(key=lambda x: int(x["id"][3:]))
    about = ("Israeli national nutrition database (Tzameret), Ministry of Health, data.gov.il dataset "
             "'nutrition-database', open licence with credit. Values per 100 g. 'micro' follows "
             "'nutrients' (null = not analysed); 'retinol' = vitamin A RE minus carotene/6. "
             "'units' = household measures [unit code, grams] (moh_yehidot_mida_lemitzrachim.csv), names in "
             "the top-level 'units'. "
             "Generated by tools/tzameret/build.py from data/tzameret/moh_mitzrachim.csv; do not edit by hand.")
    lines = ["{",
             f'"_about": {json.dumps(about, ensure_ascii=False)},',
             f'"credit": {json.dumps(CREDIT, ensure_ascii=False)},',
             f'"nutrients": {json.dumps(list(MICRO_COLUMNS), ensure_ascii=False)},',
             '"units": {' + ",".join(
                 f'{json.dumps(code)}:{json.dumps({"he": unit_names[code], "en": UNIT_PRIORITY[code]}, ensure_ascii=False)}'
                 for code in UNIT_PRIORITY if used_units[code]) + "},",
             '"foods": [']
    for i, food in enumerate(kept):
        sep = "," if i < len(kept) - 1 else ""
        lines.append(json.dumps(food, ensure_ascii=False, separators=(",", ":")) + sep)
    lines += ["]", "}"]
    OUT_PATH.write_text("\n".join(lines) + "\n", encoding="utf-8")

    total = len(rows)
    report = ["# Tzameret import report", "",
              "Generated by `tools/tzameret/build.py`; do not edit by hand.", "",
              f"- Rows in CSV: **{total}**",
              f"- Kept: **{len(kept)}**",
              f"- Dropped: **{sum(len(v) for v in dropped.values())}**",
              f"- Duplicate code / name rows skipped: **{duplicates}**",
              f"- Kept foods with household measures: **{sum(1 for f in kept if 'units' in f)}** "
              f"({sum(len(f.get('units', [])) for f in kept)} measures, at most {MAX_UNITS} per food)", "",
              "## Kept per category", "", "| Category | Foods |", "|---|---|"]
    for cat, n in sorted(Counter(f["category"] for f in kept).items(), key=lambda x: -x[1]):
        report.append(f"| {cat} | {n} |")
    report += ["", "## Dropped per reason", "", "| Reason | Rows | Meaning |", "|---|---|---|"]
    for key, meaning in REASONS.items():
        report.append(f"| `{key}` | {len(dropped[key])} | {meaning} |")
    report += ["", "## Starter foods matched (starter kept, Tzameret row skipped)", "",
               "| Tzameret code | Tzameret name | Starter |", "|---|---|---|"]
    for code, he, starter in starter_matches:
        report.append(f"| {code} | {he} | {starter} |")
    for key in REASONS:
        if key == "starterDuplicate":
            continue
        report += ["", f"## Dropped: `{key}`", ""]
        report += [f"- {code} {he}" for code, he in dropped[key]]
    REPORT_PATH.write_text("\n".join(report) + "\n", encoding="utf-8")

    print(f"units: {sum(1 for f in kept if 'units' in f)} foods")
    print(f"kept {len(kept)} of {total}; dropped " +
          ", ".join(f"{k} {len(v)}" for k, v in dropped.items()) + f"; duplicates {duplicates}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
