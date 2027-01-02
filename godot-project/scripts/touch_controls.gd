extends Control
class_name TouchControls
## True multitouch controls. Godot's Button only follows the first finger, so
## every touch is tracked here: one can steer while another fires and a third looks.

signal pressed(id: String)
signal released(id: String)
signal looked(relative: Vector2)

const STICK_RADIUS := 92.0
## How far a thumb on FIRE has to travel before it starts turning the view, so
## that pressing and rocking on the button leaves the aim where it was.
const FIRE_SLOP := 16.0

## id -> {label, from (corner-relative centre), radius, colour, group, down, lit}
var buttons: Dictionary = {}
var stick := Vector2.ZERO
var groups: Array = ["foot"]

var _stick_finger := -1
var _stick_origin := Vector2.ZERO
var _fingers: Dictionary = {}
## Where each finger last was. Godot's web build measures a drag from whichever
## finger happens to be listed in the same place, so with a thumb on the stick
## the view leapt; the distance is worked out here instead.
var _at: Dictionary = {}
## Where each thumb on FIRE went down, until it has moved far enough to aim.
var _planted: Dictionary = {}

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
	_add("kick", "KICK", Vector2(-378, -474), 52, Color(0.55, 0.2, 0.1), "brawl")
	_add("clinch", "CLINCH", Vector2(-684, -188), 50, Color(0.35, 0.2, 0.5), "brawl")
	_add("style", "BOXING", Vector2(-816, -70), 40, slate, "brawl")
	_add("disarm", "DISARM", Vector2(-282, -548), 48, Color(0.6, 0.5, 0.05), "off")
	_add("gfx", "GFX", Vector2(-290, -650), 30, slate, "foot")
	_add("car", "CAR", Vector2(-390, -76), 44, teal, "car")
	_add("exit_car", "EXIT", Vector2(-104, -430), 44, teal, "driving")
	_add("horn", "HORN", Vector2(-590, -126), 44, Color(0.55, 0.45, 0.1), "driving")
	_add("brake", "BRAKE", Vector2(-430, -126), 54, slate, "driving")
	_add("thrust", "THRUST", Vector2(-116, -142), 78, Color(0.82, 0.10, 0.18), "driving")
	_add("boost", "BOOST", Vector2(-276, -142), 62, Color(0.08, 0.58, 0.28), "driving")
	_add("nitro", "NITRO", Vector2(-286, -302), 54, Color(0.90, 0.42, 0.06), "driving")
	_add("drift", "DRIFT", Vector2(-430, -294), 52, Color(0.06, 0.42, 0.90), "driving")
	_add("camera", "CAMERA", Vector2(-432, -452), 42, Color(0.06, 0.36, 0.70), "driving")
	_add("autopilot", "AUTO", Vector2(-286, -455), 44, Color(0.43, 0.15, 0.82), "driving")
	_add("scan", "SCAN", Vector2(-128, -138), 76, teal, "drone")
	_add("up", "UP", Vector2(-84, -318), 48, slate, "drone")
	_add("down", "DOWN", Vector2(-290, -86), 48, slate, "drone")
	_add("recall", "RECALL", Vector2(-84, -434), 48, Color(0.55, 0.30, 0.06), "drone")
	_add("restart", "PLAY\nAGAIN", Vector2(-640, -200), 70, teal, "victory")

func _add(id: String, label: String, from: Vector2, radius: float, colour: Color, group: String) -> void:
	buttons[id] = {"label": label, "from": from, "radius": float(radius), "colour": colour, "group": group, "down": 0, "lit": false}

func control_scale() -> float:
	return clampf(minf(size.x / 1280.0, size.y / 720.0), 0.5, 1.15)

func steering_center() -> Vector2:
	return _stick_origin if _stick_finger >= 0 else Vector2(size.x * 0.14, size.y * 0.77)

func steering_radius() -> float:
	return 108.0 * control_scale()

func radius_of(id: String) -> float:
	var base: float = buttons[id].radius
	return base * control_scale() if buttons[id].group == "driving" else base

func centre_of(id: String) -> Vector2:
	if buttons[id].group == "driving":
		var positions := {
			"exit_car": Vector2(size.x * 0.95, size.y * 0.47),
			"camera": Vector2(size.x * 0.66, size.y * 0.38),
			"autopilot": Vector2(size.x * 0.80, size.y * 0.38),
			"drift": Vector2(size.x * 0.66, size.y * 0.60),
			"nitro": Vector2(size.x * 0.80, size.y * 0.60),
			"brake": Vector2(size.x * 0.66, size.y * 0.82),
			"horn": Vector2(size.x * 0.54, size.y * 0.82),
			"boost": Vector2(size.x * 0.78, size.y * 0.80),
			"thrust": Vector2(size.x * 0.91, size.y * 0.80)
		}
		return positions[id]
	var from: Vector2 = buttons[id].from
	return size + from

func is_shown(id: String) -> bool:
	return visible and groups.has(buttons[id].group)

## Groups a district keeps showing whatever the HUD asks for, so that a finger
## held on one of their buttons is not let go every frame.
var extra: Array = []

func set_groups(value: Array) -> void:
	for group in extra:
		if not value.has(group):
			value.append(group)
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
		if groups.has(buttons[id].group) and point.distance_to(centre_of(id)) <= radius_of(id) * (1.18 if id in ["thrust", "boost", "brake"] else 1.12):
			return id
	return ""

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_at[event.index] = event.position
			_press(event.index, event.position)
		else:
			_at.erase(event.index)
			_release(event.index)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var moved: Vector2 = event.position - _at.get(event.index, event.position)
		_at[event.index] = event.position
		_drag(event.index, event.position, moved)
		get_viewport().set_input_as_handled()

func _press(finger: int, point: Vector2) -> void:
	var id := _button_at(point)
	if id != "":
		_fingers[finger] = id
		if id == "fire":
			_planted[finger] = point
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
		stick = ((point - _stick_origin) / (STICK_RADIUS * control_scale())).limit_length(1.0)
		queue_redraw()
	elif _fingers.has(finger):
		# Dragging from FIRE or SCAN keeps aiming, like other mobile shooters.
		var id: String = _fingers[finger]
		if _planted.has(finger):
			if point.distance_to(_planted[finger]) < FIRE_SLOP * control_scale():
				return
			_planted.erase(finger)
		if id == "" or id == "fire" or id == "scan":
			looked.emit(relative)

func _release(finger: int) -> void:
	_planted.erase(finger)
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
	_at.clear()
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
	if groups.has("driving"):
		# Separate steering wheel: scales to 360px-tall phone landscapes without covering the gauges.
		var ui := control_scale()
		var base := steering_center()
		var radius := steering_radius()
		draw_circle(base, radius, Color(0.015, 0.045, 0.075, 0.34))
		draw_arc(base, radius, 0.0, TAU, 72, Color(0.12, 0.86, 1.0, 0.76), 3.5 * ui, true)
		draw_arc(base, radius - 9.0 * ui, -PI * 0.82, PI * 0.82, 64, Color(0.26, 0.52, 1.0, 0.34), 2.0 * ui, true)
		var turn := stick.x * 0.9
		draw_set_transform(base, turn, Vector2.ONE * ui)
		draw_circle(Vector2.ZERO, 56.0, Color(0.035, 0.095, 0.15, 0.48))
		draw_arc(Vector2.ZERO, 53.0, 0.0, TAU, 64, Color(0.73, 0.91, 1.0, 0.84), 6.0, true)
		draw_line(Vector2(-48, 0), Vector2(-18, 12), Color(0.75, 0.93, 1.0, 0.9), 7.0)
		draw_line(Vector2(48, 0), Vector2(18, 12), Color(0.75, 0.93, 1.0, 0.9), 7.0)
		draw_line(Vector2(0, -50), Vector2(0, -14), Color(0.75, 0.93, 1.0, 0.9), 8.0)
		draw_circle(Vector2.ZERO, 12.0, Color(0.18, 0.76, 0.95, 0.95))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		draw_string(font, base + Vector2(-45, radius + 22.0 * ui), "STEER", HORIZONTAL_ALIGNMENT_CENTER, 90.0 * ui, maxi(10, int(15.0 * ui)), Color(0.80, 0.95, 1.0, 0.85))
	elif not groups.has("victory"):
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
		var radius: float = radius_of(id) * (0.93 if button.down > 0 else 1.0)
		draw_circle(at, radius, Color(colour, 0.92 if active else 0.68))
		draw_arc(at, radius, 0.0, TAU, 48, Color(1, 1, 1, 0.95 if active else 0.55), 3.0, true)
		var lines: PackedStringArray = button.label.split("\n")
		var text_size := maxi(11, int((26.0 if radius > 60.0 else 17.0) * control_scale())) if button.group == "driving" else (26 if radius > 60.0 else 17)
		for i in lines.size():
			var y := at.y + text_size * 0.36 + (i - (lines.size() - 1) * 0.5) * (text_size + 2)
			draw_string(font, Vector2(at.x - radius, y), lines[i], HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, text_size, Color.WHITE)
