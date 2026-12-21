#!/usr/bin/env python3
"""Merges tools/i18n/*.json (German key -> English) into game/translations/texte.csv."""
import csv, glob, json, os
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
CSV = os.path.join(ROOT, "game", "translations", "texte.csv")
tr = {}
for f in sorted(glob.glob(os.path.join(ROOT, "tools", "i18n", "*.json"))):
    tr.update(json.load(open(f, encoding="utf-8")))
rows = list(csv.reader(open(CSV, encoding="utf-8", newline="")))
n = 0
for r in rows[1:]:
    if r[0] in tr and tr[r[0]]:
        r[1] = tr[r[0]]
        n += 1
with open(CSV, "w", encoding="utf-8", newline="") as fh:
    csv.writer(fh).writerows(rows)
print(f"{n} von {len(rows) - 1} Texten übersetzt")
