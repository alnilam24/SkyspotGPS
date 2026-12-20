extends RefCounted
## Base class for tests. Each test_* method runs on a fresh instance; failures are collected.
## Methods may use `await` (e.g. for physics frames) – the runner awaits them.

var failures: Array[String] = []
var tree: SceneTree
var root: Node


func check(cond: bool, text: String) -> void:
	if not cond:
		failures.append(text)


func check_eq(got: Variant, want: Variant, text: String) -> void:
	if got != want:
		failures.append("%s: erwartet %s, bekommen %s" % [text, want, got])


func check_near(got: float, want: float, text: String, tol := 0.001) -> void:
	if absf(got - want) > tol:
		failures.append("%s: erwartet %s ± %s, bekommen %s" % [text, want, tol, got])


func fresh_game(mode := "campaign") -> void:
	GameState.new_game(mode)
