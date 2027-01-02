extends "res://scripts/hud_skin.gd"
## Reference-art HUD. Uses the PNGs in assets/ui/hud/. Without them the plain glass HUD shows.

const DIR := "res://assets/ui/hud/"
const GOLD := Color(1.0, 0.82, 0.12)
## Button id: its picture. Buttons without one keep the glass style.
const BUTTON_ART := {
	"fire": "20_fire_button", "jump": "17_jump_button", "melee": "16_melee_button",
	"slide": "18_slide_button", "map": "14_hold_map_button", "drone": "15_drone_button",
	"sprint": "12_run_button", "pause": "10_pause_button", "shop": "08_shop_button",
	"bag": "09_inventory_button",
}

var _cache := {}
var _mute := false
var _yard_time := 0.0
var _was_in_yard := false
var _reached := false
var _wired: TouchControls

func _ready() -> void:
	super._ready()
	_boss_y = 114.0 if _has_art() else 100.0
	process_mode = Node.PROCESS_MODE_ALWAYS

func _art(file: String) -> Texture2D:
	if not _cache.has(file):
		var path := DIR + file + ".png"
		_cache[file] = load(path) if ResourceLoader.exists(path) else null
	return _cache[file]

func _has_art() -> bool:
	return _art(BUTTON_ART.fire) != null

func _process(delta: float) -> void:
	super._process(delta)
	if not is_instance_valid(hud) or (is_instance_valid(hud.player) and not hud.player.is_inside_tree()):
		_wired = null
		_reached = false
		return
	var controls := hud.controls
	if _wired != controls:
		_wired = controls
		for id in ["shop", "bag", "pause"]:
			controls._add(id, "II" if id == "pause" else id.to_upper(), Vector2.ZERO, 30, Color(0.2, 0.35, 0.5), "foot")
		controls.pressed.connect(_on_extra)
	var width := controls.size.x
	var spots := {"pause": Vector2(width - 40, 44), "bag": Vector2(width - 106, 44), "shop": Vector2(width - 172, 44), "gfx": Vector2(width - 418, 40)}
	for id in spots:
		if controls.buttons.has(id):
			controls.buttons[id].from = spots[id] - controls.size
			controls.buttons[id].radius = 26.0 if id == "gfx" else 30.0
	# Grab tools sit beside the mission box instead of under it.
	var tools := {"scope": Vector2(340, 240), "throw": Vector2(340, 345), "far": Vector2(450, 240), "near": Vector2(450, 345)}
	for id in tools:
		if controls.buttons.has(id):
			controls.buttons[id].from = tools[id] - controls.size
	# The blur panes were placed before the buttons moved.
	for id in spots.keys() + tools.keys():
		if _glass.has(id):
			_glass[id].position = controls.centre_of(id) - _glass[id].size * 0.5
	var at := hud.player.global_position
	var in_yard := hud.district_name == "Alimosho" and at.z > 33.0 and at.z < 61.0 and absf(at.x) < 15.0
	if in_yard and not _was_in_yard:
		_yard_time = 3.5
		_reached = true
	_was_in_yard = in_yard
	_yard_time -= delta

func _on_extra(id: String) -> void:
	if id == "pause":
		get_tree().paused = true
	elif id == "shop" or id == "bag":
		hud._toast = "SHOP COMING SOON" if id == "shop" else "INVENTORY COMING SOON"
		hud._toast_time = 2.0

## The settings on the pause screen: name -> where on screen.
func settings_rects() -> Dictionary:
	var middle := skin.size * 0.5
	var row := func(y: float, x: float, width: float) -> Rect2: return Rect2(middle.x + x, middle.y + y, width, 56)
	return {
		"h-": row.call(-130.0, 40.0, 70.0), "h+": row.call(-130.0, 210.0, 70.0),
		"v-": row.call(-62.0, 40.0, 70.0), "v+": row.call(-62.0, 210.0, 70.0),
		"assist": row.call(6.0, 40.0, 240.0), "car": row.call(74.0, 40.0, 240.0),
		"resume": row.call(160.0, -140.0, 280.0),
	}

func _input(event: InputEvent) -> void:
	if not get_tree().paused:
		return
	if event is InputEventKey and event.pressed:
		get_tree().paused = false
		get_viewport().set_input_as_handled()
	elif (event is InputEventScreenTouch or event is InputEventMouseButton) and event.pressed:
		get_viewport().set_input_as_handled()
		var rects := settings_rects()
		for id: String in rects:
			if rects[id].has_point(event.position):
				_setting(id)
				return

func _setting(id: String) -> void:
	match id:
		"h-": LookSettings.horizontal = LookSettings.stepped(LookSettings.horizontal, -1)
		"h+": LookSettings.horizontal = LookSettings.stepped(LookSettings.horizontal, 1)
		"v-": LookSettings.vertical = LookSettings.stepped(LookSettings.vertical, -1)
		"v+": LookSettings.vertical = LookSettings.stepped(LookSettings.vertical, 1)
		"assist": LookSettings.aim_assist = not LookSettings.aim_assist
		"car": LookSettings.car_recentre = not LookSettings.car_recentre
		"resume": get_tree().paused = false
	if id != "resume":
		LookSettings.save_choice()

func _draw_settings() -> void:
	var rects := settings_rects()
	var middle := skin.size * 0.5
	var titles := {"h-": "Turn left / right", "v-": "Look up / down", "assist": "Aim assist", "car": "Camera follows car"}
	for id: String in titles:
		super._text(Vector2(middle.x - 300.0, rects[id].position.y + 37.0), titles[id], 26)
	var labels := {"h-": "-", "h+": "+", "v-": "-", "v+": "+", "resume": "RESUME",
		"assist": "ON" if LookSettings.aim_assist else "OFF", "car": "ON" if LookSettings.car_recentre else "OFF"}
	for id: String in rects:
		var rect: Rect2 = rects[id]
		super._panel(rect, Color(1, 1, 1, 0.6), Color(0.08, 0.2, 0.32, 0.9))
		super._text(Vector2(rect.position.x, rect.position.y + 38.0), labels[id], 28, Color.WHITE, rect.size.x)
	super._text(Vector2(middle.x + 110.0, rects["h-"].position.y + 37.0), "%.2f" % LookSettings.horizontal, 26, Color.WHITE, 100.0)
	super._text(Vector2(middle.x + 110.0, rects["v-"].position.y + 37.0), "%.2f" % LookSettings.vertical, 26, Color.WHITE, 100.0)

func _bar(at: Vector2, fraction: float, colour: Color, label: String) -> void:
	if not _has_art():
		super._bar(at, fraction, colour, label)
	else:
		# Skip the plain bars and mission box; they are redrawn in the art layout.
		_mute = true

func _panel(rect: Rect2, edge := Color(1, 1, 1, 0.22), fill := Color(0.03, 0.08, 0.13, 0.55)) -> void:
	if not _mute:
		super._panel(rect, edge, fill)

func _text(at: Vector2, value: String, size: int, colour := Color.WHITE, width := -1.0) -> void:
	if _mute or (value.begins_with("Alimosho,") and _art("05_location_safe_zone") != null):
		return
	super._text(at, value, size, colour, width)

func _image(file: String, rect: Rect2) -> void:
	if _art(file) != null:
		skin.draw_texture_rect(_art(file), rect, false)

func _meter(y: float, fraction: float, colour: Color, label: String) -> void:
	super._panel(Rect2(166, y, 210, 24))
	if fraction > 0.02:
		super._panel(Rect2(166, y, 210 * fraction, 24), colour.lightened(0.35), colour)
	super._text(Vector2(178, y + 18), label, 17)

func _compass(x: float, yaw: float) -> void:
	_mute = false
	super._compass(x, yaw)
	if not _has_art():
		return
	var player := hud.player
	_image("01_player_portrait", Rect2(20, 14, 104, 106))
	super._text(Vector2(134, 34), "Lv. 1", 22)
	_meter(46, player.health / float(player.max_health), Color(0.9, 0.14, 0.18), "%d / %d" % [player.health, player.max_health])
	_meter(80, _stamina, Color(0.05, 0.55, 0.95), "%d / 100" % roundi(_stamina * 100.0))
	skin.draw_colored_polygon(PackedVector2Array([Vector2(131, 52), Vector2(139, 47), Vector2(145, 53), Vector2(151, 47), Vector2(159, 52), Vector2(158, 59), Vector2(145, 71), Vector2(132, 59)]), Color(0.95, 0.18, 0.2))
	skin.draw_colored_polygon(PackedVector2Array([Vector2(149, 79), Vector2(135, 95), Vector2(145, 95), Vector2(140, 108), Vector2(156, 89), Vector2(145, 89)]), Color(0.2, 0.75, 1.0))
	super._panel(Rect2(20, 132, 262, 112))
	skin.draw_arc(Vector2(48, 160), 15.0, 0, TAU, 32, GOLD, 3.0, true)
	super._text(Vector2(44, 168), "!", 22, GOLD)
	super._text(Vector2(72, 167), "Mission %d" % hud.mission.number if hud.mission else "Main Mission", 21, GOLD)
	if hud.mission:
		var lines := hud.mission.checklist()
		for i in lines.size():
			super._text(Vector2(40, 193 + i * 24), lines[i][0], 16, GOLD if lines[i][1] else Color.WHITE)
	var home := hud.district_name == "Alimosho"
	if hud.mission == null:
		super._text(Vector2(72, 193), "Explore " + hud.district_name, 19)
		if home:
			super._text(Vector2(40, 217), "Reach the Parkour Yard (%d / 1)" % int(_reached), 15, GOLD if _reached else Color.WHITE)
		super._text(Vector2(40, 237), "Hostiles left: %d" % hud.alive_count(), 15)
	skin.draw_colored_polygon(PackedVector2Array([Vector2(x - 9, 6), Vector2(x + 9, 6), Vector2(x, 19)]), GOLD)
	if home:
		_image("05_location_safe_zone", Rect2(x - 101, 50, 202, 40))
	else:
		super._panel(Rect2(x - 101, 50, 202, 32))
		super._text(Vector2(x - 101, 72), hud.district_name + ", Lagos", 18, Color.WHITE, 202)
	_image("07_cash_balance", Rect2(skin.size.x - 376, 24, 170, 40))
	if _yard_time > 0.0:
		_image("06_parkour_yard_banner", Rect2(x - 190, 128, 380, 120))

func _minimap(rect: Rect2) -> void:
	if not _has_art():
		super._minimap(rect)
		return
	rect = Rect2(skin.size.x - 208, 82, 190, 134)
	super._minimap(rect)
	super._panel(Rect2(rect.position.x, rect.end.y - 28, rect.size.x, 28))
	super._text(rect.position + Vector2(12, rect.size.y - 8), "28°C", 16)
	var now := Time.get_time_dict_from_system()
	super._text(rect.position + Vector2(132, rect.size.y - 8), "%02d:%02d" % [now.hour, now.minute], 16)

func _button_art(id: String, at: Vector2, radius: float, lit: float) -> bool:
	if not BUTTON_ART.has(id) or _art(BUTTON_ART[id]) == null:
		return false
	var glow := Color.WHITE.lerp(Color(1.5, 1.5, 1.5), lit)
	skin.draw_texture_rect(_art(BUTTON_ART[id]), Rect2(at - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), false, glow)
	return true

func _stick(base: Vector2, knob: Vector2, held: bool) -> void:
	if _art("joystick_base") == null or _art("joystick_knob") == null:
		super._stick(base, knob, held)
		return
	_image("joystick_base", Rect2(base - Vector2.ONE * 120.0, Vector2.ONE * 240.0))
	skin.draw_texture_rect(_art("joystick_knob"), Rect2(knob - Vector2.ONE * 50.0, Vector2.ONE * 100.0), false, Color(1.3, 1.3, 1.3) if held else Color.WHITE)

func _draw() -> void:
	_mute = false
	super._draw()
	if get_tree().paused:
		skin.draw_rect(Rect2(Vector2.ZERO, skin.size), Color(0, 0, 0, 0.6))
		super._text(Vector2(0, skin.size.y * 0.5 - 180.0), "PAUSED", 40, Color.WHITE, skin.size.x)
		_draw_settings()
