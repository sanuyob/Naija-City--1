extends Control
class_name TouchControls
## True multitouch controls. Godot's Button only follows the first finger, so
## every touch is tracked here: one can steer while another fires and a third looks.

signal pressed(id: String)
signal released(id: String)
signal looked(relative: Vector2)

const STICK_RADIUS := 92.0

## id -> {label, from (corner-relative centre), radius, colour, group, down, lit}
var buttons: Dictionary = {}
var stick := Vector2.ZERO
var groups: Array = ["foot"]

var _stick_finger := -1
var _stick_origin := Vector2.ZERO
var _fingers: Dictionary = {}

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var red := Color(0.86, 0.14, 0.12)
	var teal := Color(0.08, 0.55, 0.60)
	var slate := Color(0.20, 0.26, 0.30)
	_add("fire", "FIRE", Vector2(-128, -138), 76, red, "foot")
	_add("jump", "JUMP", Vector2(-84, -298), 46, slate, "foot")
	_add("reload", "RELOAD", Vector2(-272, -86), 50, slate, "foot")
	_add("sprint", "SPRINT", Vector2(-280, -212), 48, slate, "foot")
	_add("melee", "MELEE", Vector2(-196, -308), 42, Color(0.45, 0.28, 0.08), "foot")
	_add("drone", "DRONE", Vector2(-72, -406), 44, teal, "foot")
	_add("map", "HOLO\nMAP", Vector2(-176, -418), 42, teal, "foot")
	_add("slide", "SLIDE", Vector2(-384, -262), 46, slate, "foot")
	_add("block", "BLOCK", Vector2(-300, -366), 46, Color(0.2, 0.3, 0.55), "brawl")
	_add("gfx", "GFX", Vector2(-290, -650), 30, slate, "foot")
	_add("car", "CAR", Vector2(-390, -76), 44, teal, "car")
	_add("exit_car", "EXIT", Vector2(-84, -298), 46, teal, "driving")
	_add("brake", "BRAKE", Vector2(-128, -138), 76, slate, "driving")
	_add("scan", "SCAN", Vector2(-128, -138), 76, teal, "drone")
	_add("up", "UP", Vector2(-84, -318), 48, slate, "drone")
	_add("down", "DOWN", Vector2(-290, -86), 48, slate, "drone")
	_add("recall", "RECALL", Vector2(-84, -434), 48, Color(0.55, 0.30, 0.06), "drone")
	_add("restart", "PLAY\nAGAIN", Vector2(-640, -200), 70, teal, "victory")

func _add(id: String, label: String, from: Vector2, radius: float, colour: Color, group: String) -> void:
	buttons[id] = {"label": label, "from": from, "radius": float(radius), "colour": colour, "group": group, "down": 0, "lit": false}

func centre_of(id: String) -> Vector2:
	var from: Vector2 = buttons[id].from
	return size + from

func is_shown(id: String) -> bool:
	return visible and groups.has(buttons[id].group)

func set_groups(value: Array) -> void:
	if value == groups:
		return
	groups = value
	# Release anything that just disappeared, so nothing stays held.
	for finger in _fingers.keys():
		var id: String = _fingers[finger]
		if id != "" and not groups.has(buttons[id].group):
			_release(finger)
	queue_redraw()

func _button_at(point: Vector2) -> String:
	for id in buttons:
		if groups.has(buttons[id].group) and point.distance_to(centre_of(id)) <= buttons[id].radius * 1.12:
			return id
	return ""

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_press(event.index, event.position)
		else:
			_release(event.index)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		_drag(event.index, event.position, event.relative)
		get_viewport().set_input_as_handled()

func _press(finger: int, point: Vector2) -> void:
	var id := _button_at(point)
	if id != "":
		_fingers[finger] = id
		buttons[id].down += 1
		if buttons[id].down == 1:
			pressed.emit(id)
	elif point.x < size.x * 0.42 and point.y > size.y * 0.28 and _stick_finger < 0:
		# The stick appears under the thumb, wherever it lands.
		_stick_finger = finger
		_stick_origin = point
		stick = Vector2.ZERO
	else:
		_fingers[finger] = ""
	queue_redraw()

func _drag(finger: int, point: Vector2, relative: Vector2) -> void:
	if finger == _stick_finger:
		stick = ((point - _stick_origin) / STICK_RADIUS).limit_length(1.0)
		queue_redraw()
	elif _fingers.has(finger):
		# Dragging from FIRE or SCAN keeps aiming, like other mobile shooters.
		var id: String = _fingers[finger]
		if id == "" or id == "fire" or id == "scan":
			looked.emit(relative)

func _release(finger: int) -> void:
	if finger == _stick_finger:
		_stick_finger = -1
		stick = Vector2.ZERO
	elif _fingers.has(finger):
		var id: String = _fingers[finger]
		_fingers.erase(finger)
		if id != "":
			buttons[id].down = maxi(0, buttons[id].down - 1)
			if buttons[id].down == 0:
				released.emit(id)
	queue_redraw()

func release_all() -> void:
	for finger in _fingers.keys():
		_release(finger)
	if _stick_finger >= 0:
		_release(_stick_finger)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		release_all()
	elif what == NOTIFICATION_RESIZED:
		queue_redraw()

func _draw() -> void:
	var font := ThemeDB.fallback_font
	if not groups.has("victory"):
		var base := _stick_origin if _stick_finger >= 0 else Vector2(176, size.y - 168)
		draw_circle(base, STICK_RADIUS, Color(0.02, 0.06, 0.08, 0.38))
		draw_arc(base, STICK_RADIUS, 0.0, TAU, 64, Color(0.75, 0.92, 0.95, 0.5), 2.5, true)
		draw_circle(base + stick * STICK_RADIUS * 0.72, 38.0, Color(0.6, 0.86, 0.9, 0.8 if _stick_finger >= 0 else 0.45))
	for id in buttons:
		var button: Dictionary = buttons[id]
		if not groups.has(button.group):
			continue
		var at := centre_of(id)
		var active: bool = button.down > 0 or button.lit
		var colour: Color = button.colour.lightened(0.3) if active else button.colour
		var radius: float = button.radius * (0.93 if button.down > 0 else 1.0)
		draw_circle(at, radius, Color(colour, 0.92 if active else 0.68))
		draw_arc(at, radius, 0.0, TAU, 48, Color(1, 1, 1, 0.95 if active else 0.55), 3.0, true)
		var lines: PackedStringArray = button.label.split("\n")
		var text_size := 26 if radius > 60.0 else 17
		for i in lines.size():
			var y := at.y + text_size * 0.36 + (i - (lines.size() - 1) * 0.5) * (text_size + 2)
			draw_string(font, Vector2(at.x - radius, y), lines[i], HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, text_size, Color.WHITE)
