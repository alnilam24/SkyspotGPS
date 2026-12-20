extends Node
## Temporary bootstrap for milestone 1: world + flight.

var world: World
var flight: Node3D


func _ready() -> void:
	world = World.new()
	add_child(world)
	flight = preload("res://scripts/flight/flight.gd").new()
	add_child(flight)
	flight.start(world, "ap_home")
