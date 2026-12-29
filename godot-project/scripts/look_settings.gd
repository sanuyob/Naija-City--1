extends RefCounted
class_name LookSettings
## The player's camera and aiming choices, set from the pause menu and
## remembered between sessions.

const PATH := "user://controls.cfg"
## Radians turned per screen unit dragged, at a sensitivity of 1.
const BASE := Vector2(0.0045, 0.0032)
const STEPS := [0.4, 0.55, 0.7, 0.85, 1.0, 1.2, 1.4, 1.65, 1.9, 2.2, 2.6]

static var horizontal := 1.0
static var vertical := 1.0
## Off unless chosen: nothing ever pulls the view or bends a shot by itself.
static var aim_assist := false
## Whether the view settles behind the car while driving and not looking.
static var car_recentre := true
static var _loaded := false

static func load_choice() -> void:
	if _loaded:
		return
	_loaded = true
	var file := ConfigFile.new()
	if file.load(PATH) == OK:
		horizontal = file.get_value("look", "horizontal", horizontal)
		vertical = file.get_value("look", "vertical", vertical)
		aim_assist = file.get_value("look", "aim_assist", aim_assist)
		car_recentre = file.get_value("look", "car_recentre", car_recentre)

static func save_choice() -> void:
	var file := ConfigFile.new()
	file.set_value("look", "horizontal", horizontal)
	file.set_value("look", "vertical", vertical)
	file.set_value("look", "aim_assist", aim_assist)
	file.set_value("look", "car_recentre", car_recentre)
	file.save(PATH)

## One notch slower (-1) or faster (+1).
static func stepped(value: float, by: int) -> float:
	var nearest := 0
	for i in STEPS.size():
		if absf(STEPS[i] - value) < absf(STEPS[nearest] - value):
			nearest = i
	return STEPS[clampi(nearest + by, 0, STEPS.size() - 1)]
