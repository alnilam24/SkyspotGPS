#!/usr/bin/env python3
"""Collects all translatable German texts (tr() literals in GDScript + text fields in data/*.json)
and merges them into game/translations/texte.csv, keeping existing translations.
Usage: python3 tools/extract_texts.py [--missing]   (--missing lists keys without English text)"""
import csv, json, os, re, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "game")
CSV = os.path.join(ROOT, "translations", "texte.csv")
FIELDS = {"name", "desc", "text", "title", "role", "hint", "sub", "branch", "label"}
CALL = re.compile(r'(?:\b_?tr|TranslationServer\.translate)\(\s*"((?:[^"\\]|\\.)*)"')
# literals handed to tr() indirectly (lookup tables); marked in code with  # i18n
MARK = re.compile(r'"((?:[^"\\]|\\.)*)"')


def gd_texts():
    out = []
    for d, _, files in os.walk(os.path.join(ROOT, "scripts")):
        for f in sorted(files):
            if not f.endswith(".gd"):
                continue
            for line in open(os.path.join(d, f), encoding="utf-8"):
                for m in CALL.finditer(line):
                    out.append(m.group(1).encode().decode("unicode_escape").encode("latin1").decode("utf-8"))
                if "# i18n" in line:
                    for m in MARK.finditer(line.split("# i18n")[0]):
                        if not re.fullmatch(r"[a-z_]+", m.group(1)):
                            out.append(m.group(1))
    return out


def walk(v, out, key=""):
    if isinstance(v, dict):
        for k, x in v.items():
            walk(x, out, k)
    elif isinstance(v, list):
        for x in v:
            walk(x, out, key)
    elif isinstance(v, str) and key in FIELDS and v.strip() and not v.startswith("res://"):
        out.append(v)


def data_texts():
    out = []
    for f in sorted(os.listdir(os.path.join(ROOT, "data"))):
        if f.endswith(".json"):
            d = json.load(open(os.path.join(ROOT, "data", f), encoding="utf-8"))
            walk(d, out)
            if f == "tutorial.json":
                out.extend(d.get("tips", {}).values())
    return out


def main():
    old = {}
    if os.path.exists(CSV):
        with open(CSV, encoding="utf-8", newline="") as fh:
            for row in csv.reader(fh):
                if row and row[0] != "keys":
                    old[row[0]] = row[1] if len(row) > 1 else ""
    keys = []
    seen = set()
    for t in gd_texts() + data_texts():
        if t not in seen and re.search(r"[A-Za-zÄÖÜäöüß]", t):
            seen.add(t)
            keys.append(t)
    if "--missing" in sys.argv:
        for k in keys:
            if not old.get(k):
                print(json.dumps(k, ensure_ascii=False))
        return
    with open(CSV, "w", encoding="utf-8", newline="") as fh:
        w = csv.writer(fh)
        w.writerow(["keys", "en"])
        for k in keys:
            w.writerow([k, old.get(k, "")])
    missing = sum(1 for k in keys if not old.get(k))
    print(f"{len(keys)} Texte, davon {missing} ohne Englisch")


if __name__ == "__main__":
    main()
