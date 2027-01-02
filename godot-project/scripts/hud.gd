extends CanvasLayer
class_name UrbanHUD

var player: UrbanPlayer
var vehicle: UrbanCoupe
var drone: ReconDrone
var holo_map: HoloMap
var enemies: Array[RaiderAI] = []
var controls: TouchControls
## Which district the screen says you are in.
var district_name := "Alimosho"
## The mission under way here, if any.
var mission: Mission

var _canvas: Control
var _toast := ""
var _toast_time := 0.0
var _hit_time := 0.0
## What the marker shows: a head shot and a kill each look different.
var hit_region := "body"
var hit_killed := false
var hit_amount := 0
var _hurt_time := 0.0
var _last_health := 100
var _victory := false

func _ready() -> void:
	layer = 1
	_canvas = Control.new()
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_hud)
	add_child(_canvas)
	controls = TouchControls.new()
	controls.visible = DisplayServer.is_touchscreen_available()
	add_child(controls)
	controls.pressed.connect(_on_pressed)
	controls.released.connect(_on_released)
	controls.looked.connect(_on_looked)
	drone.status.connect(func(message): show_toast(message, 1.8))
	drone.scanned.connect(func(found): show_toast("SCAN COMPLETE - %d HOSTILE%s TAGGED" % [found, "" if found == 1 else "S"], 2.2))
	drone.deployed_changed.connect(_on_drone_changed)

var _horn_wait := 0.0

## Hoot from whatever is being driven: people get out of the way, traffic gets
## a move on, and raiders come to look.
func sound_horn() -> void:
	if not player.is_driving or not is_instance_valid(player.vehicle) or _horn_wait > 0.0:
		return
	_horn_wait = 0.5
	var at := player.vehicle.global_position
	var forward := -player.vehicle.global_basis.z
	Effects.sound(get_tree().current_scene, "horn", at + Vector3.UP, -4.0)
	get_tree().call_group("crowd", "horn", at, forward)
	get_tree().call_group("enemies", "hear_noise", at, 25.0)

func alive_count() -> int:
	var alive := 0
	for enemy in enemies:
		if is_instance_valid(enemy) and enemy.health > 0:
			alive += 1
	return alive

func _on_drone_changed(active: bool) -> void:
	controls.release_all()
	# After a successful scan the wrist map opens by itself.
	if not active and not holo_map.is_open:
		for enemy in enemies:
			if is_instance_valid(enemy) and enemy.health > 0 and enemy.tagged_time > 0.0:
				holo_map.toggle()
				break

func _on_pressed(id: String) -> void:
	match id:
		"fire":
			player.request_fire(true)
		"jump":
			player.touch_jump = true
		"gfx":
			Quality.low = not Quality.low
			Quality.save_choice()
			Quality.apply(get_tree().current_scene if get_parent() == null else get_parent())
			show_toast("GRAPHICS: LOW (FASTER)" if Quality.low else "GRAPHICS: HIGH", 1.5)
		"slide":
			player.touch_slide = true
		"horn":
			sound_horn()
		"reload":
			player.reload_weapon()
		"sprint":
			player.sprint_toggle = not player.sprint_toggle
		"melee":
			player.melee_down = true
			player.melee_tap = true
		"block":
			player.block_down = true
		"kick":
			player.kick_down = true
			player.kick_tap = true
		"clinch":
			player.grapple_tap = true
		"disarm":
			player.disarm_tap = true
		"style":
			player.style_tap = true
		"drone":
			drone.deploy()
		"map":
			holo_map.toggle()
		"car", "exit_car":
			player.try_enter_or_exit_vehicle()
		"brake":
			player.touch_brake = true
		"thrust":
			vehicle.set_thrust_pressed(true)
		"boost":
			vehicle.set_boost_pressed(true)
		"nitro":
			vehicle.activate_nitro()
		"drift":
			vehicle.set_drift_pressed(true)
		"camera":
			vehicle.toggle_camera()
			show_toast("COCKPIT CAMERA" if vehicle.camera_mode == 1 else "CHASE CAMERA", 1.0)
		"autopilot":
			if not vehicle.autopilot_enabled:
				var target: RaiderAI
				var distance := INF
				for enemy in enemies:
					if is_instance_valid(enemy) and enemy.health > 0:
						var d := vehicle.global_position.distance_squared_to(enemy.global_position)
						if d < distance:
							distance = d
							target = enemy
				if target != null:
					vehicle.set_autopilot_target(target.global_position)
				else:
					vehicle.set_autopilot_target(vehicle.global_position - vehicle.global_basis.z * 160.0)
			vehicle.toggle_autopilot()
			show_toast("AUTOPILOT ENGAGED" if vehicle.autopilot_enabled else "AUTOPILOT OFF", 1.2)
		"scan":
			drone.scan()
		"recall":
			drone.recall("Drone recalled")
		"restart":
			get_tree().reload_current_scene()

func _on_released(id: String) -> void:
	if id == "fire":
		player.request_fire(false)
	elif id == "melee":
		player.melee_down = false
	elif id == "block":
		player.block_down = false
	elif id == "kick":
		player.kick_down = false
	elif id == "brake":
		player.touch_brake = false
	elif id == "thrust":
		vehicle.set_thrust_pressed(false)
	elif id == "boost":
		vehicle.set_boost_pressed(false)
	elif id == "drift":
		vehicle.set_drift_pressed(false)

func _on_looked(relative: Vector2) -> void:
	if drone.deployed:
		drone.add_look(-relative.x * 0.0042, -relative.y * 0.0032)
	else:
		var turn := relative * LookSettings.BASE * Vector2(LookSettings.horizontal, LookSettings.vertical) * player.look_scale
		player.add_look(-turn.x, -turn.y)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_H:
		sound_horn()
	if event.is_action_pressed("drone"):
		drone.toggle()
	elif event.is_action_pressed("holo_map"):
		holo_map.toggle()
	elif event.is_action_pressed("drone_scan"):
		drone.scan()
	elif _victory and event.is_action_pressed("ui_accept"):
		get_tree().reload_current_scene()

## The last confirmed hit, and the layer that draws it.
var feedback: CombatFeedback

func show_hit_marker(region: String, amount: int, killed: bool, target: Node3D, point: Vector3) -> void:
	_hit_time = CombatFeedback.KILL_MARK_SECONDS if killed else CombatFeedback.MARK_SECONDS
	hit_region = region
	hit_killed = killed
	hit_amount = amount
	if feedback != null:
		feedback.confirm(region, amount, killed, target, point)

func show_dry_fire(has_reserve: bool) -> void:
	show_toast("MAGAZINE EMPTY - RELOADING" if has_reserve else "OUT OF AMMO", 1.3)

func ammo_text() -> String:
	if player.is_reloading():
		return "RELOADING"
	if player.ammo <= 0:
		return "EMPTY  /  %d" % player.reserve_ammo
	return "%d  /  %d" % [player.ammo, player.reserve_ammo]

func show_toast(message: String, duration: float = 1.3) -> void:
	_toast = message
	_toast_time = duration

func _process(delta: float) -> void:
	_horn_wait = maxf(0.0, _horn_wait - delta)
	_toast_time = maxf(0.0, _toast_time - delta)
	_hit_time = maxf(0.0, _hit_time - delta)
	_hurt_time = maxf(0.0, _hurt_time - delta)
	if player.health < _last_health:
		_hurt_time = 0.5
	_last_health = player.health
	if drone.deployed:
		drone.move_input = controls.stick
		drone.climb_input = (1.0 if controls.buttons.up.down > 0 else 0.0) - (1.0 if controls.buttons.down.down > 0 else 0.0)
		player.touch_move = Vector2.ZERO
	else:
		player.touch_move = controls.stick
	if not _victory and not enemies.is_empty() and alive_count() == 0 and (mission == null or mission.done):
		_victory = true
		if mission == null:
			show_toast("DISTRICT CLEARED", 9999.0)
	var groups: Array
	if drone.deployed:
		groups = ["drone"]
	elif player.is_driving:
		groups = ["driving"]
	else:
		groups = ["foot"]
		if player.in_brawl():
			groups.append("brawl")
		if is_instance_valid(vehicle) and player.global_position.distance_to(vehicle.global_position) <= vehicle.reach():
			groups.append("car")
	if _victory:
		groups.append("victory")
	controls.set_groups(groups)
	controls.buttons.sprint.lit = player.sprint_toggle
	controls.buttons.map.lit = holo_map.is_open
	controls.buttons.gfx.label = "LOW" if Quality.low else "HIGH"
	if is_instance_valid(vehicle):
		controls.buttons.autopilot.lit = vehicle.autopilot_enabled
		controls.buttons.boost.lit = vehicle.boost_pressed
		controls.buttons.thrust.lit = vehicle.is_thruster_active()
		controls.buttons.drift.lit = vehicle.drift_pressed
		controls.buttons.nitro.lit = vehicle.nitro_active
	_watch_frame_rate(delta)
	if not player.is_driving:
		var hanging := player.parkour.hanging()
		controls.buttons.jump.label = "CLIMB" if hanging else "JUMP"
		var brawl := player.in_brawl()
		_label_holds(brawl)
		controls.buttons.slide.label = "DROP" if hanging else ("DODGE" if brawl and not player.sprint_toggle else "SLIDE")
	_canvas.queue_redraw()
	controls.queue_redraw()

## The close-combat buttons say what they would do right now.
func _label_holds(brawl: bool) -> void:
	var fighter := player.fighter
	var label := "CLINCH"
	match fighter.state:
		"clinch": label = "THROW"
		"mount": label = "GET UP"
		"clinched", "mounted": label = "BREAK!"
		_:
			if brawl and fighter.floored() != null:
				label = "MOUNT"
	controls.buttons.clinch.label = label
	controls.buttons.style.label = Fighter.STYLES[fighter.style].name.replace(" ", "\n")
	var other := fighter.nearest(1.9) if brawl and fighter.ready() else null
	controls.buttons.disarm.group = "brawl" if other != null and other.armed.call() else "off"

func _text(at: Vector2, value: String, size_: int, colour := Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	var font := ThemeDB.fallback_font
	_canvas.draw_string_outline(font, at, value, align, width, size_, 5, Color(0, 0, 0, 0.8))
	_canvas.draw_string(font, at, value, align, width, size_, colour)

func _bar(rect: Rect2, fraction: float, colour: Color) -> void:
	_canvas.draw_rect(rect, Color(0.03, 0.05, 0.06, 0.75))
	_canvas.draw_rect(Rect2(rect.position, Vector2(rect.size.x * clampf(fraction, 0.0, 1.0), rect.size.y)), colour)
	_canvas.draw_rect(rect, Color(1, 1, 1, 0.45), false, 1.5)

func _draw_hud() -> void:
	var screen := _canvas.size
	var centre := screen * 0.5
	if screen.y > screen.x:
		_text(Vector2(0, 150), "ROTATE YOUR PHONE TO LANDSCAPE", 40, Color(1.0, 0.82, 0.35), HORIZONTAL_ALIGNMENT_CENTER, screen.x)
	if _toast_time > 0.0:
		_text(Vector2(0, screen.y * 0.27), _toast, 30, Color(1.0, 0.84, 0.4), HORIZONTAL_ALIGNMENT_CENTER, screen.x)
	if _hurt_time > 0.0:
		for i in 6:
			_canvas.draw_rect(Rect2(Vector2.ONE * i * 12.0, screen - Vector2.ONE * i * 24.0), Color(0.9, 0.05, 0.02, _hurt_time * (0.55 - i * 0.08)), false, 12.0)
	if drone.deployed or player.is_driving:
		return
	_bar(Rect2(24, 24, 260, 18), player.health / float(player.max_health), Color(0.14, 0.75, 0.55) if player.health > 30 else Color(0.9, 0.2, 0.15))
	_text(Vector2(24, 68), "HP %d" % player.health, 20)
	_text(Vector2(24, 100), ammo_text(), 28, Color(1.0, 0.45, 0.3) if player.ammo <= 6 else Color.WHITE)
	_text(Vector2(0, 40), mission.objective() if mission else "CLEAR THE DISTRICT  -  HOSTILES %d" % alive_count(), 22, Color(0.9, 0.97, 1.0), HORIZONTAL_ALIGNMENT_CENTER, screen.x)
	for enemy in enemies:
		if is_instance_valid(enemy) and enemy.is_boss and enemy.health > 0:
			_text(Vector2(0, 68), "WARLORD - DISTRICT BOSS", 16, Color(1.0, 0.65, 0.52), HORIZONTAL_ALIGNMENT_CENTER, screen.x)
			_bar(Rect2(centre.x - 160, 76, 320, 9), enemy.health / float(enemy.maximum_health), Color(0.8, 0.13, 0.16))
	if player.is_driving:
		_text(Vector2(24, 136), "%d km/h   CAR %d%%" % [roundi(vehicle.get_speed_kph()), roundi(vehicle.get_condition())], 24)
		return
	if not player.is_alive:
		_text(Vector2(0, centre.y), "OPERATOR DOWN", 46, Color(1.0, 0.35, 0.3), HORIZONTAL_ALIGNMENT_CENTER, screen.x)
		return
	var gap := 9.0 + Vector2(player.velocity.x, player.velocity.z).length() * 1.4 + (6.0 if player.fire_down else 0.0)
	for axis in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		_canvas.draw_line(centre + axis * gap, centre + axis * (gap + 11.0), Color(0, 0, 0, 0.7), 4.0)
		_canvas.draw_line(centre + axis * gap, centre + axis * (gap + 11.0), Color(0.95, 1.0, 0.95), 2.0)
	_canvas.draw_circle(centre, 2.0, Color.WHITE)
	if _hit_time > 0.0:
		for axis in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			_canvas.draw_line(centre + axis * 9.0, centre + axis * 22.0, Color(1.0, 0.3, 0.2), 4.0)

var _slow_time := 0.0

## On LOW, drop the 3D resolution further while the phone cannot keep up.
func _watch_frame_rate(delta: float) -> void:
	if not Quality.low:
		return
	_slow_time = _slow_time + delta if Engine.get_frames_per_second() < 27.0 else 0.0
	var viewport := get_viewport()
	if _slow_time > 3.0 and viewport.scaling_3d_scale > 0.5:
		viewport.scaling_3d_scale = maxf(0.5, viewport.scaling_3d_scale - 0.08)
		_slow_time = 0.0
