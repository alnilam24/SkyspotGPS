extends "res://tests/test_case.gd"
## Story campaign, research coverage, challenges and the leaderboard.


func test_story_data_is_consistent() -> void:
	fresh_game()
	var chars: Dictionary = DB.story.characters
	check_eq(Story.chapters().size(), 5, "fünf Kapitel")
	check(chars.size() >= 4, "mindestens vier Figuren")
	var ids := {}
	for c in Story.chapters():
		for l in c.get("intro", []) + c.get("outro", []):
			check(l.who == "" or chars.has(l.who), "Figur %s bekannt" % l.who)
		for g in c.goals:
			check(not ids.has(g.id), "Ziel-ID %s eindeutig" % g.id)
			ids[g.id] = true
			match g.type:
				"mission":
					var m: Dictionary = g.mission
					check(DB.mission_types.has(m.type), "Auftragsart %s" % m.type)
					check(not DB.airport(m.from).is_empty(), "Start %s" % m.from)
					check(m.get("to", "") == "" or not DB.airport(m.to).is_empty(), "Ziel %s" % m.get("to", ""))
					check(m.get("cargo", "") == "" or DB.cargo.has(m.cargo), "Fracht %s" % m.get("cargo", ""))
				"research":
					check(DB.research.has(g.node), "Forschung %s" % g.node)


func test_story_first_chapter_flow() -> void:
	fresh_game()
	check(Story.active(), "Geschichte läuft")
	check(Story.has_queue(), "Einleitung wartet")
	Story.pop_queue()
	var offers := Story.offers_for("ap_home")
	check_eq(offers.size(), 2, "zwei Story-Aufträge am Heimatbrett")
	check_eq(Story.offers_for("ap_home")[0].uid, offers[0].uid, "Angebot bleibt stabil")
	var lamp: Dictionary = offers.filter(func(m): return m.story == "c1_lamp")[0]
	check(MissionManager.accept(lamp), "annehmen")
	check(Story.offers_for("ap_home").size() == 1, "angenommener Auftrag verschwindet vom Brett")
	CargoLogic.auto_load(GameState.design, GameState.cargo_hold, lamp.cargo, int(lamp.units), int(lamp.uid))
	var res := MissionManager.deliver_at("ap_lighthouse", 1.0)
	check_eq(res.size(), 1, "geliefert")
	check(Story.is_done("c1_lamp"), "Ziel Leuchtfelsen erledigt")
	check(Story.has_queue(), "Ole freut sich")
	# board goal counts ordinary missions
	Story.on_mission_completed({"story": ""})
	check(not Story.is_done("c1_board"), "1/2 reicht nicht")
	Story.on_mission_completed({"story": ""})
	check(Story.is_done("c1_board"), "2/2 Brettaufträge")
	var money := GameState.money
	Story._mark(Story.goals().filter(func(g): return g.id == "c1_eggs")[0])
	Research.apply("r_chart_forest")
	Story.check()
	check_eq(Story.chapter_index(), 1, "Kapitel 2 beginnt")
	check(GameState.money >= money + 400, "Kapitelbelohnung")
	check(not Story.offers_for("ap_home").is_empty(), "neuer Story-Auftrag in Morgenwiese")


func test_story_runs_to_the_end_and_saves() -> void:
	fresh_game()
	for i in 10:
		if not Story.active():
			break
		for g in Story.goals():
			if g.type == "research":
				Research.apply(g.node)
		Story.check()
		for g in Story.goals():
			Story._mark(g, false)
		Story._check_chapter()
	check(Story.finished(), "Geschichte zu Ende")
	check(not Story.active(), "danach freies Spiel")
	var d := GameState.to_dict()
	GameState.from_dict(JSON.parse_string(JSON.stringify(d)))
	check(Story.finished(), "Ende bleibt nach Laden erhalten")


func test_story_not_in_other_modes() -> void:
	fresh_game()
	GameState.new_game("creative")
	check(not Story.active(), "keine Geschichte im Kreativmodus")
	check(Story.offers_for("ap_home").is_empty(), "keine Story-Aufträge")


func test_every_part_can_be_unlocked() -> void:
	fresh_game()
	var by_research := {}
	for id in DB.research:
		for p in DB.research[id].get("parts", []):
			by_research[p] = true
	for id in DB.part_order:
		check(DB.part(id).get("start", false) or by_research.has(id), "Teil %s erforschbar" % id)
	check(DB.research.size() >= 35, "Forschungsbaum hat %d Knoten" % DB.research.size())


func test_challenges_are_sane() -> void:
	fresh_game()
	var t := Terrain.new()
	check(DB.challenges.size() >= 5, "genug Herausforderungen")
	for ch in DB.challenges:
		check(not DB.airport(ch.to).is_empty(), "%s: Ziel" % ch.id)
		check(ch.has("from") or ch.has("spawn"), "%s: Start" % ch.id)
		if ch.has("spawn"):
			var s: Array = ch.spawn
			check(float(s[1]) > t.height(s[0], s[2]) + 80.0, "%s: Start in der Luft über Gelände" % ch.id)
		var m: Array = ch.medals
		check(float(m[0]) < float(m[1]) and float(m[1]) < float(m[2]), "%s: Medaillen aufsteigend" % ch.id)
		if ch.has("plane"):
			check(DB.presets.has(ch.plane), "%s: empfohlenes Flugzeug" % ch.id)


func test_leaderboard_and_medals() -> void:
	Leaderboard.clear_all()
	var ch := {"id": "t", "medals": [40, 55, 75]}
	check_eq(Leaderboard.medal(ch, 39.0), 3, "Gold")
	check_eq(Leaderboard.medal(ch, 60.0), 1, "Bronze")
	check_eq(Leaderboard.medal(ch, 90.0), 0, "keine")
	check_eq(Leaderboard.submit("t", "Anna", 50.0, "Spatz"), 1, "erster Platz")
	check_eq(Leaderboard.submit("t", "Ben", 45.0, "Spatz"), 1, "schneller = Platz 1")
	check_eq(Leaderboard.submit("t", "Cem", 70.0, "Spatz"), 3, "langsamer = Platz 3")
	check_eq(Leaderboard.best("t"), 45.0, "Bestzeit")
	Leaderboard.clear_all()


func test_floater_preset() -> void:
	fresh_game()
	var s := AircraftStats.compute(AircraftDesign.from_dict(DB.presets.floater.design))
	check(s.v_takeoff < s.v_max, "Wasserflitzer fliegt")
	check(s.com.z < s.col.z, "Schwerpunkt vor Auftrieb")
