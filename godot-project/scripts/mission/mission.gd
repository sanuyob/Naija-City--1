extends Node
class_name Mission
## One mission in a district: what is left to do, how he is doing it, and the
## stars at the end.

signal completed(stars: int)

## Set by tests that want the district without anyone shooting.
static var calm := false

## Seconds within which the speed star is won, by mission.
const PAR := {1: 300.0, 2: 480.0}
## Health he may lose and still win the untouched star.
const HARM_ALLOWED := 100
const ACCURACY := 0.35

var number := 1
var title := ""
var player: UrbanPlayer
var hud: UrbanHUD
var captive: Captive

var elapsed := 0.0
var shots := 0
var hits := 0
var harm := 0
var deaths := 0
var captive_hurt := false
var done := false
var failed := false
var stars := 0
var _health := 100
var _controls: TouchControls

func _ready() -> void:
	name = "Mission"
	_health = player.health
	player.weapon_fired.connect(func(): shots += 1)
	player.hit_confirmed.connect(func(_r, amount, _k, _t, _p):
		if amount > 0:
			hits += 1)
	player.health_changed.connect(func(current: int, _maximum: int):
		harm += maxi(0, _health - current)
		_health = current)
	player.player_died.connect(func(): deaths += 1)
	if captive:
		captive.freed.connect(func(): hud.show_toast("HOSTAGE FREED", 2.0))
		captive.hurt_by_player.connect(func():
			captive_hurt = true
			hud.show_toast("CHECK YOUR FIRE - THAT IS THE HOSTAGE", 1.5))
		captive.killed.connect(_fail)
	hud.mission = self

func objective() -> String:
	if failed:
		return "MISSION FAILED"
	if done:
		return "MISSION %d COMPLETE" % number
	var left := hud.alive_count()
	var parts: Array[String] = []
	if left > 0:
		parts.append("HOSTILES %d" % left)
	if captive and not captive.free_now:
		parts.append("RESCUE THE HOSTAGE")
	return "MISSION %d  -  %s" % [number, "  -  ".join(parts)]

## For the mission panel: [what is asked, whether it is done].
func checklist() -> Array:
	var left := hud.alive_count()
	var lines := [["Raiders down" if left == 0 else "Beat the raiders (%d left)" % left, left == 0]]
	if captive:
		lines.append(["Hostage freed" if captive.free_now else "Rescue the hostage (0 / 1)", captive.free_now])
	return lines

## The five stars, each for one thing, and why.
static func rate(mission: int, seconds: float, fired: int, landed: int, lost: int, died: int, hostage_hurt: bool) -> Dictionary:
	var accurate := fired == 0 or float(landed) / fired >= ACCURACY
	var lines := [
		["Mission complete", true],
		["Never went down", died == 0],
		["Lost no more than %d health" % HARM_ALLOWED, lost <= HARM_ALLOWED],
		["Accuracy %d%% (needs %d%%)%s" % [100 if fired == 0 else mini(100, roundi(100.0 * landed / fired)), roundi(ACCURACY * 100), ", hostage unharmed" if mission == 1 else ""], accurate and not hostage_hurt],
		["Finished in %s (under %s)" % [_clock(seconds), _clock(PAR.get(mission, 300.0))], seconds <= PAR.get(mission, 300.0)],
	]
	var count := 0
	for line: Array in lines:
		count += 1 if line[1] else 0
	return {"stars": count, "lines": lines}

static func _clock(seconds: float) -> String:
	return "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]

func _process(delta: float) -> void:
	_show_button()
	if done or failed:
		return
	elapsed += delta
	if hud.enemies.size() > 0 and hud.alive_count() == 0 and (captive == null or captive.free_now) and player.is_alive:
		_complete()

## A button by the hostage.
func _show_button() -> void:
	if captive == null or hud.controls == null:
		return
	if _controls == null:
		_controls = hud.controls
		_controls._add("rescue", "FREE\nHOSTAGE", Vector2.ZERO, 54, Color(0.1, 0.55, 0.3), "rescue")
		_controls.pressed.connect(func(id: String):
			if id == "rescue":
				captive.release())
	_controls.buttons.rescue.from = Vector2(_controls.size.x * 0.41, _controls.size.y * 0.47) - _controls.size
	var show := captive.in_reach()
	if show and not _controls.extra.has("rescue"):
		_controls.extra.append("rescue")
	elif not show:
		_controls.extra.erase("rescue")

func _unhandled_input(event: InputEvent) -> void:
	if captive and event.is_action_pressed("interact"):
		captive.release()

func _complete() -> void:
	done = true
	var result := rate(number, elapsed, shots, hits, harm, deaths, captive_hurt)
	stars = result.stars
	Progress.record(number, stars)
	completed.emit(stars)
	var board := MissionResult.new()
	board.heading = "MISSION %d COMPLETE" % number
	board.title = title
	board.stars = stars
	board.lines = result.lines
	board.footer = "The road to the waterfront is open - Mission 2" if number == 1 else "Lagos is safer tonight"
	add_child(board)

func _fail() -> void:
	if done or failed:
		return
	failed = true
	hud.show_toast("MISSION FAILED - THE HOSTAGE IS DOWN", 4.0)
	get_tree().create_timer(4.0).timeout.connect(get_tree().reload_current_scene)
