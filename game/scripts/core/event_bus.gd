extends Node
## Global signals to decouple systems.

signal money_changed(value: int)
signal fp_changed(value: int)
signal research_unlocked(node_id: String)
signal mission_accepted(mission: Dictionary)
signal mission_completed(mission: Dictionary, stars: int, reward: Dictionary)
signal mission_failed(mission: Dictionary, reason: String)
signal landed(airport_id: String, sink_rate: float)
signal crashed(reason: String)
signal part_broken(part_name: String)
signal discovery_found(disc: Dictionary)
signal toast(text: String, kind: String)
signal tip(tip_id: String)
signal design_changed()
signal settings_changed()
signal story_event(id: String)
signal tutorial_event(id: String)
