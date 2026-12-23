extends CanvasLayer
class_name UrbanHUD

var player: UrbanPlayer
var vehicle: UrbanCoupe
var enemies: Array[RaiderAI] = []
var _stats: Label
var _health_bar: ProgressBar
var _boss_bar: ProgressBar
var _boss_name: Label
var _car_bar: ProgressBar
var _toast: Label
var _crosshair: Label
var _hit_marker: Label
var _hit_marker_timer: float = 0.0
var _joystick: UrbanVirtualJoystick
var _touch_controls: Control

func _ready() -> void:
	_build_hud()
	set_process(true)

func _build_hud() -> void:
	var screen := get_viewport().get_visible_rect().size
	_stats = Label.new()
	_stats.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_stats.offset_left = 8
	_stats.offset_top = 14
	_stats.offset_right = -8
	_stats.offset_bottom = 48
	_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stats.add_theme_font_size_override("font_size", 17)
	_stats.add_theme_color_override("font_color", Color(0.88, 0.97, 0.97))
	_stats.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_stats.add_theme_constant_override("shadow_offset_x", 2)
	_stats.add_theme_constant_override("shadow_offset_y", 2)
	add_child(_stats)

	_health_bar = ProgressBar.new()
	_health_bar.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_health_bar.offset_left = 18
	_health_bar.offset_top = 56
	_health_bar.offset_right = 218
	_health_bar.offset_bottom = 72
	_health_bar.max_value = 100
	_health_bar.show_percentage = false
	_health_bar.add_theme_stylebox_override("background", _style(Color(0.07, 0.09, 0.1, 0.88), Color(0.2, 0.28, 0.3)))
	_health_bar.add_theme_stylebox_override("fill", _style(Color(0.14, 0.68, 0.55), Color(0.25, 0.9, 0.76)))
	add_child(_health_bar)

	_boss_name = Label.new()
	_boss_name.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_boss_name.offset_top = 72
	_boss_name.offset_bottom = 95
	_boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_name.text = "WARLORD — DISTRICT BOSS"
	_boss_name.add_theme_font_size_override("font_size", 13)
	_boss_name.add_theme_color_override("font_color", Color(1.0, 0.61, 0.49))
	add_child(_boss_name)

	_boss_bar = ProgressBar.new()
	_boss_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_boss_bar.anchor_left = 0.5
	_boss_bar.anchor_right = 0.5
	_boss_bar.offset_left = -160
	_boss_bar.offset_right = 160
	_boss_bar.offset_top = 96
	_boss_bar.offset_bottom = 104
	_boss_bar.max_value = 500
	_boss_bar.show_percentage = false
	_boss_bar.add_theme_stylebox_override("background", _style(Color(0.16, 0.055, 0.06, 0.92), Color(0.42, 0.15, 0.16)))
	_boss_bar.add_theme_stylebox_override("fill", _style(Color(0.72, 0.11, 0.15), Color(1.0, 0.36, 0.29)))
	add_child(_boss_bar)

	_car_bar = ProgressBar.new()
	_car_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_car_bar.anchor_left = 0.5
	_car_bar.anchor_right = 0.5
	_car_bar.offset_left = -100
	_car_bar.offset_right = 100
	_car_bar.offset_top = 122
	_car_bar.offset_bottom = 132
	_car_bar.max_value = 100
	_car_bar.show_percentage = false
	_car_bar.add_theme_stylebox_override("background", _style(Color(0.08, 0.11, 0.13, 0.88), Color(0.23, 0.35, 0.38)))
	_car_bar.add_theme_stylebox_override("fill", _style(Color(0.1, 0.57, 0.59), Color(0.22, 0.86, 0.83)))
	_car_bar.visible = false
	add_child(_car_bar)

	_toast = Label.new()
	_toast.set_anchors_preset(Control.PRESET_CENTER)
	_toast.offset_left = -220
	_toast.offset_right = 220
	_toast.offset_top = -60
	_toast.offset_bottom = -20
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_font_size_override("font_size", 22)
	_toast.add_theme_color_override("font_color", Color(1.0, 0.82, 0.38))
	_toast.add_theme_color_override("font_shadow_color", Color.BLACK)
	_toast.add_theme_constant_override("shadow_offset_x", 2)
	_toast.add_theme_constant_override("shadow_offset_y", 2)
	_toast.modulate.a = 0.0
	add_child(_toast)

	_build_combat_reticle()
	_build_touch_controls(screen)

func _style(bg: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(1)
	box.corner_radius_top_left = 7
	box.corner_radius_top_right = 7
	box.corner_radius_bottom_left = 7
	box.corner_radius_bottom_right = 7
	return box

func _build_touch_controls(screen: Vector2) -> void:
	_touch_controls = Control.new()
	_touch_controls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_touch_controls.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_touch_controls)
	_joystick = UrbanVirtualJoystick.new()
	_joystick.anchor_left = 0.0
	_joystick.anchor_top = 1.0
	_joystick.anchor_right = 0.0
	_joystick.anchor_bottom = 1.0
	_joystick.offset_left = 22
	_joystick.offset_top = -174
	_joystick.offset_right = 166
	_joystick.offset_bottom = -30
	_touch_controls.add_child(_joystick)

	var fire := _button("FIRE", Vector2(-104, -120), Vector2(-18, -34), Color(0.66, 0.10, 0.12))
	fire.custom_minimum_size = Vector2(86, 86)
	fire.z_index = 20
	fire.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	fire.button_down.connect(_on_fire_down)
	fire.button_up.connect(_on_fire_up)
	# `pressed` also catches short Android taps on devices that deliver a release
	# without a reliable hold event. The player queues it through the next shot window.
	fire.pressed.connect(_on_fire_tap)
	var reload := _button("RELOAD", Vector2(-178, -94), Vector2(-116, -32), Color(0.12, 0.2, 0.24))
	reload.pressed.connect(_on_reload)
	var drive := _button("DRIVE", Vector2(-252, -100), Vector2(-188, -36), Color(0.08, 0.39, 0.38))
	drive.pressed.connect(_on_drive)
	var brake := _button("BRAKE", Vector2(-170, -170), Vector2(-112, -112), Color(0.25, 0.29, 0.32))
	brake.button_down.connect(_on_brake_down)
	brake.button_up.connect(_on_brake_up)
	var jump := _button("JUMP", Vector2(-82, -174), Vector2(-24, -116), Color(0.31, 0.34, 0.2))
	jump.pressed.connect(_on_jump)
	var melee := _button("MELEE", Vector2(-250, -174), Vector2(-186, -116), Color(0.46, 0.27, 0.10))
	melee.pressed.connect(_on_melee)

	var touch_visible := DisplayServer.is_touchscreen_available() or screen.x < 900.0
	_touch_controls.visible = touch_visible

func _button(text_value: String, top_left: Vector2, bottom_right: Vector2, color: Color) -> Button:
	var button := Button.new()
	button.text = text_value
	button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	button.offset_left = top_left.x
	button.offset_top = top_left.y
	button.offset_right = bottom_right.x
	button.offset_bottom = bottom_right.y
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	button.add_theme_font_size_override("font_size", 14)
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_stylebox_override("normal", _style(Color(color.r, color.g, color.b, 0.86), Color(0.75, 0.9, 0.9, 0.65)))
	button.add_theme_stylebox_override("hover", _style(Color(color.r * 1.18, color.g * 1.18, color.b * 1.18, 0.95), Color.WHITE))
	button.add_theme_stylebox_override("pressed", _style(Color(color.r * 0.72, color.g * 0.72, color.b * 0.72, 0.98), Color.WHITE))
	_touch_controls.add_child(button)
	return button

func _build_combat_reticle() -> void:
	_crosshair = Label.new()
	_crosshair.text = "+"
	_crosshair.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair.offset_left = -10
	_crosshair.offset_right = 10
	_crosshair.offset_top = -17
	_crosshair.offset_bottom = 17
	_crosshair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_crosshair.add_theme_font_size_override("font_size", 27)
	_crosshair.add_theme_color_override("font_color", Color(0.92, 0.98, 0.92, 0.86))
	_crosshair.add_theme_color_override("font_shadow_color", Color(0.02, 0.04, 0.05, 0.9))
	_crosshair.add_theme_constant_override("shadow_offset_x", 1)
	_crosshair.add_theme_constant_override("shadow_offset_y", 1)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_crosshair)
	_hit_marker = Label.new()
	_hit_marker.text = "×"
	_hit_marker.set_anchors_preset(Control.PRESET_CENTER)
	_hit_marker.offset_left = -15
	_hit_marker.offset_right = 15
	_hit_marker.offset_top = -22
	_hit_marker.offset_bottom = 22
	_hit_marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hit_marker.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hit_marker.add_theme_font_size_override("font_size", 34)
	_hit_marker.add_theme_color_override("font_color", Color(1.0, 0.35, 0.20))
	_hit_marker.add_theme_color_override("font_shadow_color", Color.BLACK)
	_hit_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hit_marker.visible = false
	add_child(_hit_marker)

func _process(delta: float) -> void:
	_hit_marker_timer = maxf(0.0, _hit_marker_timer - delta)
	if _hit_marker_timer <= 0.0 and _hit_marker != null:
		_hit_marker.visible = false
	if is_instance_valid(player):
		_crosshair.visible = not player.is_driving
		player.touch_move = _joystick.value
		var alive := 0
		var boss_health := 0
		for enemy in enemies:
			if is_instance_valid(enemy):
				if enemy.is_boss:
					boss_health = enemy.health
				elif enemy.health > 0:
					alive += 1
		if player.is_driving and is_instance_valid(vehicle):
			_stats.text = "DRIVING  ·  %d KM/H  ·  RAIDERS %d" % [roundi(vehicle.get_speed_kph()), alive]
			_car_bar.visible = true
			_car_bar.value = vehicle.get_condition()
		else:
			_stats.text = "URBAN STRIKE  /  HP %d  ·  AMMO %d / %d  ·  RAIDERS %d" % [player.health, player.ammo, player.reserve_ammo, alive]
			_car_bar.visible = false
			_health_bar.value = player.health
		_boss_bar.value = boss_health
		_boss_name.visible = boss_health > 0
		_boss_bar.visible = boss_health > 0

func _on_fire_down() -> void:
	if is_instance_valid(player):
		player.request_fire(true)

func _on_fire_up() -> void:
	if is_instance_valid(player):
		player.request_fire(false)

func _on_fire_tap() -> void:
	if is_instance_valid(player):
		player.request_fire(true)
		player.request_fire(false)

func _on_reload() -> void:
	if is_instance_valid(player):
		player.reload_weapon()

func _on_drive() -> void:
	if is_instance_valid(player):
		player.try_enter_or_exit_vehicle()

func _on_brake_down() -> void:
	if is_instance_valid(player):
		player.touch_brake = true

func _on_brake_up() -> void:
	if is_instance_valid(player):
		player.touch_brake = false

func _on_jump() -> void:
	if is_instance_valid(player):
		player.touch_jump = true

func _on_melee() -> void:
	if is_instance_valid(player):
		player.touch_melee = true

func _show_hit_marker() -> void:
	_hit_marker.visible = true
	_hit_marker_timer = 0.16

func show_toast(message: String, duration: float = 1.25) -> void:
	_toast.text = message
	_toast.modulate.a = 1.0
	var tween := create_tween()
	tween.tween_interval(duration)
	tween.tween_property(_toast, "modulate:a", 0.0, 0.32)