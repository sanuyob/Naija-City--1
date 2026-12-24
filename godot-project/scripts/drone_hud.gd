extends Control
class_name DroneHUD
## Animated holographic interface drawn over the drone camera feed.

const CYAN := Color(0.35, 0.95, 1.0)
const RED := Color(1.0, 0.35, 0.28)
const AMBER := Color(1.0, 0.76, 0.25)

var drone: ReconDrone
var time := 0.0
var _locks: Dictionary = {}

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var feed := ColorRect.new()
	feed.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material_ := ShaderMaterial.new()
	material_.shader = preload("res://shaders/drone_feed.gdshader")
	feed.material = material_
	feed.show_behind_parent = true
	feed.name = "Feed"
	add_child(feed)

func restart() -> void:
	time = 0.0
	_locks.clear()

func _process(delta: float) -> void:
	if not is_visible_in_tree() or drone == null:
		return
	time += delta
	(get_node("Feed") as ColorRect).material.set_shader_parameter("boot", clampf(time / 0.7, 0.0, 1.0))
	queue_redraw()

func _text(at: Vector2, value: String, size_ := 18, colour := CYAN, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	var font := ThemeDB.fallback_font
	draw_string_outline(font, at, value, align, width, size_, 4, Color(0, 0.05, 0.08, 0.85))
	draw_string(font, at, value, align, width, size_, colour)

func _ring(centre: Vector2, radius: float, turn: float, pieces: int, fill: float, colour: Color, width := 2.0) -> void:
	for i in pieces:
		var from := turn + TAU * i / pieces
		draw_arc(centre, radius, from, from + TAU / pieces * fill, 14, colour, width, true)

func _brackets(rect: Rect2, length: float, colour: Color, width := 2.5) -> void:
	for corner in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
		var inward := Vector2(signf(rect.get_center().x - corner.x), signf(rect.get_center().y - corner.y))
		draw_line(corner, corner + Vector2(length * inward.x, 0), colour, width, true)
		draw_line(corner, corner + Vector2(0, length * inward.y), colour, width, true)

func _draw() -> void:
	if drone == null or drone.camera == null:
		return
	var boot := clampf(time / 0.7, 0.0, 1.0)
	var centre := size * 0.5
	var grow := 1.0 + (1.0 - boot) * 1.6

	_ring(centre, 92.0 * grow, time * 0.7, 3, 0.55, Color(CYAN, 0.8 * boot), 3.0)
	_ring(centre, 112.0 * grow, -time * 0.45, 12, 0.35, Color(CYAN, 0.55 * boot))
	_ring(centre, 58.0 * grow, -time * 1.4, 2, 0.3, Color(CYAN, 0.9 * boot))
	for axis in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		draw_line(centre + axis * 14.0, centre + axis * 36.0, Color(CYAN, 0.9 * boot), 2.0)
	_brackets(Rect2(Vector2(22, 22), size - Vector2(44, 44)).grow((1.0 - boot) * -140.0), 52.0, Color(CYAN, 0.85), 3.0)

	# Compass tape.
	var heading := fposmod(-rad_to_deg(drone.look_yaw), 360.0)
	var names := {0: "N", 45: "NE", 90: "E", 135: "SE", 180: "S", 225: "SW", 270: "W", 315: "NW"}
	draw_line(Vector2(centre.x - 250, 52), Vector2(centre.x + 250, 52), Color(CYAN, 0.45), 1.5)
	for mark in range(0, 360, 15):
		var offset := wrapf(float(mark) - heading, -180.0, 180.0)
		if absf(offset) > 70.0:
			continue
		var x := centre.x + offset * 3.5
		draw_line(Vector2(x, 45), Vector2(x, 59), Color(CYAN, 0.8), 1.5)
		if names.has(mark):
			_text(Vector2(x - 20, 40), names[mark], 17, CYAN, HORIZONTAL_ALIGNMENT_CENTER, 40)
	draw_colored_polygon([Vector2(centre.x, 62), Vector2(centre.x - 7, 74), Vector2(centre.x + 7, 74)], AMBER)

	_text(Vector2(46, 96), "RECON DRONE  //  KITE-1", 21)
	var battery := drone.battery / ReconDrone.MAX_BATTERY
	_text(Vector2(46, 124), "BATTERY %3d%%" % roundi(battery * 100.0), 17, CYAN if battery > 0.25 else RED)
	draw_rect(Rect2(46, 132, 190, 9), Color(CYAN, 0.25))
	draw_rect(Rect2(46, 132, 190 * battery, 9), CYAN if battery > 0.25 else RED)
	_text(Vector2(46, 168), "ALT %4.1f m" % drone.global_position.y, 17)
	_text(Vector2(46, 192), "LINK %3d m / %d m" % [roundi(drone.distance_to_operator()), int(ReconDrone.LINK_RANGE)], 17)
	var charge := 1.0 - drone.scan_cooldown / ReconDrone.SCAN_COOLDOWN
	_text(Vector2(46, 216), "SCANNER READY" if charge >= 1.0 else "SCANNER CHARGING %d%%" % int(charge * 100.0), 17, CYAN if charge >= 1.0 else AMBER)

	if drone.scan_age >= 0.0:
		var wave := drone.scan_age / ReconDrone.SCAN_TIME
		draw_arc(centre, 40.0 + wave * size.x * 0.6, 0.0, TAU, 96, Color(CYAN, 1.0 - wave), 5.0, true)
		_text(Vector2(centre.x - 150, centre.y + 170), "SWEEPING SECTOR", 22, CYAN, HORIZONTAL_ALIGNMENT_CENTER, 300)

	_draw_targets()
	_draw_radar(Vector2(size.x - 176, 176), 118.0)
	_text(Vector2(centre.x - 260, size.y - 30), "STEER: left thumb   AIM: drag   SCAN reveals raiders through walls", 16, Color(CYAN, 0.85), HORIZONTAL_ALIGNMENT_CENTER, 520)

func _draw_targets() -> void:
	var camera := drone.camera
	var count := 0
	var label_boxes: Array[Rect2] = []
	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as RaiderAI
		if enemy.health <= 0 or enemy.tagged_time <= 0.0:
			_locks.erase(enemy)
			continue
		count += 1
		var chest := enemy.chest_position()
		if camera.is_position_behind(chest):
			continue
		var at := camera.unproject_position(chest)
		_locks[enemy] = _locks.get(enemy, time)
		var lock := clampf((time - _locks[enemy]) / 0.45, 0.0, 1.0)
		var top := camera.unproject_position(enemy.global_position + Vector3.UP * 2.0)
		var half := maxf(16.0, absf(top.y - at.y) * 1.15)
		var rect := Rect2(at - Vector2(half * 0.62, half), Vector2(half * 1.24, half * 2.0)).grow((1.0 - lock) * 60.0)
		_brackets(rect, half * 0.35 + 5.0, RED)
		_ring(at, half * 1.3, time * 2.0, 4, 0.2, Color(AMBER, 0.8 * lock))
		if lock >= 1.0:
			var label := "WARLORD" if enemy.is_boss else "RAIDER"
			# Stack labels that would otherwise land on top of each other.
			var box := Rect2(rect.end.x + 14, rect.position.y - 30, 170, 40)
			var tries := 0
			while tries < 8 and label_boxes.any(func(other: Rect2): return other.intersects(box)):
				box.position.y += 42
				tries += 1
			label_boxes.append(box)
			draw_line(Vector2(rect.end.x, rect.position.y), box.position + Vector2(-2, 20), RED, 1.5, true)
			_text(box.position + Vector2(3, 17), "%s  %d m" % [label, roundi(drone.global_position.distance_to(chest))], 17, RED)
			_text(box.position + Vector2(3, 35), "HP %d  %s" % [enemy.health, enemy.state_name()], 14, AMBER)
	_text(Vector2(46, 244), "HOSTILES TAGGED: %d" % count, 17, RED if count > 0 else CYAN)

func _draw_radar(centre: Vector2, radius: float) -> void:
	draw_circle(centre, radius, Color(0.0, 0.1, 0.14, 0.6))
	for i in range(1, 4):
		draw_arc(centre, radius * i / 3.0, 0.0, TAU, 64, Color(CYAN, 0.4), 1.5, true)
	var sweep := fposmod(time * 2.2, TAU)
	for i in 14:
		draw_line(centre, centre + Vector2.from_angle(sweep - i * 0.05) * radius, Color(CYAN, 0.55 * (1.0 - i / 14.0)), 3.0, true)
	var basis_ := Transform2D(drone.look_yaw, Vector2.ZERO)
	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as RaiderAI
		if enemy.health > 0 and enemy.tagged_time > 0.0:
			var offset := enemy.global_position - drone.global_position
			var at := basis_ * Vector2(offset.x, offset.z) * (radius / 50.0)
			draw_circle(centre + at.limit_length(radius - 6.0), 6.0, RED)
	var home := drone.operator.global_position - drone.global_position
	draw_circle(centre + (basis_ * Vector2(home.x, home.z) * (radius / 50.0)).limit_length(radius - 6.0), 5.0, Color(0.4, 1.0, 0.45))
	draw_colored_polygon([centre + Vector2(0, -9), centre + Vector2(6, 7), centre + Vector2(-6, 7)], Color.WHITE)
