# Wolkenwerkstatt

Ein gemütliches Flugzeugbau- und Frachtspiel für den Browser (Godot 4, WebGL2).
Du erbst Tante Tillys verlassene Frachtstation im Brisenarchipel, baust dir aus Teilen
eigene Flugzeuge und versorgst die Inseln – bis die große Sturmfront besiegt ist.

**Spielen:** https://alnilam24.github.io/SkyspotGPS/ (GitHub Pages, Branch `main`, Ordner `/`)

## Spielmodi

- **Kampagne** – Geschichte in fünf Kapiteln, Aufträge, Forschung, Wirtschaft. Optional mit Tutorial.
- **Herausforderungen** – sieben Zeitrennen mit Medaillen und lokaler Bestenliste.
- **Kreativmodus** – alle Teile, unbegrenztes Geld, freie Uhrzeit und Wetter, Start überall.

## Steuerung (Standard, in den Einstellungen änderbar)

| Fliegen | Taste | | Hangar | Taste |
|---|---|---|---|---|
| Gas mehr / weniger | W, Shift / S, Strg | | Teil setzen | Linksklick auf grünen Punkt |
| Nase runter / hoch | Pfeil hoch / runter | | Kamera drehen / zoomen | rechte Maustaste / Mausrad |
| Rollen | A / D | | Teil drehen | Q / E / R |
| Gieren | Q / E | | Spiegelmodus | X |
| Fahrwerk / Klappen | G / F | | Löschen | Entf |
| Bremse / Umkehrschub / Schirm | B / R / P | | Widerstands-Ansicht | T |
| Booster / Abwurf / Licht | Leertaste / H / L | | Pinsel | K |
| Karte / Kamera / Station | M / C / Enter | | Rückgängig / Wiederholen | Strg+Z / Strg+Y |
| Pause | Esc | | | |

Auf Handy und Tablet erscheinen Touch-Steuerelemente (Steuerknüppel, Gashebel, Knöpfe).
Gamepads werden ebenfalls unterstützt.

## Auf itch.io hochladen

Der Web-Export liegt fertig im Repository-Hauptordner. Die Dateien sind:
`index.html`, `index.js`, `index.wasm`, `index.pck`, `index.png`, `index.icon.png`,
`index.apple-touch-icon.png`, `index.audio.worklet.js`, `index.audio.position.worklet.js`.

1. Diese Dateien in **ein ZIP** packen (ohne Unterordner), z. B.:
   ```bash
   zip wolkenwerkstatt-web.zip index.*
   ```
2. Auf itch.io: *Create new project* → **Kind of project: HTML**.
3. ZIP hochladen und **„This file will be played in the browser“** anhaken.
4. *Embed options*: Viewport **1280 × 720**, **„Mobile friendly“** und **„Fullscreen button“** anhaken.
5. **„SharedArrayBuffer support“ wird NICHT gebraucht** – der Export läuft ohne Threads und
   funktioniert deshalb auch in Browsern und auf Seiten ohne besondere Header.
6. Speichern, Seite auf *Public* stellen – fertig.

Spielstände liegen im Browser-Speicher (IndexedDB) der jeweiligen Seite. Über das Pausemenü
lässt sich ein Spielstand als Datei exportieren und im Hauptmenü wieder importieren –
so kann man z. B. von GitHub Pages zu itch.io umziehen.

## Selbst bauen

Voraussetzung: Godot **4.7.2** mit Web-Export-Vorlagen.

```bash
tools/run_tests.sh        # Headless-Tests
tools/build_web.sh        # Web-Export ins Hauptverzeichnis
python3 tools/extract_texts.py           # neue Texte in game/translations/texte.csv übernehmen
python3 tools/extract_texts.py --missing # Texte ohne englische Übersetzung anzeigen
python3 tools/apply_translations.py      # Übersetzungen aus tools/i18n/*.json eintragen
```

Lokal testen: `python3 -m http.server` im Hauptordner, dann http://localhost:8000 öffnen.

Balancing-Simulation (Einnahmen pro Minute, machbare Aufträge je Ausbaustufe):

```bash
cd game && godot --headless --path . res://tools/balancing_sim.tscn
```

## Technik

- Godot 4.7, GDScript, Compatibility-Renderer (WebGL2), Web-Export ohne Threads.
- Alle Spielinhalte (Teile, Forschung, Inseln, Fracht, Aufträge, Geschichte, Lexikon) liegen als
  JSON in `game/data/` und lassen sich ohne Code ändern.
- Ein Flugzeug ist ein einziger Physikkörper mit zusammengeführtem Mesh (bis 150 Teile).
  Statistik-Panel und Flugmodell rechnen mit derselben Aerodynamik.
- Insel-Gelände ist prozedural; alle Modelle, Klänge und Grafiken werden im Spiel erzeugt.
- Sprachen: Deutsch (Original) und Englisch (`game/translations/texte.csv`).
- Leistung (Hangar und Flug über den Inseln): etwa 100–200 Draw-Calls und höchstens rund
  75 000 Dreiecke pro Bild, ~55–65 MB Arbeitsspeicher. Qualität „Niedrig“ in den
  Einstellungen reduziert Schatten, Bäume und Geländedetails für schwächere Geräte.

Hinweise für die Weiterentwicklung stehen in `CLAUDE.md`, die vollständige Vorgabe in `GAME_SPEC.md`.
