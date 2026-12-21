class_name Story
## Campaign story (data/story.json): chapters with goals that run in parallel.
## Goal types: mission (fixed story mission on a board), research (node done),
## board (N ordinary board missions finished during the chapter), land (stop at an airport).
## Dialogue lines are queued in GameState.story.queue; main shows them with DialogUI.


static func _tr(s: String) -> String:
	return TranslationServer.translate(s)


static func active() -> bool:
	return GameState.mode == "campaign" and not finished() and not chapter().is_empty()


static func finished() -> bool:
	return bool(GameState.story.get("finished", false))


static func chapter_index() -> int:
	return int(GameState.story.get("chapter", 0))


static func chapters() -> Array:
	return DB.story.get("chapters", [])


static func chapter() -> Dictionary:
	var i := chapter_index()
	return chapters()[i] if i < chapters().size() else {}


static func character(id: String) -> Dictionary:
	return DB.story.get("characters", {}).get(id, {})


static func goals() -> Array:
	return chapter().get("goals", [])


static func is_done(goal_id: String) -> bool:
	return GameState.story.get("done", {}).has(goal_id)


## Fresh story state for a new campaign; queues the first chapter's intro.
static func start() -> void:
	GameState.story = {"chapter": 0, "done": {}, "seen": {}, "queue": [], "offers": {}, "board": 0, "finished": false}
	if GameState.mode == "campaign":
		_begin_chapter()


static func ensure_fields() -> void:
	## Saves from older versions lack some keys.
	for k in ["done", "seen", "offers"]:
		if not GameState.story.has(k) or typeof(GameState.story[k]) != TYPE_DICTIONARY:
			GameState.story[k] = {}
	if not GameState.story.has("queue") or typeof(GameState.story.queue) != TYPE_ARRAY:
		GameState.story.queue = []
	GameState.story.board = int(GameState.story.get("board", 0))
	GameState.story.chapter = int(GameState.story.get("chapter", 0))


static func _begin_chapter() -> void:
	var c := chapter()
	if c.is_empty():
		return
	GameState.story.board = 0
	queue_lines(c.get("intro", []))
	check()


static func queue_lines(lines: Array) -> void:
	var q: Array = GameState.story.get("queue", [])
	for l in lines:
		q.append(l)
	GameState.story.queue = q


static func has_queue() -> bool:
	return not GameState.story.get("queue", []).is_empty()


static func pop_queue() -> Array:
	var q: Array = GameState.story.get("queue", [])
	GameState.story.queue = []
	return q


static func progress_text(g: Dictionary) -> String:
	if g.type == "board":
		return "%d/%d" % [mini(int(GameState.story.get("board", 0)), int(g.count)), int(g.count)]
	return ""


## Evaluates research / board / land goals (missions are marked when completed).
static func check(landed_at := "") -> void:
	if not active():
		return
	var hits: Array = []
	for g in goals():
		if is_done(g.id):
			continue
		match g.type:
			"research":
				if GameState.research_done.has(g.node):
					hits.append(g)
			"board":
				if int(GameState.story.get("board", 0)) >= int(g.count):
					hits.append(g)
			"land":
				if landed_at != "" and landed_at == g.airport:
					hits.append(g)
	for g in hits:
		_mark(g, false)
	if not hits.is_empty():
		_check_chapter()


static func _mark(g: Dictionary, then_check := true) -> void:
	if is_done(g.id):
		return
	GameState.story.done[g.id] = true
	queue_lines(g.get("after", []))
	EventBus.story_event.emit("goal:" + str(g.id))
	EventBus.toast.emit(_tr("Ziel erreicht: %s") % _tr(g.text), "good")
	if then_check:
		_check_chapter()


static func _check_chapter() -> void:
	for g in goals():
		if not is_done(g.id):
			return
	var c := chapter()
	var r: Dictionary = c.get("reward", {})
	GameState.add_money(int(r.get("money", 0)))
	GameState.add_fp(int(r.get("fp", 0)))
	queue_lines(c.get("outro", []))
	EventBus.toast.emit(_tr("Kapitel geschafft: %s  +%s · +%d FP") % [_tr(c.title), Economy.format_money(int(r.get("money", 0))), int(r.get("fp", 0))], "good")
	EventBus.story_event.emit("chapter:" + str(c.id))
	GameState.story.chapter = chapter_index() + 1
	GameState.story.offers = {}
	if chapter().is_empty():
		GameState.story.finished = true
		EventBus.story_event.emit("finished")
	else:
		_begin_chapter()


# ------------------------------------------------------------------ hooks
static func on_mission_completed(m: Dictionary) -> void:
	if not active():
		return
	var gid := str(m.get("story", ""))
	if gid == "":
		GameState.story.board = int(GameState.story.get("board", 0)) + 1
		check()
		return
	for g in goals():
		if g.id == gid:
			_mark(g)
			return


static func on_landed(ap_id: String) -> void:
	check(ap_id)


## Story missions waiting on the board of `ap_id` (stable until accepted).
static func offers_for(ap_id: String) -> Array:
	var out: Array = []
	if not active():
		return out
	var offers: Dictionary = GameState.story.get("offers", {})
	for g in goals():
		if g.type != "mission" or is_done(g.id) or g.mission.from != ap_id:
			continue
		if GameState.missions_active.any(func(x): return str(x.get("story", "")) == g.id):
			continue
		if not offers.has(g.id):
			offers[g.id] = MissionManager.build_story(g.mission, g.id)
		out.append(offers[g.id])
	GameState.story.offers = offers
	return out


## Where the open story missions start (for the map and hints).
static func open_mission_airports() -> Array:
	var out: Array = []
	if not active():
		return out
	for g in goals():
		if g.type == "mission" and not is_done(g.id) and not GameState.missions_active.any(func(x): return str(x.get("story", "")) == g.id):
			out.append(g.mission.from)
	return out
