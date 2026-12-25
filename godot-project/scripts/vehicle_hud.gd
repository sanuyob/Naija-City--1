extends CanvasLayer
class_name VehicleHUD

var player: UrbanPlayer
var vehicle: UrbanCoupe
var enemies: Array[RaiderAI] = []
var _canvas: Control
var _speed_display: float = 0.0
var _impact_flash: float = 0.0
var _pulse: float = 0.0
var _last_speed: float = 0.0
var _accel_flash: float = 0.0
var _target: RaiderAI
var _ui_scale: float = 1.0

func _ready() -> void:
	layer = 4
	_canvas = Control.new()
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_vehicle_hud)
	add_child(_canvas)

func show_impact(intensity: float, _point: Vector3, _target_node: Node) -> void:
	_impact_flash = maxf(_impact_flash, clampf(intensity, 0.1, 1.0))

func _process(delta: float) -> void:
	if not is_instance_valid(player) or not is_instance_valid(vehicle):
		return
	_canvas.visible = player.is_driving
	if not player.is_driving:
		return
	var speed := clampf(vehicle.get_speed_kph(), 0.0, 1000.0)
	_speed_display = lerpf(_speed_display, speed, 1.0 - exp(-delta * (8.0 if speed > _speed_display else 5.0)))
	_accel_flash = maxf(0.0, _accel_flash - delta * 1.8)
	if speed > _last_speed + 9.0:
		_accel_flash = 0.65
	_last_speed = speed
	_impact_flash = maxf(0.0, _impact_flash - delta * 2.2)
	_pulse += delta
	_target = _nearest_enemy()
	_canvas.queue_redraw()

func _nearest_enemy() -> RaiderAI:
	var best: RaiderAI
	var best_distance := INF
	for enemy in enemies:
		if not is_instance_valid(enemy) or enemy.health <= 0:
			continue
		var d := player.global_position.distance_squared_to(enemy.global_position)
		if d < best_distance:
			best_distance = d
			best = enemy
	return best

func _panel(rect: Rect2, accent: Color, alpha := 0.78) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.018, 0.045, 0.082, alpha)
	style.border_color = Color(accent.r, accent.g, accent.b, 0.75)
	style.set_border_width_all(1)
	style.set_corner_radius_all(16)
	_canvas.draw_style_box(style, rect)
	_canvas.draw_rect(Rect2(rect.position + Vector2(4, 4), Vector2(rect.size.x - 8, 2)), Color(accent.r, accent.g, accent.b, 0.26))

func _text(at: Vector2, value: String, size_: int, colour := Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	var font := ThemeDB.fallback_font
	_canvas.draw_string_outline(font, at, value, align, width, size_, 4, Color(0.0, 0.015, 0.035, 0.92))
	_canvas.draw_string(font, at, value, align, width, size_, colour)

func _bar(rect: Rect2, value: float, colour: Color) -> void:
	_canvas.draw_rect(rect, Color(0.02, 0.04, 0.065, 0.88))
	var fill := Rect2(rect.position, Vector2(rect.size.x * clampf(value, 0.0, 1.0), rect.size.y))
	_canvas.draw_rect(fill, colour)
	_canvas.draw_rect(rect, Color(0.72, 0.88, 1.0, 0.43), false, 1.0)

func _s(value: float) -> float:
	return value * _ui_scale

func _draw_vehicle_hud() -> void:
	if not is_instance_valid(player) or not is_instance_valid(vehicle) or not player.is_driving:
		return
	var size := _canvas.size
	_ui_scale = clampf(minf(size.x / 1280.0, size.y / 720.0), 0.65, 1.22)
	var w := size.x
	var h := size.y
	var cyan := Color(0.12, 0.82, 1.0)
	var blue := Color(0.14, 0.45, 1.0)
	var purple := Color(0.72, 0.25, 1.0)
	var green := Color(0.12, 1.0, 0.56)
	var orange := Color(1.0, 0.58, 0.12)
	var red := Color(1.0, 0.16, 0.24)
	var speed := clampf(_speed_display, 0.0, 1000.0)
	var speed_ratio := speed / 1000.0
	var speed_center := Vector2(w * 0.49, _s(112))

	# Operator / vehicle status.
	var left_rect := Rect2(_s(22), _s(18), _s(306), _s(136))
	_panel(left_rect, cyan)
	_text(Vector2(_s(42), _s(48)), "KORA  A9  GT", int(_s(23)), Color(0.93, 0.98, 1.0))
	_text(Vector2(_s(42), _s(71)), "ELECTRIC GRAND TOURER  /  AWD", int(_s(10)), Color(0.48, 0.79, 0.94))
	_text(Vector2(_s(42), _s(101)), "VEHICLE INTEGRITY", int(_s(11)), Color(0.76, 0.89, 1.0))
	_bar(Rect2(_s(42), _s(109), _s(255), _s(9)), vehicle.condition / vehicle.maximum_condition, green if vehicle.condition > 35.0 else red)
	_text(Vector2(_s(42), _s(137)), "ENGINE  %s" % vehicle.get_engine_status(), int(_s(12)), orange if vehicle.thruster_overheated else green)

	# Main 0-1000 km/h instrument.
	var speed_rect := Rect2(w * 0.49 - _s(225), _s(15), _s(450), _s(190))
	_panel(speed_rect, purple if vehicle.is_thruster_active() else cyan, 0.82)
	var radius := _s(75)
	var start_angle := deg_to_rad(135.0)
	var end_angle := deg_to_rad(405.0)
	_canvas.draw_arc(speed_center, radius, start_angle, end_angle, 72, Color(0.22, 0.37, 0.49, 0.72), _s(10), true)
	_canvas.draw_arc(speed_center, radius, start_angle, lerpf(start_angle, end_angle, speed_ratio), 72, cyan.lerp(purple, speed_ratio), _s(10), true)
	var angle := lerpf(start_angle, end_angle, speed_ratio)
	var needle := Vector2(cos(angle), sin(angle))
	_canvas.draw_line(speed_center, speed_center + needle * radius * 0.79, Color(0.8, 0.96, 1.0, 0.95), _s(3))
	_canvas.draw_circle(speed_center, _s(6), Color.WHITE)
	_text(speed_center + Vector2(0, _s(14)), "%03d" % roundi(speed), int(_s(49)), Color(0.96, 0.99, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
	_text(speed_center + Vector2(0, _s(35)), "KM/H", int(_s(12)), cyan, HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(speed_rect.position.x + _s(28), speed_rect.position.y + _s(30)), "0", int(_s(10)), Color(0.55, 0.75, 0.87))
	_text(Vector2(speed_rect.end.x - _s(36), speed_rect.position.y + _s(30)), "1000", int(_s(10)), Color(0.7, 0.55, 1.0), HORIZONTAL_ALIGNMENT_RIGHT)
	_text(Vector2(speed_rect.position.x + _s(18), speed_rect.end.y - _s(15)), "A9 / HYPERDRIVE", int(_s(10)), Color(0.58, 0.78, 0.9))
	_text(Vector2(speed_rect.end.x - _s(18), speed_rect.end.y - _s(15)), "GEAR %d" % vehicle.current_gear, int(_s(11)), cyan, HORIZONTAL_ALIGNMENT_RIGHT)

	# Navigation minimap with live AI contacts and autopilot target.
	var map_rect := Rect2(w - _s(294), _s(18), _s(272), _s(180))
	_panel(map_rect, blue, 0.88)
	var map_inner := Rect2(map_rect.position + Vector2(_s(10), _s(30)), map_rect.size - Vector2(_s(20), _s(42)))
	_canvas.draw_rect(map_inner, Color(0.018, 0.065, 0.11, 0.94))
	var map_center := map_inner.get_center()
	for x in range(-4, 5):
		var px := map_center.x + x * _s(22)
		_canvas.draw_line(Vector2(px, map_inner.position.y), Vector2(px, map_inner.end.y), Color(0.08, 0.3, 0.45, 0.32), _s(2))
	for z in range(-3, 4):
		var py := map_center.y + z * _s(20)
		_canvas.draw_line(Vector2(map_inner.position.x, py), Vector2(map_inner.end.x, py), Color(0.08, 0.3, 0.45, 0.32), _s(2))
	_canvas.draw_line(Vector2(map_center.x - _s(100), map_center.y), Vector2(map_center.x + _s(100), map_center.y), Color(0.55, 0.66, 0.68, 0.38), _s(5))
	_canvas.draw_line(Vector2(map_center.x, map_center.y - _s(64)), Vector2(map_center.x, map_center.y + _s(64)), Color(0.55, 0.66, 0.68, 0.38), _s(5))
	for enemy in enemies:
		if not is_instance_valid(enemy) or enemy.health <= 0:
			continue
		var relative := enemy.global_position - player.global_position
		var marker := map_center + Vector2(relative.x, relative.z) * _s(1.35)
		if map_inner.has_point(marker):
			_canvas.draw_circle(marker, _s(4.5), Color(1.0, 0.18, 0.22, 0.95))
	if vehicle.autopilot_enabled and vehicle.autopilot_target != Vector3.ZERO:
		var route := vehicle.autopilot_target - player.global_position
		var marker := map_center + Vector2(route.x, route.z) * _s(1.2)
		marker.x = clampf(marker.x, map_inner.position.x + _s(6), map_inner.end.x - _s(6))
		marker.y = clampf(marker.y, map_inner.position.y + _s(6), map_inner.end.y - _s(6))
		_canvas.draw_line(map_center, marker, green, _s(2))
		_canvas.draw_circle(marker, _s(5), green)
	var heading := -player.global_basis.z
	var arrow := Vector2(heading.x, heading.z).normalized()
	_canvas.draw_colored_polygon(PackedVector2Array([map_center + arrow * _s(13), map_center + arrow.rotated(2.45) * _s(10), map_center + arrow.rotated(-2.45) * _s(10)]), cyan)
	_text(Vector2(map_rect.position.x + _s(12), map_rect.position.y + _s(19)), "LAGOS MAINLAND  /  GPS", int(_s(11)), Color(0.72, 0.91, 1.0))

	# Power and thermal management.
	var power_rect := Rect2(_s(22), _s(170), _s(306), _s(96))
	_panel(power_rect, purple, 0.82)
	_text(Vector2(power_rect.position.x + _s(15), power_rect.position.y + _s(22)), "ION  %d%%" % roundi(vehicle.thruster_energy), int(_s(12)), cyan)
	_bar(Rect2(power_rect.position.x + _s(105), power_rect.position.y + _s(13), _s(75), _s(9)), vehicle.thruster_energy / 100.0, cyan)
	_text(Vector2(power_rect.position.x + _s(195), power_rect.position.y + _s(22)), "BOOST  %d%%" % roundi(vehicle.boost_energy), int(_s(11)), green)
	_bar(Rect2(power_rect.position.x + _s(15), power_rect.position.y + _s(44), _s(165), _s(9)), vehicle.thruster_temperature / 100.0, red if vehicle.thruster_overheated or vehicle.thruster_temperature > 75.0 else orange)
	_text(Vector2(power_rect.position.x + _s(15), power_rect.position.y + _s(70)), "THERMAL  %d C" % roundi(vehicle.thruster_temperature), int(_s(11)), orange if vehicle.thruster_temperature > 75.0 else Color(0.7, 0.82, 0.92))
	_text(Vector2(power_rect.position.x + _s(195), power_rect.position.y + _s(70)), "NITRO  %d%%" % roundi(vehicle.nitro_energy), int(_s(11)), orange)

	# Drivetrain and damage warnings.
	var info_rect := Rect2(w * 0.5 - _s(170), h - _s(102), _s(330), _s(76))
	_panel(info_rect, (red if vehicle.thruster_overheated or vehicle.condition < 30.0 else cyan), 0.72)
	_text(Vector2(info_rect.position.x + _s(16), info_rect.position.y + _s(24)), "DRIVE SYSTEM", int(_s(10)), Color(0.58, 0.78, 0.91))
	_text(Vector2(info_rect.position.x + _s(16), info_rect.position.y + _s(51)), vehicle.engine_status, int(_s(15)), red if vehicle.thruster_overheated or vehicle.condition < 30.0 else green)
	_text(Vector2(info_rect.end.x - _s(14), info_rect.position.y + _s(30)), "%.1fK RPM" % (vehicle.engine_rpm / 1000.0), int(_s(13)), Color(0.9, 0.96, 1.0), HORIZONTAL_ALIGNMENT_RIGHT)
	_text(Vector2(info_rect.end.x - _s(14), info_rect.position.y + _s(54)), "RWD  /  EV", int(_s(10)), cyan, HORIZONTAL_ALIGNMENT_RIGHT)

	# Thrust and impact animations.
	if vehicle.is_thruster_active() or vehicle.nitro_active:
		var glow := 0.18 + 0.1 * (0.5 + 0.5 * sin(_pulse * 15.0))
		_canvas.draw_rect(Rect2(Vector2.ZERO, size), Color(0.1, 0.42, 1.0, glow * 0.12), false, _s(4))
	if _accel_flash > 0.0:
		_canvas.draw_rect(Rect2(Vector2(w * 0.35, _s(210)), Vector2(w * 0.3, _s(3))), Color(0.2, 0.82, 1.0, _accel_flash * 0.75))
	if _impact_flash > 0.0:
		_canvas.draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.12, 0.06, _impact_flash * 0.13), false, _s(12))
		_text(Vector2(0, h * 0.34), "IMPACT  /  BODY DAMAGE", int(_s(18)), Color(1.0, 0.5, 0.35, _impact_flash), HORIZONTAL_ALIGNMENT_CENTER, w)
