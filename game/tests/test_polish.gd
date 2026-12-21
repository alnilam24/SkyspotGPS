extends "res://tests/test_case.gd"
## Tutorial flow, tips, lexicon, translations and job-board sanity (Meilenstein 7).


func test_tutorial_steps_follow_gameplay() -> void:
	fresh_game()
	check(Tutorial.active(), "Tutorial läuft in neuer Kampagne")
	check_eq(Tutorial.step_id(), "build", "erster Schritt: bauen")
	var fp0 := GameState.fp
	# an empty design does not finish the build step
	var keep := GameState.design
	GameState.design = AircraftDesign.new()
	check(not Tutorial.design_ready(GameState.design), "leerer Entwurf ist nicht flugbereit")
	EventBus.tutorial_event.emit("flight_started")
	check_eq(Tutorial.step_id(), "build", "ohne Flugzeug kein Fortschritt")
	GameState.design = keep
	check(Tutorial.design_ready(GameState.design), "Startflugzeug ist flugbereit")
	EventBus.tutorial_event.emit("flight_started")
	check_eq(Tutorial.step_id(), "fly", "zweiter Schritt: fliegen")
	EventBus.landed.emit("ap_home", 1.0)
	check_eq(Tutorial.step_id(), "fly", "Landen ohne vorheriges Abheben zählt nicht")
	EventBus.tutorial_event.emit("airborne")
	EventBus.landed.emit("ap_home", 1.0)
	check_eq(Tutorial.step_id(), "cargo", "dritter Schritt: Fracht")
	EventBus.mission_completed.emit({"uid": -1, "story": ""}, 2, {})
	check_eq(Tutorial.step_id(), "research", "vierter Schritt: Forschung")
	var money := GameState.money
	EventBus.research_unlocked.emit("nav_range")
	check(not Tutorial.active(), "Tutorial abgeschlossen")
	check_eq(GameState.money, money + 150, "Abschlussbonus")
	check(GameState.fp >= fp0 + 8, "Forschungspunkte pro Schritt")


func test_tutorial_skip_and_other_modes() -> void:
	fresh_game()
	Tutorial.skip()
	check(not Tutorial.active(), "überspringen beendet das Tutorial")
	fresh_game("creative")
	check(not Tutorial.active(), "kein Tutorial im Kreativmodus")
	fresh_game("challenge")
	check(not Tutorial.active(), "kein Tutorial in Herausforderungen")


func test_tips_show_once_and_respect_setting() -> void:
	fresh_game()
	var got: Array = []
	var cb := func(t: String, kind: String): if kind == "tip": got.append(t)
	EventBus.toast.connect(cb)
	var was := Settings.show_tips
	Settings.show_tips = true
	Tutorial.tip("stall")
	Tutorial.tip("stall")
	check_eq(got.size(), 1, "Tipp erscheint nur einmal")
	Tutorial.tip("gibt_es_nicht")
	check_eq(got.size(), 1, "unbekannte Tipps werden ignoriert")
	Settings.show_tips = false
	Tutorial.tip("stress")
	check_eq(got.size(), 1, "abgeschaltete Tipps bleiben stumm")
	Settings.show_tips = was
	EventBus.toast.disconnect(cb)
	for id in ["tail_heavy", "too_heavy", "no_tail", "no_takeoff", "stall", "stress", "part_broken",
			"fuel_low", "hard_landing", "water", "storm", "heavy_cargo", "map", "night"]:
		check(DB.tips.has(id), "Tipp %s vorhanden" % id)


func test_lexicon_entries() -> void:
	check(DB.lexicon.size() >= 8, "Lexikon hat genug Einträge")
	var ids := {}
	for e in DB.lexicon:
		check(str(e.get("title", "")) != "" and str(e.get("text", "")).length() > 80, "Eintrag %s vollständig" % e.get("id", "?"))
		check(not ids.has(e.id), "Lexikon-ID %s eindeutig" % e.id)
		ids[e.id] = true
	for need in ["lift", "drag", "com", "col", "stall"]:
		check(ids.has(need), "Lexikon erklärt %s" % need)


func test_english_translation_complete() -> void:
	var tr_en: Translation = load("res://translations/texte.en.translation")
	check(tr_en != null, "englische Übersetzung geladen")
	var samples := ["Neues Spiel", "Testflug", "Auftrieb", "Schwerpunkt", "Morgenwiese",
		"Tillys Spatz", "Breitflügel M (Holz)", "Gas geben", "NO", "Zu sperrig für diesen Laderaum (braucht %d Einheiten)"]
	for s in samples:
		var t := String(tr_en.get_message(s))
		check(t != "" and (t != s or s.length() <= 2), "Übersetzung für „%s“" % s)
	# every data text must be translated (names, descriptions, story lines)
	var missing := 0
	for p in DB.parts.values():
		for k in ["name", "desc"]:
			if p.has(k) and String(tr_en.get_message(p[k])) == "":
				missing += 1
	for c in Story.chapters():
		for l in c.get("intro", []) + c.get("outro", []):
			if String(tr_en.get_message(l.text)) == "":
				missing += 1
	for t in DB.tips.values():
		if String(tr_en.get_message(t)) == "":
			missing += 1
	check_eq(missing, 0, "alle Datentexte übersetzt")
	TranslationServer.set_locale("en")
	check_eq(TranslationServer.translate("Neues Spiel"), "New game", "Sprachwechsel wirkt")
	TranslationServer.set_locale("de")
	check_eq(TranslationServer.translate("Neues Spiel"), "Neues Spiel", "zurück auf Deutsch")


func test_water_destinations_need_floats() -> void:
	fresh_game("campaign")
	for id in DB.islands:
		GameState.islands_unlocked[id] = true
	var water_without := 0
	for day in range(1, 25):
		for ap in ["ap_home", "ap_lighthouse"]:
			for m in MissionManager.generate(ap, day):
				for dest in [m.to] + m.stops.map(func(s): return s.airport):
					if dest != "" and DB.airport(dest).get("surface", "") == "water":
						water_without += 1
	check_eq(water_without, 0, "ohne Schwimmer keine Wasser-Ziele")
	fresh_game("creative")
	var water_with := 0
	for day in range(1, 25):
		for m in MissionManager.generate("ap_home", day):
			if m.to != "" and DB.airport(m.to).get("surface", "") == "water":
				water_with += 1
	check(water_with > 0, "mit Schwimmern tauchen Wasser-Ziele auf")
