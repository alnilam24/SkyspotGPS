# Wolkenwerkstatt – Hinweise für die Arbeit am Projekt

Flugzeugbau- und Frachtspiel in **Godot 4 (GDScript)**, exportiert als **Web-Build** (WebGL2,
Compatibility-Renderer, ohne Threads). Vollständige Vorgabe: `GAME_SPEC.md` (wörtlich).
Alles ist eigenständig: keine Assets, Namen oder UI-Elemente aus anderen Spielen.

## Aufbau

```
/                      Web-Export (index.html, index.wasm, index.pck …) – GitHub Pages
/game                  Godot-Projekt
  project.godot        Autoloads: EventBus, Settings, DB, GameState, SaveSystem, Sfx
  data/*.json          ALLE Spielinhalte (Teile, Forschung, Welt, Fracht, Aufträge, Story …)
  scripts/core         Zustand, Wirtschaft, Fracht, Aufträge, Speichern, Sound, Einstellungen
  scripts/aircraft     Teile-Geometrie, Statistik, Aerodynamik, Mesh-Erzeugung, RigidBody
  scripts/world        Terrain (prozedural), Requisiten, Welt-Streaming
  scripts/flight       Flugszene, Kamera
  scripts/ui           HUD, Menüs, Touch-Steuerung
  shaders/             Outline, Wasser
  translations/        texte.csv (Schlüssel = deutscher Text, Spalte en)
  tests/               Headless-Tests (run_tests.tscn)
  tools/               Entwickler-Skripte (z. B. Balancing-Simulation), nicht im Export
/tools                 Shell-Skripte: build_web.sh, run_tests.sh
```

## Befehle

```bash
tools/run_tests.sh            # alle Tests (headless, --fixed-fps 60)
tools/run_tests.sh flight     # nur Tests, deren Datei/Name "flight" enthält
tools/build_web.sh            # Web-Export ins Repo-Root
# Screenshots ohne Browser (Xvfb + OpenGL), z. B. Hangar öffnen und nach 8 s knipsen:
cd game && xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 \
  --resolution 1280x720 res://tools/shot.tscn -- out=/tmp/x secs=9 shots=8 \
  "do=start_new:campaign@0.5,go_hangar@3" [press=throttle_up@1-9] [move=700,330]
```

Godot 4.7.2 liegt als `godot` im PATH; Web-Templates unter
`~/.local/share/godot/export_templates/4.7.2.stable/`.

## Regeln

- Daten gehören nach `game/data/*.json`, nicht in den Code. `DB` lädt sie.
- Keine Platzhalterfunktionen: was angelegt wird, funktioniert.
- Nach jedem Meilenstein: Tests grün, Web-Build erzeugt und im Browser geprüft, Commit auf `main`.
- Ein Flugzeug = **ein** `RigidBody3D` mit zusammengeführtem Mesh (Leistung!), max. 150 Teile.
- Statistik-Panel und Flugmodell nutzen dieselbe Physik (`Aero`), damit Zahlen und Flug übereinstimmen.
- Texte im Code auf Deutsch mit `tr()`; Übersetzung in `translations/texte.csv`.
  Statische Funktionen nutzen `TranslationServer.translate()` (oder ein lokales `_tr()`).
  Texte in Konstanten/Arrays, die erst später durch `tr()` laufen: Zeile mit `# i18n` markieren.
  Ablauf: `python3 tools/extract_texts.py` → fehlende Texte (`--missing`) in `tools/i18n/*.json`
  übersetzen → `python3 tools/apply_translations.py` → `godot --headless --path game --import`.
  `test_polish` prüft, dass alle Datentexte übersetzt sind.
- Spielstand in `user://` (Autosave), Export/Import als Datei.

## Fallen in GDScript / Godot

- `:=` mit Variant-Ausdruck (Dictionary-Zugriff, Ternary) ist ein Parse-Fehler → Typ angeben.
- Keine eigenen Funktionen `_set`, `load` usw. (kollidieren mit Builtins).
- Flächen im Uhrzeigersinn = Vorderseite (`MeshGen.tri` dreht für uns um).
- Kräfte in `_integrate_forces` mit `st.apply_force(f, offset_vom_ursprung_global)`.
- Der Flugzeug-Körper nutzt `DAMP_MODE_REPLACE`; sonst addiert Godot eine Standard-Dämpfung,
  die bei 30 m/s wie 1500 N Luftwiderstand wirkt.
- y = 0 ist Meeresspiegel: Testpisten müssen darüber liegen, sonst gelten die Räder als im Wasser.
- Form-Änderungen während der Physik nur per `call_deferred`.
- `MeshGen.part_mesh(p)` enthält schon Drehung + Spiegelung des Teils: Knoten nur verschieben.
- Licht im Compatibility-Renderer ist sehr empfindlich: Sonnenenergie um 0.06–0.08 wirkt „normal“.
- Gesperrte Inseln und der Kartenrand wirken über `World.push_at()` als Lenk-Schub
  (`Aircraft._storm_push`), nie als Wind – Wind würde die Fluggeschwindigkeit erhöhen und Flügel brechen.
- Die Karte (`MapUI`) wird zeilenweise gebacken (`MapUI.bake_step`, läuft schon im Hauptmenü an).
- Dev-Helfer für das Screenshot-Werkzeug in `main.gd`: `dev_build`, `dev_accept_first`,
  `dev_fly_to:<insel>`, `dev_time:<stunde>`, `show_map`, `dev_dialog_next`, `dev_challenge:<id>`,
  `dev_challenge_done:<sekunden>`, `show_challenges`, `show_creative`, `show_settings`, `show_lexicon`,
  `dev_tutorial`, `dev_lang:en` (Sprache ohne Speichern), `dev_perf` (Draw-Calls, Speicher → Konsole).
- Geschichte: `Story` (statisch) + `data/story.json`; die EventBus-Anbindung sitzt in `GameState._ready`,
  damit sie auch in Tests greift. Dialogzeilen wartet `main._process` ab und zeigt sie mit `DialogUI`.
- Bestenliste liegt getrennt vom Spielstand in `user://bestenliste.json` (`Leaderboard`).
- Hangar-Bedienung (Touch zuerst): Teile-Leiste unten (`editor_ui._build_catalog`, eigenes Scrollen statt
  ScrollContainer – der würde das Hochziehen schlucken). Karte antippen → neben einen Punkt tippen, oder Karte
  hochziehen → `hangar.preview_at/place_at`. Einrasten am nächsten freien Punkt in Bildschirm-Pixeln
  (`hangar._nearest_dot`, großzügiger Radius bei Touch/Ziehen).
- Schrift: `fonts/Nunito-SemiBold.ttf` (statische Instanz + eingefügte Symbole aus `symbole.ttf`), gesetzt in
  `Settings._add_symbol_font` auf `ThemeDB.fallback_font` UND das Default-Theme. Fallback-Ketten wirken im
  Web-Build nicht zuverlässig – fehlende Zeichen deshalb in die Schrift einbauen (fontTools-Merge).
- Flugzeugteile werden glatt schattiert (`MeshGen.detail = 2` + Smooth-Groups in `add_part`), die Welt bleibt
  flach (Low-Poly). Keine Umriss-Linien mehr.
- Dev-Helfer `dev_tap:x;y` simuliert einen Fingertipp.
- Touch erzeugt zusätzlich emulierte Mausereignisse (`DEVICE_ID_EMULATION`); 3D-Eingaben ignorieren diese.
- Boden-Prüfung im Statistik-Panel: `GroundCheck.analyze` (Standlage, Kippen, Schleifen, Heckaufsetzer beim
  Hochziehen, Radlast, Motor-/Fahrwerksrichtung). Hilfen auf der Piste in `Aircraft._integrate_forces`:
  Hochzieh-Hilfe ab Abhebegeschwindigkeit, Lage-Begrenzung (`_rot_limit`), sanfte Drehrate; in der Luft
  begrenzt der Abriss-Schutz das Ziehen (`_alpha_ratio`). Harte Landung zählt nur nach echtem Flug (`_air_peak`).
- Dev-Helfer `dev_code:<Bauplan-Code>` lädt einen Bauplan (z. B. von Spielern gemeldete Flugzeuge nachfliegen).
