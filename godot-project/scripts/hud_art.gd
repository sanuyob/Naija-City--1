extends "res://scripts/hud_skin.gd"
## Reference-art HUD. Uses the PNGs in assets/ui/hud/. Without them the plain glass HUD shows.

const DIR := "res://assets/ui/hud/"
const REF := "00_full_gameplay_reference"
const GOLD := Color(1.0, 0.82, 0.12)
## Button id: centre and radius inside the 1536x864 reference picture.
const CROPS := {
	"fire": [1412, 748, 84], "jump": [1435, 598, 63], "melee": [1252, 595, 56],
	"slide": [1101, 660, 49], "map": [1317, 470, 52], "drone": [1453, 471, 53],
	"sprint": [122, 462, 56], "pause": [1477, 51, 31],
}

var _cache := {}
var _mute := false
var _yard_time := 0.0
var _was_in_yard := false
var _reached := false
var _wired: TouchControls

func _ready() -> void:
	super._ready()
	process_mode = Node.PROCESS_MODE_ALWAYS

func _art(file: String) -> Texture2D:
	if not _cache.has(file):
		var path := DIR + file + ".png"
		_cache[file] = load(path) if ResourceLoader.exists(path) else null
	return _cache[file]

func _process(delta: float) -> void:
	super._process(delta)
	if not is_instance_valid(hud):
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
	var tools := {"mode": Vector2(340, 240), "throw": Vector2(340, 345), "far": Vector2(450, 240), "near": Vector2(450, 345)}
	for id in tools:
		if controls.buttons.has(id):
			controls.buttons[id].from = tools[id] - controls.size
	var at := hud.player.global_position
	var in_yard := at.z > 33.0 and at.z < 61.0 and absf(at.x) < 15.0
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

func _input(event: InputEvent) -> void:
	if not get_tree().paused:
		return
	if (event is InputEventScreenTouch or event is InputEventMouseButton or event is InputEventKey) and event.pressed:
		get_tree().paused = false
		get_viewport().set_input_as_handled()

func _bar(at: Vector2, fraction: float, colour: Color, label: String) -> void:
	if _art(REF) == null:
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
	if _art(REF) == null:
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
	super._text(Vector2(72, 167), "Main Mission", 21, GOLD)
	super._text(Vector2(72, 193), "Explore Alimosho", 19)
	super._text(Vector2(40, 217), "Reach the Parkour Yard (%d / 1)" % int(_reached), 15, GOLD if _reached else Color.WHITE)
	super._text(Vector2(40, 237), "Hostiles left: %d" % hud.alive_count(), 15)
	skin.draw_colored_polygon(PackedVector2Array([Vector2(x - 9, 6), Vector2(x + 9, 6), Vector2(x, 19)]), GOLD)
	_image("05_location_safe_zone", Rect2(x - 101, 50, 202, 40))
	_image("07_cash_balance", Rect2(skin.size.x - 376, 24, 170, 40))
	if _yard_time > 0.0:
		_image("06_parkour_yard_banner", Rect2(x - 190, 128, 380, 120))

func _minimap(rect: Rect2) -> void:
	if _art(REF) == null:
		super._minimap(rect)
		return
	rect = Rect2(skin.size.x - 208, 82, 190, 134)
	super._minimap(rect)
	super._panel(Rect2(rect.position.x, rect.end.y - 28, rect.size.x, 28))
	super._text(rect.position + Vector2(12, rect.size.y - 8), "28°C", 16)
	var now := Time.get_time_dict_from_system()
	super._text(rect.position + Vector2(132, rect.size.y - 8), "%02d:%02d" % [now.hour, now.minute], 16)

func _draw() -> void:
	_mute = false
	super._draw()
	var controls := hud.controls
	var sheet := _art(REF)
	if controls.visible:
		for id in ["fire", "jump", "melee", "slide", "map", "drone", "sprint", "pause", "shop", "bag"]:
			if not controls.buttons.has(id) or not controls.groups.has(controls.buttons[id].group):
				continue
			var radius: float = controls.radius_of(id) * (1.0 - 0.08 * _press.get(id, 0.0))
			var at := controls.centre_of(id)
			if id == "shop" or id == "bag":
				var file := "08_shop_button" if id == "shop" else "09_inventory_button"
				_image(file, Rect2(at - Vector2.ONE * radius, Vector2.ONE * radius * 2.0))
			elif sheet != null:
				var crop: Array = CROPS[id]
				var points := PackedVector2Array()
				var uvs := PackedVector2Array()
				for i in 40:
					var dir := Vector2.from_angle(i * TAU / 40.0)
					points.append(at + dir * radius)
					uvs.append((Vector2(crop[0], crop[1]) + dir * crop[2]) / Vector2(1536, 864))
				var glow := Color(1.35, 1.35, 1.35) if controls.buttons[id].lit else Color.WHITE
				skin.draw_colored_polygon(points, glow, uvs, sheet)
	if get_tree().paused:
		skin.draw_rect(Rect2(Vector2.ZERO, skin.size), Color(0, 0, 0, 0.6))
		super._text(Vector2(0, skin.size.y * 0.5), "PAUSED - TAP TO RESUME", 40, Color.WHITE, skin.size.x)
