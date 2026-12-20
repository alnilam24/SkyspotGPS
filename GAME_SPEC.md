# Auftrag an Claude Code: „Wolkenwerkstatt“ – Flugzeugbau- & Fracht-Spiel in Godot 4 für den Browser

Du bist Lead-Entwickler dieses Projekts. Baue ein vollständiges, spielbares 3D-Spiel in Godot 4 (aktuelle stabile 4.x-Version), GDScript, das als Web-Export (HTML5/WebGL 2) im Browser läuft.

Das Spielprinzip orientiert sich am Genre von Flugzeugbau-Spielen wie Aviassembly: Flugzeug aus Teilen bauen → Frachtaufträge fliegen → Geld und Forschungspunkte verdienen → bessere Teile freischalten → neue Inseln erreichen. Wichtig: Alles muss originell sein: eigener Name, eigene Grafik, eigene Welt, eigene Figuren, Texte, UI-Gestaltung und Teilenamen. Übernimm keine Assets, Texte, Namen, Logos oder UI-Layouts eines bestehenden Spiels. Nur die allgemeinen Spielmechaniken dienen als Vorbild.

## 0. Arbeitsweise

1. Starte im Plan-Modus: Lies diesen Auftrag komplett, stelle offene Fragen und lege dann einen Plan mit Meilensteinen an (siehe Abschnitt 12).
2. Lege eine CLAUDE.md an mit: Projektstruktur, Code-Konventionen, Build-/Test-/Export-Befehlen und den wichtigsten Designregeln aus diesem Auftrag. Speichere diesen Auftrag zusätzlich als GAME_SPEC.md im Projekt.
3. Prüfe zuerst, ob Godot per Kommandozeile verfügbar ist (godot --version). Falls nicht, lade die passende Godot-4-Version und die Web-Export-Templates herunter und dokumentiere den Pfad in CLAUDE.md.
4. Nutze Godot headless zum Importieren, Testen und Exportieren, z. B.: godot --headless --export-release "Web" build/web/index.html
5. Teste den Web-Build lokal mit einem einfachen HTTP-Server (z. B. python3 -m http.server -d build/web 8080) und prüfe die Konsole auf Fehler.
6. Schreibe automatisierte Tests (GUT oder eigene headless-Testszenen) mindestens für: Statistik-Berechnung der Flugzeuge, Fracht-Beladung, Auftragslogik, Speichern/Laden, Wirtschaft.
7. Mache nach jedem Meilenstein einen Git-Commit mit aussagekräftiger Nachricht.
8. Arbeite datengetrieben: Alle Teile, Frachtarten, Aufträge, Forschungsknoten und Inseln als Godot-Resources (.tres) oder JSON in /data, nicht hart im Code.
9. Keine Platzhalter-Funktionen. Jeder Meilenstein endet mit einem lauffähigen Web-Build.

## 1. Technische Rahmenbedingungen (Browser)

- Renderer: Compatibility (WebGL 2).
- Web-Export ohne Thread-Support, damit kein COOP/COEP-Header nötig ist und es auf jedem Static-Host (itch.io, GitHub Pages) läuft.
- Ziel: stabile 60 FPS auf einem Mittelklasse-Laptop in Chrome/Firefox, Download möglichst < 50 MB.
- Performance-Regeln:
  - Flugzeugteile beim Flug zu einem Mesh zusammenführen und Physik über einen RigidBody3D mit zusammengesetzten Kollisionsformen. Nicht jedes Teil als eigener Körper (viele Teile dürfen keinen FPS-Einbruch verursachen).
  - Teile-Limit pro Flugzeug (z. B. 150), mit Anzeige im Editor.
  - Terrain in Chunks mit LOD, begrenzte Sichtweite, Nebel zur Kaschierung.
  - Schatten nur nahe am Spieler, MultiMesh für Bäume/Felsen.
- Speicherstand über user:// (im Browser IndexedDB). Autosave nach jeder Landung und beim Verlassen des Hangars. Spielstand als Datei exportieren/importieren.
- Eingabe: Tastatur + Maus vollwertig, Gamepad optional, alle Belegungen änderbar.
- Sprachen: Deutsch und Englisch (Godot-Übersetzungssystem mit CSV).

## 2. Spielgefühl und Stil

- Gemütlich, zugänglich, leicht verspielt. Kein Hardcore-Simulator. Die Flugphysik ist bewusst vereinfacht („arcadig-glaubwürdig“), aber nachvollziehbar: Wer schwer baut, braucht mehr Auftrieb. Wer zu schnell fliegt, riskiert Strukturschaden.
- Reiz des Spiels: Knobeln am passenden Flugzeug für einen Auftrag (leicht vs. schwer, schnell vs. sparsam, viel Fracht vs. weite Reichweite) und das befriedigende Gefühl, wenn die eigene Konstruktion wirklich abhebt.
- Optik: Low-Poly, flache Farben, eigene warme Palette (Pastell-Türkis, Sand, Koralle, Moosgrün), weiche Beleuchtung, leichter Outline-Shader, Wolken als Low-Poly-Blobs. Alle Modelle selbst aus Godot-Primitiven/CSG gebaut oder prozedural erzeugt.
- Sound: ruhig, per Code erzeugt oder selbst erstellt: Motorbrummen mit Tonhöhe je nach Gas, Wind je nach Geschwindigkeit, Klick-/Snap-Geräusche im Editor, Jingle bei erledigtem Auftrag.

## 3. Hangar / Flugzeug-Editor (Herzstück)

### 3.1 Bedienung
- Orbit-Kamera um das Flugzeug (rechte Maustaste drehen, mittlere schieben, Mausrad zoomen), Taste für Kamera-Reset.
- Links: Teilekatalog in klar sortierten Kategorien und Unterkategorien (z. B. Flügel: Hochauftrieb → widerstandsarm → Leitwerk → Canards; Motoren: Kolben → Turboprop → Jet → Elektro). Jedes Teil mit Icon, Name, Preis und Kurzwerten. Gesperrte Teile ausgegraut mit Hinweis „in Forschung freischalten“.
- Platzieren per Klick an Andockpunkten (Snap), Vorschau als halbtransparenter Geist: grün = gültig, rot = ungültig.
- Drehen in 90°-Schritten (Q/E/R) plus Feinjustierung der Position entlang X/Y/Z (Gizmo-Pfeile oder Pfeiltasten, Schrittweite einstellbar).
- Spiegelmodus (Taste X): Teile werden automatisch symmetrisch zur Mittelebene gesetzt. Die Spiegelebene soll verschiebbar sein.
- Rumpfsegmente sind formbar: Länge strecken, ein Ende verjüngen (Taper), Kanten abrunden (Regler „Rundung“).
- Teile färben aus einer Palette (pro Teil oder per Pinsel-Werkzeug).
- Löschen per Entf/Rechtsklick-Menü, Mehrfachauswahl, Baugruppen kopieren/einfügen, Rückgängig/Wiederholen (Strg+Z/Y).
- Baupläne speichern/laden/umbenennen mit Vorschaubild. Baupläne als Text-Code exportieren/importieren (zum Teilen).
- Direkter Button „Forschung“ im Editor sowie „Testflug“ (Start auf der Hangar-Piste, ohne Fracht, ohne Kosten).
- Die Flugrichtung wird immer durch das Cockpit bestimmt, nicht durch den Motor. Dadurch sind auch Druckpropeller (Pusher) und ungewöhnliche Bauformen möglich.

### 3.2 Live-Statistik-Panel (rechts), bei jeder Änderung aktuell
- Gesamtmasse (leer / vollgetankt / mit aktueller Fracht)
- Gesamtauftrieb, Gesamtwiderstand, Auftrieb/Widerstand-Verhältnis
- Schub und Schub-Gewichts-Verhältnis
- geschätzte Abhebe-, Reise- und Höchstgeschwindigkeit
- strukturelle Höchstgeschwindigkeit (niedrigster Wert aller Flügel/Teile)
- Treibstoffkapazität, Verbrauch, Reichweite in km und Flugzeit
- Frachtkapazität (Volumen-Einheiten und Max-Gewicht)
- Baukosten
- Warnungen im Klartext: „Zu schwer zum Abheben“, „Schwerpunkt hinter Auftriebsmittelpunkt – instabil“, „Kein Fahrwerk“, „Kein Cockpit“, „Kein Leitwerk – kaum steuerbar“

### 3.3 Visualisierungen
- Marker für Schwerpunkt (CoM), Auftriebsmittelpunkt (CoL) und Schubachse.
- Widerstands-Ansicht (Umschalttaste): Teile eingefärbt von grün (wenig) bis rot (viel Widerstand). Einfahrbares Fahrwerk erscheint eingefahren als „Geist“ ohne Widerstand.

## 4. Teile (Startumfang ca. 45, erweiterbar)

Jedes Teil in /data/parts hat: id, Name, Kategorie, Tier, Material, Masse, Preis, Widerstandswert, Auftriebswert (Flügel), Schub/Verbrauch (Motor), Tankvolumen, Frachtvolumen, Max-Frachtgewicht, Strukturgrenze (Max-Geschwindigkeit und Max-G), Andockpunkte, Mesh-Generator-Parameter.

Material-Tiers (in allen Kategorien):
1. Holz/Stoff: billig, leicht, wenig belastbar (Flügel brechen früh)
2. Aluminium: mittel
3. Verbundwerkstoff: teuer, stabil, leicht
4. Experimentell (spät)

Kategorien und Beispiele:
- Cockpits: offenes Holz-Cockpit (1 Sitz), geschlossenes Cockpit, Nasen-Cockpit mit kleinem Frachtfach (z. B. 4 Einheiten), Doppelsitz-Cockpit (Passagier), großes Frachter-Cockpit.
- Rumpfsegmente: Standard, Frachtsegment mit Ladeklappe, Übergangsstück, Heckkonus. Alle streck- und verjüngbar.
- Flügel (feste Presets, nicht frei formbar):
  - Hochauftriebsflügel (viel Auftrieb, viel Widerstand, langsam)
  - widerstandsarme Flügel (wenig Auftrieb, schnell)
  - Doppeldecker-Flügelpaar (kompakt, viel Auftrieb)
  - gepfeilte Flügel (für Jets)
  - Leitwerk: Höhenleitwerk, Seitenleitwerk, V-Leitwerk. Leitwerksteile sind besonders robust, liefern aber wenig Auftrieb.
  - Canards
  - je in Größen S/M/L und mehreren Materialien
  - Ruderflächen sind integriert (Querruder an Flügeln, Höhen-/Seitenruder am Leitwerk)
- Motoren: Holzpropeller-Kolbenmotor (bestes Schub-Preis-Verhältnis, durstig), Sternmotor, Turboprop, Jet, Elektromotor (+ Batterie statt Treibstoff, kurze Reichweite, leise), Mini-Raketen-Booster (Kurzschub als Starthilfe, spät). Motoren können in Rumpf/Gondeln verbaut werden (weniger Widerstand).
- Treibstoff: interne Tanks S/M/L, Außentanks, Flügelspitzen-Pods (Tank oder Fracht).
- Fahrwerk: festes Spornrad, festes Bugrad, einfahrbares Fahrwerk (Taste G), Kufen (Schnee), Schwimmer (Wasserlandung), verstärktes Schwerlastfahrwerk. Fahrwerk hat eine Max-Last und knickt bei Überlast oder zu harter Landung ein.
- Hilfsteile: Bremsschirm, Landeklappen, Radbremsen (Upgrade), Scheinwerfer (Nacht), Haken für Außenlast (spät), Wetterinstrument (für Wetterstations-Aufträge).

## 5. Flugmodell

Vereinfachtes, robustes Modell auf einem RigidBody3D pro Flugzeug (Berechnung in _physics_process, fester Zeitschritt).

- Auftrieb pro Flügelteil: L = lift_value × q × f(alpha), mit Staudruck q = 0,5 × rho × v². f(alpha) steigt linear bis ca. 14° Anstellwinkel, danach Strömungsabriss (starker Abfall). Angriffspunkt am jeweiligen Flügel → realistische Drehmomente.
- Widerstand: Summe der Teilewerte × q + induzierter Anteil proportional zu L². Ausgefahrenes Fahrwerk, Klappen und Bremsschirm erhöhen ihn.
- Schub: stufenloser Gashebel (0–100 %, Shift/Strg oder W/S) plus Umkehrschub (gedrückt halten). Verbrauch proportional zum Gas. Ohne Treibstoff ist Gleitflug möglich.
- Steuerung: Nicken, Rollen, Gieren über Ruderflächen. Wirkung skaliert mit q (bei geringer Geschwindigkeit kaum Ruderwirkung).
- Luftdichte nimmt mit der Höhe ab, Dienstgipfelhöhe ergibt sich automatisch.
- Masse und Schwerpunkt ändern sich dynamisch mit Treibstoff und Fracht.
- Strukturschaden: Überschreitet die Geschwindigkeit die Strukturgrenze eines Flügels oder die G-Last dessen Max-G, bricht das Teil ab (fällt als eigener Körper weg, Flugzeug wird asymmetrisch). Vorher Warnung (Knarzen + HUD-Warnung ab 90 %).
- Boden: Rollreibung, Radbremsen (Taste B, Upgrade), Umkehrschub, Bremsschirm. Zu harte Landung (Sinkrate über Grenze) → Fahrwerksschaden/Zerstörung. Rückwärtsrollen per Umkehrschub möglich.
- Wasser: Schwimmer erzeugen Auftrieb im Wasser, ohne Schwimmer → Bruchlandung.
- Wind (biomabhängig) und Turbulenzen in Bergnähe.
- Zerstörtes Flugzeug: Bergungskosten, Fracht verloren, Respawn am letzten Flugplatz.

HUD: Geschwindigkeit, Höhe, Steig-/Sinkrate, Gashebel, Treibstoff mit Reichweitenschätzung, Fahrwerk-Status, Strukturbelastung (Balken), Abriss-Warnung, Kompass, Richtungspfeil + Entfernung zum Ziel, Auftrags-Timer, G-Anzeige bei zerbrechlicher Fracht.

Kameras: Verfolgerkamera (Standard, weich nachgeführt), freie Orbit-Kamera, Cockpit-Ansicht.

## 6. Welt

- Archipel im offenen Ozean („Brisenarchipel“), ca. 16 × 16 km, Inseln mit Heightmaps + handplatzierten Details.
- Biome und Inseln (5 Hauptinseln + Nebeninseln):
  1. Grüne Startinsel: sanfte Hügel, Fluss, Bauernhöfe, Heimat-Flugplatz mit Hangar. Kurze Wege zum Lernen.
  2. Waldinsel mit Bergen: enge Täler, Aufwinde/Turbulenzen, kurze Grasbahnen.
  3. Wüsteninsel: Hitze = geringere Luftdichte (schlechterer Auftrieb), Mine im Inland, lange Distanzen.
  4. Schnee-/Eisinsel: Kufen-Pisten, starker Wind, Wetterstation.
  5. Vulkan-/Forschungsinsel (Endgame): weit draußen, nur mit großer Reichweite.
  Nebeninseln: Leuchtturm-Felsen, Fischerdorf mit Wasserlandeplatz, Ölplattform.
- Jeder Flugplatz hat: Piste (Länge und Untergrund: Gras, Asphalt, Schnee, Wasser), Tankstelle (Preise je Ort unterschiedlich), Auftragsbrett, Händler, Windsack.
- Gebietsfreischaltung: Entfernte Inseln anfangs nur über Reichweite/Forschung erreichbar. Gesperrte Gebiete zeigen eine Warnung, statt das Flugzeug einfach zu zerstören.
- Tag-Nacht-Zyklus (Geschwindigkeit einstellbar), einfache Wetterzonen (Regen, Nebel, Gegenwind).
- Entdeckungen: versteckte Landeplätze, Aussichtspunkte, Sammelobjekte (z. B. Ballons), die Forschungspunkte geben.

## 7. Fracht und Aufträge

### 7.1 Frachtsystem
- Fracht in Einheiten (Volumen) und kg. Manche Fracht ist leicht und sperrig, andere klein und schwer.
- Belade-Bildschirm vor dem Abflug: links die verfügbare Fracht am Flugplatz, rechts die Frachträume mit freiem Volumen und Gewicht. Live-Vorschau, wie sich Schwerpunkt und Abhebegeschwindigkeit ändern.
- Teillieferungen über mehrere Flüge möglich (sofern der Auftrag es erlaubt), anteilige Bezahlung, Bonus bei Abschluss.

### 7.2 Frachtarten
- Kisten, Werkzeug: Standard
- Obst, Fisch, Krabben: verderblich → Zeitlimit ab Beladung
- Glas, Instrumente, Eier: zerbrechlich → Max-G und sanfte Landung (Sinkrate-Limit)
- Felsbrocken, Erz, Maschinen: schwer → verschiebt Schwerpunkt stark
- Holzstämme, Rotorblätter: sperrig → braucht großen Frachtraum
- Passagiere: Komfort-Bonus bei ruhigem Flug, Abzug bei Turbulenzen/hoher G
- Medizin, Batterien, Ersatzteile: Eilaufträge mit Bonus
- Treibstofffässer: brennbar → Bruchlandung = Totalverlust

### 7.3 Auftragsarten
1. Lieferung A → B (teils mehrere Flüge)
2. Zeitrennen (verderbliche Ware, z. B. 70 Sekunden)
3. Zerbrechliche Lieferung (G- und Landebewertung)
4. Insel-Hopping (mehrere Stationen)
5. Wetterstation: bestimmte Höhe/Position anfliegen und Messung halten
6. Abwurf (spät): Fracht per Fallschirm über Zielmarke abwerfen, z. B. Löschwasser über Waldbrand
7. Passagierflug mit Komfortwertung
8. Story-Aufträge (siehe 8.3)

- Auftragsbretter generieren täglich neue Aufträge aus Vorlagen, passend zu freigeschalteten Inseln. Jeder Auftrag zeigt Fracht, Menge, Ziel, Distanz, Zeitlimit, Belohnung (Geld + Forschungspunkte) und eine Empfehlung („benötigt ca. 12 Einheiten Frachtraum, Reichweite ≥ 6 km“).
- Wertung 1–3 Sterne (Zeit, Landung, Fracht unversehrt) → Bonus.

## 8. Fortschritt, Wirtschaft und Kampagne

### 8.1 Wirtschaft
- Knappes Startkapital. Teile kosten Geld beim Einbau (100 % Rückerstattung beim Ausbau im Hangar). Treibstoff und Reparaturen kosten Geld.
- Einnahmen über Aufträge und einfachen Handel (Waren günstig kaufen, anderswo teurer verkaufen).
- Balance-Ziel: Geld knapp, aber nie frustrierend. Baue ein headless Balancing-Skript, das typische Flugzeuge gegen typische Aufträge simuliert und Gewinn pro Minute ausgibt.

### 8.2 Forschung
- Forschungspunkte (FP) aus Aufträgen, Entdeckungen und Sternen.
- Forschungsbaum mit ca. 35 Knoten in Zweigen: Aerodynamik, Antrieb, Struktur/Material, Fracht, Fahrwerk & Landung, Navigation (Karte, einfacher Autopilot, Wetterradar).
- Knoten kosten FP + Geld und schalten Teile/Upgrades frei (Radbremsen, einfahrbares Fahrwerk, Jet-Antrieb, Schwimmer, Verbundwerkstoff-Flügel, größere Frachträume, Reichweitenanzeige auf der Karte).

### 8.3 Kampagne (eigene Geschichte)
- Kurze, charmante Story mit 3–4 eigenen Figuren (Sprechblasen, keine Sprachausgabe): Du übernimmst die verwaiste Luftfracht-Station deiner Tante im Archipel. Seit einem Sturm sind die Inseln schlecht versorgt, und du baust Schritt für Schritt ein Versorgungsnetz auf. Finale: eine große Lieferung zur abgelegenen Forschungsstation auf der Vulkaninsel.
- Kapitel: (1) Startinsel und Grundlagen, (2) Waldinsel, (3) Wüstenmine, (4) Eisinsel und Wetterstation, (5) Finale.
- Ziel-Spielzeit Kampagne: 8–12 Stunden, danach freies Spiel mit generierten Aufträgen.

### 8.4 Modi
- Kampagne
- Kreativmodus: alle Teile, unbegrenztes Geld, freier Spawn, Wetter/Uhrzeit einstellbar
- Herausforderungen: Zeitrennen mit lokaler Bestenliste (z. B. „Krabben in 30 s zur Eisinsel“)

## 9. UI/UX

- Hauptmenü (Weiter, Neues Spiel, Kreativmodus, Herausforderungen, Einstellungen), Pausemenü.
- Weltkarte (Taste M): Inseln, Flugplätze, Aufträge, eigene Position, Reichweitenkreis des aktuellen Flugzeugs, Wegpunkt setzen.
- Interaktives Tutorial: (1) erstes Flugzeug aus 5 Teilen bauen, (2) abheben und landen, (3) ersten Auftrag beladen und fliegen, (4) Forschung nutzen. Kontextuelle Tipps bei typischen Fehlern („Dein Flugzeug kippt nach hinten: Der Schwerpunkt liegt hinter dem Auftrieb. Verschiebe die Flügel nach hinten oder Gewicht nach vorn.“).
- Lexikon im Spiel, das Auftrieb, Widerstand, Schwerpunkt und Strömungsabriss einfach erklärt.
- Einstellungen: Grafikqualität (Low/Mid/High), Sichtweite, Lautstärken, Maus-Empfindlichkeit, Achsen invertieren, Tastenbelegung, Sprache, Einheiten (km/h oder Knoten).
- Barrierearm: gut lesbare Schrift, farbenblind-freundliche Warnfarben, alle Infos auch als Text.

## 10. Projektstruktur (Vorschlag)

```
/project.godot
/CLAUDE.md
/GAME_SPEC.md
/data/parts/*.tres
/data/cargo/*.tres
/data/missions/*.tres
/data/research/*.tres
/data/islands/*.tres
/scenes/main_menu.tscn
/scenes/hangar/
/scenes/flight/
/scenes/world/
/scenes/ui/
/scripts/core/        # GameState, SaveSystem, Economy, MissionManager, Research
/scripts/aircraft/    # AircraftDesign (Daten), AircraftBuilder (Mesh/Kollision), FlightModel
/scripts/editor/
/scripts/world/
/shaders/             # Wasser, Outline, Himmel
/tests/
/tools/balancing_sim.gd
/export_presets.cfg
```

- Trenne strikt Daten (AircraftDesign als Resource: Teileliste mit Position/Rotation/Farbe/Parametern), Berechnung (statische Werte fürs Statistik-Panel) und Darstellung/Physik.
- Autoloads: GameState, SaveSystem, EventBus, Settings.

## 11. Bewusste Verbesserungen gegenüber typischen Genre-Schwächen

- Gutes Tutorial und Lexikon statt Trial-and-Error ohne Erklärung.
- Radbremsen als frühes Upgrade.
- Verschiebbare Spiegelebene, Druckpropeller möglich, Flugrichtung immer vom Cockpit aus.
- Klar sortierter Teilekatalog, Löschen per Taste, Forschung direkt aus dem Editor.
- Viele Teile ohne FPS-Einbruch (Mesh-Merging, ein Physikkörper).
- Mehr Auftragsvielfalt und Endlos-Modus nach der Kampagne, damit es nicht repetitiv wird.

## 12. Meilensteine (jeweils mit lauffähigem Web-Build, Tests und Commit)

1. Fundament: Projekt, CLAUDE.md, Web-Export-Pipeline, Testinsel mit Piste, festes Testflugzeug, Flugmodell mit HUD und Verfolgerkamera.
2. Editor Basis: Teile-Datenformat, ca. 15 Teile, Snap-Platzierung, 90°-Rotation, Spiegelmodus, Löschen, Rückgängig, Statistik-Panel, Testflug mit dem gebauten Flugzeug.
3. Editor komplett: Feinjustierung, Rumpf strecken/verjüngen/runden, Färben, Baupläne speichern/laden/teilen, CoM/CoL-Marker, Widerstands-Ansicht, Warnungen.
4. Fracht & Aufträge: Frachtarten, Belade-Bildschirm, Auftragsbrett, Zeitrennen, zerbrechliche Fracht, Wertung, Geld, Speichern/Laden.
5. Welt: alle Inseln und Biome, Flugplätze, Tankstellen, Karte, Tag-Nacht, Wetter, Wasserlandung, Strukturschaden.
6. Fortschritt: Forschungsbaum, alle ca. 45 Teile, Material-Tiers, Kampagne mit Story, Kreativmodus, Herausforderungen.
7. Feinschliff: Tutorial, Lexikon, Sound, Übersetzungen, Einstellungen, Performance-Optimierung, Balancing per Skript, finaler Web-Build und kurze Anleitung zum Hochladen auf itch.io.

Beginne jetzt mit dem Plan für Meilenstein 1 und frag mich, wenn eine Entscheidung unklar ist.
