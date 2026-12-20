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
  Statische Funktionen nutzen `TranslationServer.translate()`.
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
