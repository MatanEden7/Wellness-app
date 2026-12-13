#!/usr/bin/env python3
"""Builds the public legal pages (privacy policy, accessibility statement, support)
from the same Markdown the app shows, with the same values (LegalInfo in
LegalDocumentScreen.swift). Output: site/ — static HTML, ready for GitHub Pages or
any free host. Run: python3 tools/build_legal_site.py
"""
import html, pathlib, re, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
LEGAL = ROOT / "Packages/WellnessKit/Sources/WellnessUI/Resources/Legal"
SWIFT = ROOT / "Packages/WellnessKit/Sources/WellnessUI/Screens/Settings/LegalDocumentScreen.swift"
OUT = ROOT / "site"

def info():
    src = SWIFT.read_text(encoding="utf-8")
    def get(name):
        m = re.search(r'static let ' + name + r' = "((?:[^"\\]|\\.)*)"', src)
        if not m: sys.exit(f"LegalInfo.{name} not found")
        return m.group(1).replace('\\"', '"')
    return {"APP_NAME": get("appName"), "OWNER_NAME": get("ownerName"),
            "CONTACT_EMAIL": get("contactEmail"), "UPDATED": get("updated")}

def inline(s):
    s = html.escape(s)
    s = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", s)
    return re.sub(r"([\w.+-]+@[\w-]+\.[\w.]+)", r'<a href="mailto:\1">\1</a>', s)

def render(md):
    out, in_list, title = [], False, ""
    for line in md.splitlines():
        t = line.strip()
        if t.startswith("- "):
            if not in_list: out.append("<ul>"); in_list = True
            out.append(f"<li>{inline(t[2:])}</li>"); continue
        if in_list: out.append("</ul>"); in_list = False
        if not t: continue
        if t.startswith("# "): title = t[2:]; out.append(f"<h1>{inline(title)}</h1>")
        elif t.startswith("## "): out.append(f"<h2>{inline(t[3:])}</h2>")
        else: out.append(f"<p>{inline(t)}</p>")
    if in_list: out.append("</ul>")
    return title, "\n".join(out)

PAGE = """<!DOCTYPE html>
<html lang="he" dir="rtl"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title} · {app}</title>
<style>
body{{font-family:-apple-system,system-ui,"Segoe UI",Arial,sans-serif;max-width:720px;margin:0 auto;padding:24px 20px 64px;line-height:1.65;color:#1c1c1e;background:#fff}}
@media (prefers-color-scheme:dark){{body{{color:#f2f2f7;background:#000}}a{{color:#64a8ff}}}}
h1{{font-size:1.8rem}} h2{{font-size:1.2rem;margin-top:2rem}} nav a{{margin-inline-end:16px}}
</style></head><body>
<nav><a href="index.html">{app}</a><a href="privacy.html">מדיניות פרטיות</a><a href="accessibility.html">הצהרת נגישות</a></nav>
<main>
{body}
</main></body></html>
"""

def main():
    vals = info()
    OUT.mkdir(exist_ok=True)
    for name in ("privacy", "accessibility"):
        md = (LEGAL / f"{name}.he.md").read_text(encoding="utf-8")
        for k, v in vals.items(): md = md.replace("{{" + k + "}}", v)
        title, body = render(md)
        (OUT / f"{name}.html").write_text(PAGE.format(title=html.escape(title), app=html.escape(vals["APP_NAME"]), body=body), encoding="utf-8")
    support = f"""<h1>{html.escape(vals["APP_NAME"])} — תמיכה</h1>
<p>מעקב אחרי ארוחות, אימונים ושינה — הכול נשמר במכשיר שלך.</p>
<h2>יצירת קשר</h2><p>{inline(vals["CONTACT_EMAIL"])}</p>
<h2>שאלות נפוצות</h2>
<p><strong>איפה הנתונים שלי?</strong> במכשיר בלבד. אפשר לייצא גיבוי מתוך הגדרות ← גיבוי ושחזור.</p>
<p><strong>מה נשלח כשסורקים ברקוד?</strong> רק מספר הברקוד, למאגר Open Food Facts, כדי למצוא את המוצר. מוצר ששמרתם נמצא בפעם הבאה במכשיר, בלי לשלוח דבר.</p>
<p><strong>ומה נשלח בחיפוש מוצרים ברשת?</strong> רק טקסט החיפוש, לאותו מאגר, ורק אחרי שבוחרים "חיפוש מוצרים נוספים ברשת". החיפוש הרגיל נעשה במכשיר בלבד.</p>
<p><strong>איך מחברים את Apple Health?</strong> הגדרות ← Apple Health.</p>
<p><strong>איך מוחקים הכול?</strong> הגדרות ← גיבוי ושחזור ← מחק את כל הנתונים.</p>"""
    (OUT / "index.html").write_text(PAGE.format(title="תמיכה", app=html.escape(vals["APP_NAME"]), body=support), encoding="utf-8")
    missing = [k for k in ("OWNER_NAME", "CONTACT_EMAIL") if vals[k].startswith("[")]
    print(f"Wrote {OUT}/index.html, privacy.html, accessibility.html")
    if missing: print("Placeholders still to fill in LegalInfo:", ", ".join(missing))

if __name__ == "__main__":
    main()
