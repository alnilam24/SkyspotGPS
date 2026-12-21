class_name Tutorial
## Interactive tutorial (data/tutorial.json): four steps checked against gameplay events,
## plus one-time context tips for typical mistakes. State lives in GameState.tutorial.

const NEEDED := ["cockpit", "engine", "wing", "tail", "gear"]
const NEEDED_NAMES := {"cockpit": "Cockpit", "engine": "Motor", "wing": "Flügel", "tail": "Leitwerk", "gear": "Fahrwerk"}   # i18n

static var _airborne := false


static func _tr(s: String) -> String:
	return TranslationServer.translate(s)


static func active() -> bool:
	return GameState.mode == "campaign" and not bool(GameState.tutorial.get("done", true))


static func step_index() -> int:
	return int(GameState.tutorial.get("step", 0))


static func step() -> Dictionary:
	var i := step_index()
	return DB.tutorial[i] if active() and i < DB.tutorial.size() else {}


static func step_id() -> String:
	return str(step().get("id", ""))


## Which of the five essential part kinds the design has.
static func checklist(design: AircraftDesign) -> Array:
	var have := {}
	for p in design.parts:
		have[str(DB.part(p.id).get("cat", ""))] = true
	var out: Array = []
	for c in NEEDED:
		out.append([_tr(NEEDED_NAMES[c]), have.has(c)])
	return out


static func design_ready(design: AircraftDesign) -> bool:
	for row in checklist(design):
		if not row[1]:
			return false
	var s := AircraftStats.compute(design)
	return s.v_max > 0.0 and s.v_takeoff < s.v_max


static func complete_step() -> void:
	if not active():
		return
	GameState.tutorial.step = step_index() + 1
	GameState.add_fp(2)
	_airborne = false
	if step_index() >= DB.tutorial.size():
		GameState.tutorial.done = true
		GameState.add_money(150)
		EventBus.toast.emit(_tr("Tutorial geschafft! +150 T. Ab jetzt hilft Ole nur noch mit Tipps."), "good")
	else:
		EventBus.toast.emit(_tr("Geschafft! Weiter mit: %s") % _tr(step().title), "good")
	EventBus.tutorial_event.emit("step_done")


static func skip() -> void:
	GameState.tutorial.done = true
	EventBus.tutorial_event.emit("step_done")


# ------------------------------------------------------------------ event hooks
static func on_event(id: String) -> void:
	match id:
		"airborne":
			_airborne = true
		"flight_started":
			if step_id() == "build" and design_ready(GameState.design):
				complete_step()


static func on_landed(_ap: String) -> void:
	if step_id() == "fly" and _airborne:
		complete_step()


static func on_mission_completed() -> void:
	if step_id() == "cargo":
		complete_step()


static func on_research() -> void:
	if step_id() == "research":
		complete_step()


# ------------------------------------------------------------------ context tips
## Shows a tip once per game (if tips are enabled in the settings).
static func tip(id: String) -> void:
	if not Settings.show_tips or GameState.mode == "challenge":
		return
	var seen: Dictionary = GameState.tutorial.get("tips", {})
	if seen.has(id) or not DB.tips.has(id):
		return
	seen[id] = true
	GameState.tutorial.tips = seen
	EventBus.toast.emit(_tr(DB.tips[id]), "tip")
