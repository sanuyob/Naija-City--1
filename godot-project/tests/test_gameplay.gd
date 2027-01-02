extends SceneTree
## End-to-end gameplay checks. Runs the real main scene and drives it with
## simulated screen touches.
##   godot --headless --fixed-fps 60 --path godot-project -s tests/test_gameplay.gd

var game: Node3D
var player: UrbanPlayer
var hud: UrbanHUD
var pad: TouchControls
var passed := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func check(condition: bool, label: String, detail: String = "") -> void:
	if condition:
		passed += 1
		print("  PASS  ", label, "  ", detail)
	else:
		failed += 1
		print("  FAIL  ", label, "  ", detail)

func frames(count: int) -> void:
	for i in count:
		await physics_frame
		await process_frame

func touch(finger: int, at: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = root.get_final_transform() * at
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func drag(finger: int, at: Vector2, relative: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = finger
	event.position = root.get_final_transform() * at
	event.relative = root.get_final_transform().get_scale() * relative
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func tap(id: String) -> void:
	touch(7, pad.centre_of(id), true)
	await frames(2)
	touch(7, pad.centre_of(id), false)
	await frames(1)

func stick(finger: int, push: Vector2) -> void:
	var base := Vector2(180, pad.size.y - 180)
	touch(finger, base, true)
	drag(finger, base + push * TouchControls.STICK_RADIUS, push * TouchControls.STICK_RADIUS)

func load_game(freeze_enemies := true) -> void:
	if game:
		game.queue_free()
		await frames(2)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await frames(4)
	player = game.player
	hud = game.hud
	pad = hud.controls
	pad.visible = true
	if freeze_enemies:
		for enemy in game.enemies:
			enemy.process_mode = Node.PROCESS_MODE_DISABLED
	game.car.global_position = Vector3(30, 0.6, 20)
	await frames(30)

func bullets() -> Array:
	return get_nodes_in_group("projectiles")

func place_enemy(index: int, at: Vector3, yaw: float) -> RaiderAI:
	var enemy: RaiderAI = game.enemies[index]
	enemy.global_position = at
	enemy.rotation.y = yaw
	enemy._home = at
	enemy._destination = at
	enemy._aim_yaw = yaw
	return enemy

## Physically present and animated, but not thinking.
func dummy(index: int, at: Vector3) -> RaiderAI:
	var enemy := place_enemy(index, at, PI)
	enemy.process_mode = Node.PROCESS_MODE_INHERIT
	enemy.set_physics_process(false)
	return enemy

func park_others(keep: int) -> void:
	for i in game.enemies.size():
		if i != keep:
			game.enemies[i].process_mode = Node.PROCESS_MODE_DISABLED
			game.enemies[i].global_position = Vector3(-40 + i * 3, 0, 55)

func _run() -> void:
	root.size = Vector2i(1280, 720)
	await test_characters()
	await test_poses()
	await test_fire()
	await test_movement()
	await test_combat()
	await test_enemy_ai()
	await test_drone()
	await test_life_and_vehicle()
	await test_vehicle_systems()
	await test_parkour()
	await test_melee()
	await test_ragdoll()
	await test_ik()
	await test_martial()
	await test_gunplay()
	await test_floored_target()
	await test_removed_body()
	await test_thirty_moves()
	await test_hit_out_of_moves()
	await test_hands()
	await test_feedback()
	await test_presentation()
	await test_scope()
	await test_free_look()
	await test_camera_shooting()
	await test_weapon_modes()
	await test_performance()
	print("\n%d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)

func test_characters() -> void:
	print("\n== Ara characters ==")
	await load_game()
	var wearers: Array = [player.visual]
	for enemy in game.enemies:
		wearers.append(enemy.visual)
	var names := wearers.map(func(v): return v.character)
	check(names == ["Mija", "Bala", "Tunde", "Bala", "Kola"], "each fighter has a fixed character", str(names))
	for visual: CharacterVisual in wearers:
		var clips_ok: bool = CharacterVisual.POSES.all(func(c): return visual._player.has_animation(visual._full_name(c)))
		for clip in CharacterVisual.LOOPING + CharacterVisual.ONE_SHOTS:
			clips_ok = clips_ok and visual._player.has_animation(clip)
		var meshes := visual.model.find_children("*", "MeshInstance3D", true, false).filter(func(m): return not visual.weapon_socket.is_ancestor_of(m))
		check(visual.model.scene_file_path.ends_with(visual.character + ".glb") and meshes.size() == 2 and clips_ok,
			"%s wears the Ara model with every clip the game plays" % visual.character)
		check(visual.gun.get_parent() == visual.weapon_socket and visual.weapon_socket.bone_name == "WeaponR", "%s holds the rifle in WeaponR" % visual.character)
		var skeleton := visual.skeleton
		var head := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("HeadTop_End")).origin
		var height := head.y - visual.global_position.y
		check(height > 1.55 and height < 2.15, "%s stands at human height" % visual.character, "%.2f m" % height)
	var skin := (player.visual.face.mesh.surface_get_material(0) as StandardMaterial3D).albedo_texture
	check(skin.get_width() == 2048, "the skin texture is still 2K", "%d px" % skin.get_width())
	check(player.visual.face.find_blend_shape_by_name("jawOpen") >= 0 and player.visual.skeleton.find_bone("Jaw") >= 0, "facial rig and expressions are present")
	stick(0, Vector2.ZERO)
	touch(0, Vector2.ZERO, false)
	await frames(30)
	touch(1, pad.centre_of("fire"), true)
	await frames(30)
	var barrel := player.visual.gun.global_basis.z
	var look := -player.camera.global_basis.z
	check(barrel.dot(look) > 0.95, "the barrel points where the camera aims", "%.3f" % barrel.dot(look))
	var gun := player.visual.gun
	var left := player.visual.skeleton.global_transform * player.visual.skeleton.get_bone_global_pose(player.visual.skeleton.find_bone("LeftHandMiddle1")).origin
	var on_gun := gun.global_transform.affine_inverse() * left
	check(Vector2(on_gun.x, on_gun.y).length() < 0.22 and on_gun.z > 0.05 and on_gun.z < 0.6, "the left hand reaches the rifle", str(on_gun.snapped(Vector3.ONE * 0.01)))
	touch(1, pad.centre_of("fire"), false)
	await frames(30)

## The clip asked for must be the one on the bones, not just a state name.
func test_poses() -> void:
	print("\n== Animation reaches the skeleton ==")
	var visual := CharacterVisual.new("operator")
	root.add_child(visual)
	await frames(5)
	var skeleton := visual.skeleton
	var bones := ["Hips", "Spine2", "LeftHand", "RightHand", "LeftFoot", "RightFoot"].map(func(n): return skeleton.find_bone(n))
	var wrong: Array = []
	var seen := {}
	for clip: String in CharacterVisual.POSES:
		var at := visual.clip_length(clip) * 0.5
		visual.pose(clip, at)
		await frames(20)
		var animation := visual._player.get_animation(visual._full_name(clip))
		var off := 0.0
		for bone: int in bones:
			off = maxf(off, skeleton.get_bone_global_pose(bone).origin.distance_to(visual._pose_in(animation, bone, at).origin))
		if off * visual.model.scale.y > 0.03:
			wrong.append("%s %.2f m" % [clip, off * visual.model.scale.y])
		seen[clip] = skeleton.get_bone_global_pose(bones[3]).origin
	check(wrong.is_empty(), "every move puts its own clip on the body", str(wrong))
	check(seen["Hang"].distance_to(seen["Zip_Hang"]) > 0.05 and seen["Dodge_L"].distance_to(seen["Roll"]) > 0.05, "hang, zip, dodge and roll look different")
	visual.end_pose()
	var body := Node3D.new()
	root.add_child(body)
	var states: Array = []
	for travel in [Vector3(-2, 0, 0), Vector3(2, 0, 0), Vector3(0, 0, 2), Vector3(0, 0, -2)]:
		body.rotation.y = 0.0
		await frames(12)
		visual.animate_motion(body, travel, 0.0, 0.0, true, false, true, 1.0 / 60.0)
		states.append(visual.locomotion)
	check(states == ["strafe_l", "strafe_r", "aim_back", "aim_walk"], "aimed movement picks strafe, back and forward", str(states))
	body.queue_free()
	visual.queue_free()
	await frames(2)

func test_fire() -> void:
	print("\n== FIRE button and travelling bullets ==")
	await load_game()
	var ammo := player.ammo
	touch(0, pad.centre_of("fire"), true)
	await frames(2)
	touch(0, pad.centre_of("fire"), false)
	var seen: Array = []
	for i in 24:
		await frames(1)
		if not bullets().is_empty():
			seen.append(bullets()[0].global_position)
	check(player.ammo == ammo - 1, "a quick tap fires exactly one round", "ammo %d -> %d" % [ammo, player.ammo])
	check(seen.size() >= 3 and seen[0].distance_to(seen[2]) > 1.5, "the bullet exists for several frames and travels", "%d frames seen" % seen.size())
	if seen.size() >= 3:
		check(seen[0].distance_to(player.global_position + Vector3.UP * 1.4) < 3.5, "the bullet starts near the weapon", "%.2f m" % seen[0].distance_to(player.global_position))

	await frames(40)
	ammo = player.ammo
	touch(0, pad.centre_of("fire"), true)
	await frames(60)
	touch(0, pad.centre_of("fire"), false)
	var burst := ammo - player.ammo
	check(burst >= 6 and burst <= 9, "holding FIRE keeps shooting", "%d rounds in one second" % burst)
	await frames(30)
	var after := player.ammo
	await frames(20)
	check(player.ammo == after, "releasing FIRE stops shooting")

	await frames(60)
	ammo = player.ammo
	var start := player.global_position
	stick(0, Vector2(0, -1))
	touch(1, pad.centre_of("fire"), true)
	await frames(60)
	check(player.global_position.distance_to(start) > 1.5 and player.ammo < ammo, "steer with one thumb and fire with the other", "moved %.1f m, fired %d" % [player.global_position.distance_to(start), ammo - player.ammo])
	touch(1, pad.centre_of("fire"), false)
	touch(0, Vector2(180, 540), false)

	await frames(60)
	ammo = player.ammo
	var yaw := player.look_yaw
	touch(2, Vector2(850, 300), true)
	drag(2, Vector2(930, 300), Vector2(80, 0))
	await frames(10)
	touch(2, Vector2(930, 300), false)
	check(player.ammo == ammo, "dragging to look does not fire")
	check(absf(player.look_yaw - yaw) > 0.2, "dragging turns the camera")

	await tap("reload")
	check(player.is_reloading() and player.visual.is_reload_animating(), "RELOAD starts with its animation")
	await frames(100)
	check(player.ammo == player.weapon.magazine, "reload refills the magazine", "%d / %d" % [player.ammo, player.reserve_ammo])
	player.ammo = 0
	await tap("fire")
	await frames(20)
	check(player.is_reloading(), "firing an empty magazine reloads")

func test_movement() -> void:
	print("\n== Walking and running ==")
	await load_game()
	for degrees in [0.0, 90.0, 180.0, -90.0]:
		player.global_position = Vector3(-3.0, 0.2, 38.0)
		player.velocity = Vector3.ZERO
		player.look_yaw = deg_to_rad(degrees)
		await frames(20)
		var start := player.global_position
		var forward := -player.camera.global_basis.z
		forward.y = 0.0
		stick(0, Vector2(0, -1))
		await frames(40)
		touch(0, Vector2.ZERO, false)
		var moved := player.global_position - start
		moved.y = 0.0
		check(moved.normalized().dot(forward.normalized()) > 0.98, "stick forward follows the camera at %d degrees" % int(degrees))
		await frames(30)

	player.look_yaw = 0.0
	var gaits := [[Vector2(0, -0.45), false, "walk", 1.7], [Vector2(0, -1), false, "jog", 4.4], [Vector2(0, -1), true, "sprint", 6.8]]
	for gait in gaits:
		player.global_position = Vector3(-3.0, 0.2, 55.0)
		player.velocity = Vector3.ZERO
		player.sprint_toggle = gait[1]
		await frames(20)
		stick(0, gait[0])
		await frames(4)
		var early := Vector2(player.velocity.x, player.velocity.z).length()
		await frames(50)
		var speed := Vector2(player.velocity.x, player.velocity.z).length()
		check(absf(speed - gait[3]) < 0.2 and player.visual.locomotion == gait[2], "%s speed and animation" % gait[2], "%.2f m/s, '%s'" % [speed, player.visual.locomotion])
		if gait[2] != "walk":
			check(early < speed * 0.6, "%s accelerates instead of snapping" % gait[2], "%.2f after 4 frames" % early)
		var skeleton := player.visual.skeleton
		var foot := skeleton.find_bone("LeftFoot")
		var lowest := 9.0
		var highest := -9.0
		for i in 80:
			await frames(1)
			var foot_height := skeleton.get_bone_global_pose(foot).origin.y
			lowest = minf(lowest, foot_height)
			highest = maxf(highest, foot_height)
		check(highest - lowest > 0.12, "%s legs keep cycling (clip loops)" % gait[2], "foot swing %.2f m" % (highest - lowest))
		touch(0, Vector2.ZERO, false)
		await frames(30)
	check(Vector2(player.velocity.x, player.velocity.z).length() < 0.05 and player.visual.locomotion == "idle", "comes to rest in idle")
	var facing_test := -player.global_basis.z
	check(facing_test.dot(Vector3(0, 0, -1)) > 0.9, "character faces the way it ran")

func test_combat() -> void:
	print("\n== Bullets against targets and walls ==")
	await load_game()
	player.global_position = Vector3(0, 0.1, 40)
	var enemy := dummy(0, Vector3(0, 0.05, 25))
	await frames(10)
	player.look_yaw = 0.0
	player.look_pitch = -0.06
	await frames(20)
	await aim_at(enemy.chest_position())
	touch(0, pad.centre_of("fire"), true)
	var first_bullet_frame := -1
	var damaged_frame := -1
	for i in 90:
		await frames(1)
		if first_bullet_frame < 0 and not bullets().is_empty():
			first_bullet_frame = i
		if damaged_frame < 0 and enemy.health < enemy.maximum_health:
			damaged_frame = i
	touch(0, pad.centre_of("fire"), false)
	check(damaged_frame >= 0, "bullets damage a raider 15 m away", "health %d" % enemy.health)
	check(damaged_frame - first_bullet_frame >= 6, "damage lands when the bullet arrives, not on the trigger", "%d frames of flight" % (damaged_frame - first_bullet_frame))
	check(enemy.state == RaiderAI.State.DEAD and enemy.visual.is_dead, "raider dies and plays the death animation")

	await load_game()
	player.global_position = Vector3(0, 0.1, 40)
	enemy = dummy(0, Vector3(0, 0.05, 28))
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8, 4, 0.5)
	shape.shape = box
	wall.add_child(shape)
	game.add_child(wall)
	wall.global_position = Vector3(0, 2, 33)
	await frames(30)
	await tap("fire")
	await frames(60)
	check(enemy.health == enemy.maximum_health, "a wall stops bullets")
	var fast := Projectile.fire(game, Vector3(0, 1.5, 36), Vector3(0, 0, -1), 900.0, 10, Projectile.WORLD | Projectile.ENEMY, player, Color.WHITE)
	await frames(3)
	check(not is_instance_valid(fast) and enemy.health == enemy.maximum_health, "even very fast bullets cannot tunnel")

func test_enemy_ai() -> void:
	print("\n== Enemy AI ==")
	await load_game(false)
	await frames(240)
	var unaware := true
	for raider in game.enemies:
		unaware = unaware and raider.state == RaiderAI.State.PATROL
	check(unaware and player.health == 100, "the district starts quiet")
	await load_game(false)
	park_others(0)
	player.global_position = Vector3(-2.6, 0.1, 48)
	var enemy := place_enemy(0, Vector3(-2.6, 0.05, 36), 0.0)
	enemy._wait = 100.0
	await frames(60)
	check(enemy.state == RaiderAI.State.PATROL, "does not see a player behind its back", enemy.state_name())
	enemy.rotation.y = PI
	enemy._aim_yaw = PI
	await frames(90)
	check(enemy.state == RaiderAI.State.COMBAT, "spots a player in view and engages", enemy.state_name())
	var health := player.health
	var saw_enemy_bullet := false
	for i in 420:
		await frames(1)
		for bullet in bullets():
			if bullet.shooter == enemy:
				saw_enemy_bullet = true
	check(saw_enemy_bullet and enemy.shots_fired >= 3, "fires visible bursts", "%d shots" % enemy.shots_fired)
	# Aim is deliberately imperfect, so allow a few more bursts.
	for i in 900:
		if player.health < health:
			break
		await frames(1)
	check(player.health < health, "its bullets hurt the player", "%d -> %d" % [health, player.health])

	await load_game(false)
	park_others(0)
	player.global_position = Vector3(30, 0.1, 55)
	enemy = place_enemy(0, Vector3(0, 0.05, 36), 0.0)
	enemy._wait = 100.0
	await frames(30)
	enemy.hear_noise(Vector3(0, 0, 52), 45.0)
	var from := enemy.global_position
	await frames(150)
	check(enemy.state != RaiderAI.State.PATROL, "reacts to gunfire it cannot see", enemy.state_name())
	check(enemy.global_position.distance_to(Vector3(0, 0, 52)) < from.distance_to(Vector3(0, 0, 52)) - 4.0, "walks over to investigate", "%.1f m travelled" % enemy.global_position.distance_to(from))

	var map := game.get_world_3d().navigation_map
	var path := NavigationServer3D.map_get_path(map, Vector3(-8, 0.3, -32), Vector3(-3, 0.3, -32), true)
	var barrier_path := NavigationServer3D.map_get_path(map, Vector3(-5.9, 0.3, -28), Vector3(-5.9, 0.3, -36), true)
	var length := 0.0
	for i in range(1, barrier_path.size()):
		length += barrier_path[i - 1].distance_to(barrier_path[i])
	check(path.size() >= 2 and barrier_path.size() > 2 and length > 8.4, "navigation mesh routes around a barrier", "%.1f m for an 8 m straight line" % length)

	await load_game(false)
	park_others(0)
	player.global_position = Vector3(3.4, 0.1, 40)
	enemy = place_enemy(0, Vector3(3.4, 0.05, -6), PI)
	enemy.alert_to(player.global_position)
	var used_cover := false
	var ducked := false
	player.global_position = Vector3(3.4, 0.1, 6)
	for i in 600:
		player.health = 100
		await frames(1)
		used_cover = used_cover or enemy._has_cover
		ducked = ducked or enemy.crouched
	check(used_cover, "moves to cover during a fight")
	check(ducked, "crouches behind cover between bursts")
	player.global_position = Vector3(-45, 0.1, 55)
	await frames(1500)
	check(enemy.state != RaiderAI.State.COMBAT, "loses track of a player who escapes", enemy.state_name())

func test_drone() -> void:
	print("\n== Recon drone and hologram ==")
	await load_game()
	var drone: ReconDrone = game.drone
	await tap("drone")
	await frames(20)
	check(drone.deployed and drone.camera.current and drone.visible, "DRONE deploys and switches to its camera")
	check(pad.groups == ["drone"] and drone.interface.is_visible_in_tree(), "drone controls and holographic interface appear")
	var start := drone.global_position
	var operator_at := player.global_position
	stick(0, Vector2(0, -1))
	await frames(60)
	touch(0, Vector2.ZERO, false)
	check(start.distance_to(drone.global_position) > 6.0 and player.global_position.distance_to(operator_at) < 0.1, "flies while the operator stays put", "%.1f m" % start.distance_to(drone.global_position))
	var height := drone.global_position.y
	touch(1, pad.centre_of("up"), true)
	await frames(40)
	touch(1, pad.centre_of("up"), false)
	check(drone.global_position.y > height + 2.0, "UP climbs", "%.1f -> %.1f m" % [height, drone.global_position.y])
	var tagged_before := 0
	for enemy in game.enemies:
		tagged_before += 1 if enemy.tagged_time > 0.0 else 0
	await tap("scan")
	await frames(90)
	var tagged := 0
	for enemy in game.enemies:
		tagged += 1 if enemy.tagged_time > 0.0 else 0
	check(tagged_before == 0 and tagged > 0, "SCAN tags raiders", "%d tagged" % tagged)
	check(drone.battery < ReconDrone.MAX_BATTERY - 2.0, "battery drains in flight", "%.1f s left" % drone.battery)
	await tap("recall")
	await frames(40)
	check(not drone.deployed and player.camera.current and player.controls_enabled, "RECALL returns to the operator")
	check(game.holo_map.is_open and game.holo_map.visible and game.holo_map._pips.size() > 1, "holographic map opens with tracked contacts", "%d pips" % game.holo_map._pips.size())
	var sweep: float = game.holo_map._sweep.rotation.y
	await frames(10)
	check(absf(game.holo_map._sweep.rotation.y - sweep) > 0.2, "the hologram is animated")
	await tap("map")
	await frames(40)
	check(not game.holo_map.visible, "HOLO MAP button closes it")

	await frames(200)
	await tap("drone")
	await frames(10)
	player.take_damage(10)
	await frames(5)
	check(not drone.deployed and player.controls_enabled, "taking fire pulls you out of the drone")
	drone.deploy()
	drone.battery = 0.05
	await frames(10)
	check(not drone.deployed, "empty battery recalls the drone")

func test_life_and_vehicle() -> void:
	print("\n== Death, respawn, coupe and mission ==")
	await load_game()
	player.take_damage(500)
	await frames(30)
	check(not player.is_alive and player.visual.is_dead, "player dies with an animation")
	await frames(280)
	check(player.is_alive and player.health == 100 and not player.visual.is_dead, "and respawns")

	game.car.global_position = player.global_position + Vector3(3.0, 0.6, 0)
	game.car.linear_velocity = Vector3.ZERO
	await frames(60)
	await tap("car")
	check(player.is_driving, "CAR enters the coupe")
	var front: Vector3 = -game.car.global_basis.z
	var from: Vector3 = game.car.global_position
	stick(0, Vector2(0, -1))
	await frames(120)
	touch(0, Vector2.ZERO, false)
	var moved: Vector3 = game.car.global_position - from
	moved.y = 0.0
	check(moved.length() > 2.0 and moved.normalized().dot(front) > 0.9, "the coupe drives nose first", "%.1f m" % moved.length())
	front = -game.car.global_basis.z
	stick(0, Vector2(0.8, -0.8))
	await frames(60)
	touch(0, Vector2.ZERO, false)
	var turned: Vector3 = -game.car.global_basis.z
	check(front.cross(turned).y < -0.05, "steering right turns right")

	await load_game()
	for enemy in game.enemies:
		enemy.take_damage(10000)
	await frames(10)
	check(hud.alive_count() == 0 and not pad.groups.has("victory") and "HOSTAGE" in hud.mission.objective(), "raiders down: the hostage is still to be freed", hud.mission.objective())
	var held: Captive = hud.mission.captive
	player.global_position = held.global_position + Vector3(1.2, 0.05, 0)
	await frames(8)
	check(pad.groups.has("rescue") or pad.extra.has("rescue"), "beside the hostage there is a button for it")
	held.release()
	await frames(8)
	check(hud.mission.done and hud.mission.stars >= 1 and pad.groups.has("victory"), "freeing them completes the mission and offers PLAY AGAIN", str(hud.mission.stars))

## Stand the player at a spot in the yard, camera and body facing +Z.
func start_at(at: Vector3, yaw := PI) -> void:
	touch(0, Vector2.ZERO, false)
	player.sprint_toggle = false
	player.parkour.cancel()
	player.parkour.cooldown = 0.0
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.look_yaw = yaw
	player.rotation.y = yaw
	player.health = 100
	player.reset_fall()
	await frames(25)

## Frames until the current move ends, returning every move name seen.
func follow(limit := 240) -> Array:
	var seen: Array = []
	for i in limit:
		await frames(1)
		var now: String = player.parkour.move
		if now != "" and not seen.has(now):
			seen.append(now)
		if (now == "" or now == "hang") and not seen.is_empty() and player.is_on_floor() == (now == ""):
			break
	return seen

func at_text() -> String:
	return str(player.global_position.snapped(Vector3.ONE * 0.01))

func test_vehicle_systems() -> void:
	print("\n== KORA GT hyperdrive, power and collision ==")
	await load_game()
	var car: UrbanCoupe = game.get("car")
	car.driver = player
	car.set_controls(1.0, 0.0, false)
	car.set_thrust_pressed(true)
	await frames(30)
	check(car.is_thruster_active(), "THRUST engages the twin ion systems")
	check(car.thruster_energy < 100.0 and car.thruster_temperature > 22.0, "thrust drains energy and heats the system")
	car.set_thrust_pressed(false)
	var boost_before: float = car.boost_energy
	car.set_boost_pressed(true)
	await frames(8)
	check(car.boost_energy < boost_before, "BOOST consumes its separate energy reserve")
	car.set_boost_pressed(false)
	var nitro_before: float = car.nitro_energy
	car.activate_nitro()
	await frames(8)
	check(car.nitro_active and car.nitro_energy < nitro_before, "NITRO engages and drains independently")
	car.nitro_active = false
	car.set_drift_pressed(true)
	await frames(2)
	check(car.drift_pressed, "DRIFT toggles the low-grip rear axle mode")
	car.set_drift_pressed(false)
	car.set_autopilot_target(car.global_position - car.global_basis.z * 80.0)
	car.toggle_autopilot()
	check(car.autopilot_enabled, "AUTOPILOT engages on a real world-space target")
	car.toggle_autopilot()

	var target: RaiderAI = game.enemies[0]
	target.process_mode = Node.PROCESS_MODE_DISABLED
	target.health = 100
	target.global_position = car.global_position + Vector3(0.0, 0.0, 2.2)
	var hp_before: int = target.health
	var condition_before: float = car.condition
	car._last_impact_time = -10.0
	car._speed_before_impact = 20.0
	car._on_body_entered(target)
	check(target.health < hp_before, "a fast car impact damages a raider")
	check(car.condition < condition_before, "a hard impact damages vehicle integrity")

func test_parkour() -> void:
	print("\n== Parkour ==")
	await load_game()

	await start_at(Vector3(-5, 0.05, 32.6))
	stick(0, Vector2(0, -0.6))
	var seen := await follow()
	touch(0, Vector2.ZERO, false)
	await frames(10)
	check(seen.has("step") and player.global_position.y > 0.35, "walking into a low block steps up onto it", "%s %s" % [seen, at_text()])

	await start_at(Vector3(0, 0.05, 33.6))
	await tap("jump")
	seen = await follow()
	await frames(20)
	check(seen.has("vault") and player.global_position.z > 35.4 and player.global_position.y < 0.3, "JUMP at a thin wall vaults over it", "%s %s" % [seen, at_text()])

	await start_at(Vector3(0, 0.05, 30.0))
	player.sprint_toggle = true
	stick(0, Vector2(0, -1))
	var vaulted := false
	for i in 90:
		await frames(1)
		vaulted = vaulted or player.parkour.move == "vault"
		if player.global_position.z > 36.5:
			break
	touch(0, Vector2.ZERO, false)
	check(vaulted and player.global_position.z > 36.0, "sprinting vaults without pressing anything", at_text())

	await start_at(Vector3(4.6, 0.05, 33.2))
	await tap("jump")
	seen = await follow()
	await frames(20)
	check(seen.has("climb") and absf(player.global_position.y - 1.4) < 0.12, "climbs a chest-high block", "%s %s" % [seen, at_text()])

	await start_at(Vector3(-5, 0.05, 38.7))
	await tap("jump")
	seen = await follow()
	await frames(20)
	check(seen.has("climb") and absf(player.global_position.y - 2.2) < 0.12, "climbs a head-high wall", "%s %s" % [seen, at_text()])

	await start_at(Vector3(-5, 0.05, 44.2))
	await tap("jump")
	seen = await follow()
	await frames(10)
	check(player.parkour.hanging(), "jumps and catches a high ledge", "%s %s" % [seen, at_text()])
	check(pad.buttons.jump.label == "CLIMB" and not player.visual.gun.visible, "hanging shows CLIMB and slings the weapon")
	var before := player.global_position
	stick(0, Vector2(-1, 0))
	await frames(40)
	touch(0, Vector2.ZERO, false)
	check(player.parkour.hanging() and absf(player.global_position.x - before.x) > 0.4, "shimmies along the ledge", "%.2f m" % (player.global_position.x - before.x))
	stick(0, Vector2(1, 0))
	await frames(400)
	touch(0, Vector2.ZERO, false)
	check(player.parkour.hanging() and player.global_position.x > -7.0 and player.global_position.x < -3.0, "cannot shimmy off the end of the ledge", at_text())
	await tap("jump")
	seen = await follow()
	await frames(20)
	check(absf(player.global_position.y - 3.0) < 0.12, "pulls up onto the roof", "%s %s" % [seen, at_text()])

	# Back edge of that roof: lower down instead of jumping.
	await start_at(Vector3(-5, 3.05, 45.5), 0.0)
	await tap("slide")
	await frames(80)
	check(player.parkour.hanging() and player.global_position.y < 1.6, "lowers from an edge into a hang", at_text())
	await tap("slide")
	await frames(60)
	check(not player.parkour.active() and player.global_position.y < 0.2 and player.health == 100, "drops safely from the hang", at_text())

	await start_at(Vector3(-5, 0.05, 44.2))
	await tap("jump")
	await follow()
	await frames(10)
	stick(0, Vector2(0, 1))
	await tap("jump")
	await frames(30)
	touch(0, Vector2.ZERO, false)
	check(player.global_position.z < 44.0, "pushing away and JUMP ejects off the wall", at_text())

	await start_at(Vector3(-5, 3.05, 46.0))
	player.sprint_toggle = true
	stick(0, Vector2(0, -1))
	for i in 120:
		await frames(1)
		if player.global_position.z > 48.7 and player.is_on_floor() and not player.parkour.active():
			touch(7, pad.centre_of("jump"), true)
			await frames(2)
			touch(7, pad.centre_of("jump"), false)
			break
	await frames(48)
	touch(0, Vector2.ZERO, false)
	await frames(60)
	check(player.global_position.z > 52.4 and player.global_position.y > 2.8, "a running jump clears the gap between roofs", at_text())

	await start_at(Vector3(-5, 3.05, 47.5), -PI / 2)
	stick(0, Vector2(0, -0.8))
	var rolled := false
	for i in 150:
		await frames(1)
		rolled = rolled or player.parkour.move == "roll"
	touch(0, Vector2.ZERO, false)
	check(rolled and player.health == 100, "rolls out of a 3 m drop unhurt", "hp %d %s" % [player.health, at_text()])

	await start_at(Vector3(0.5, 0.05, 37.0))
	player.sprint_toggle = true
	stick(0, Vector2(0, -1))
	while player.global_position.z < 39.8:
		await frames(1)
	await tap("slide")
	var low := false
	for i in 120:
		await frames(1)
		if player.parkour.move == "slide" and absf(player.global_position.z - 42.0) < 0.3:
			low = true
	touch(0, Vector2.ZERO, false)
	check(low and player.global_position.z > 42.5, "slides under the rail", at_text())

	await start_at(Vector3(5.3, 0.05, 39.0), PI)
	player.sprint_toggle = true
	stick(0, Vector2(0, -1))
	while player.global_position.z < 43.0:
		await frames(1)
	await tap("jump")
	var highest := 0.0
	var ran := false
	for i in 45:
		await frames(1)
		if player.parkour.move == "wall_run":
			ran = true
			highest = maxf(highest, player.global_position.y)
	check(ran and highest > 0.35, "runs along a wall", "%.2f m up, %s" % [highest, at_text()])
	await tap("jump")
	await frames(20)
	touch(0, Vector2.ZERO, false)
	check(not player.parkour.active() and player.global_position.x < 5.3, "jumps off the wall", at_text())

	await start_at(Vector3(-5.0, 3.05, 55.2))
	await tap("jump")
	var zipped := false
	for i in 200:
		await frames(1)
		zipped = zipped or player.parkour.move == "zip"
		if player.parkour.move == "zip" and i == 40:
			var handle: Node3D = player.visual._trolley
			check(handle != null and handle.visible and not player.visual.gun.visible, "holds a trolley handle on the zip line")
	check(zipped and player.global_position.x > 1.0 and player.global_position.y < 0.3, "rides the zip line down", at_text())
	check(not player.visual._trolley.visible, "the trolley is put away afterwards")

	await start_at(Vector3(0, 0.05, 2.0))
	var tricks: Array = []
	for i in 3:
		await start_at(Vector3(0, 0.05, 2.0))
		await tap("jump")
		tricks.append(player.parkour.trick)
		await follow()
		await frames(20)
	check(tricks[0] != tricks[1] and tricks[1] != tricks[2], "JUMP in the open does a different trick each time", str(tricks))

func test_performance() -> void:
	print("\n== Performance ==")
	await load_game()
	var mesh_nodes := game.find_children("*", "MeshInstance3D", true, false)
	var draw_surfaces := 0
	var drawable_meshes := 0
	for node in mesh_nodes:
		var instance := node as MeshInstance3D
		# Skinned characters are counted on their own below; this is the scenery.
		if instance != null and instance.visible and instance.mesh != null and instance.skin == null:
			drawable_meshes += 1
			draw_surfaces += instance.mesh.get_surface_count()
	check(draw_surfaces < 250, "renderable scenery draw surfaces are batched", "%d draw surfaces across %d drawable meshes (%d mesh-holder nodes)" % [draw_surfaces, drawable_meshes, mesh_nodes.size()])
	var heaviest := 0
	for fighter in [player] + game.enemies:
		var surfaces := 0
		for part: MeshInstance3D in fighter.visual.model.find_children("Body", "MeshInstance3D", true, false) + fighter.visual.model.find_children("Face", "MeshInstance3D", true, false):
			surfaces += part.mesh.get_surface_count()
		heaviest = maxi(heaviest, surfaces)
	check(heaviest <= 26, "a character costs a limited number of draw calls", "%d surfaces at most" % heaviest)
	var sun: DirectionalLight3D = game.find_children("Late_Afternoon_Sun", "DirectionalLight3D", true, false)[0]
	var before := Quality.low
	await tap("gfx")
	check(Quality.low != before and sun.shadow_enabled == not Quality.low, "the GFX button switches graphics")
	await tap("gfx")
	check(Quality.low == before, "and switches back")

## Face to face with one raider who does nothing unless told.
func duel(index := 0, gap := 1.3) -> RaiderAI:
	await load_game()
	park_others(index)
	var enemy := dummy(index, Vector3(0, 0.05, 2.0 - gap))
	enemy.style = "brawler"
	enemy._apply_style()
	# Tests of holds must not depend on luck.
	enemy.fighter.grab_defence = 0.0
	enemy.fighter.escape_rate = 0.0
	player.global_position = Vector3(0, 0.05, 2.0)
	player.look_yaw = 0.0
	player.rotation.y = 0.0
	enemy.rotation.y = PI
	await frames(10)
	return enemy

## A dummy's body only moves when its actions are stepped.
func step_dummy(enemy: RaiderAI, count: int) -> void:
	for i in count:
		enemy.fighter.tick(1.0 / 60.0)
		if enemy.fighter.busy():
			enemy.fighter.update(1.0 / 60.0)
		await frames(1)

## Steps both sides of a fight and waits.
func fight_frames(enemy: RaiderAI, count: int) -> void:
	await step_dummy(enemy, count)

func foot_gap(victim: RaiderAI) -> float:
	var foot: Vector3 = await drawn(player, "RightToeBase")
	return Vector2(foot.x - victim.global_position.x, foot.z - victim.global_position.z).length()

func test_martial() -> void:
	print("\n== Martial arts ==")
	var enemy := await duel()
	check(pad.groups.has("brawl") and pad.is_shown("kick") and pad.is_shown("clinch") and pad.is_shown("style"), "KICK, CLINCH and STYLE appear in a brawl")
	await tap("kick")
	var first := player.fighter.move_name
	await fight_frames(enemy, 45)
	check(first == "front_kick" and enemy.health == 100 - 13, "tapping KICK lands a front kick", "%s hp %d" % [first, enemy.health])
	enemy = await duel()
	var seen: Array = []
	for i in 3:
		await tap("style")
		seen.append(player.fighter.style)
	check(seen == ["karate", "taekwondo", "boxing"], "STYLE cycles boxing, karate and taekwondo", str(seen))
	var thai := ["muaythai", "knee", "elbow", "teep", "low_kick", "flying_knee"]
	check(thai.all(func(m): return not Fighter.MOVES.has(m) and not Fighter.STYLES.has(m) and not RaiderAI.BOSS_ARTS.has(m)), "no Muay Thai move or style is left")
	for clip: String in ["Melee_Knee", "K_Low", "K_Teep", "K_FlyKnee", "E_Elbow", "G_Clinch_Knee"]:
		check(not CharacterVisual.POSES.has(clip) and not player.visual._player.has_animation("parkour/" + clip), "the %s clip is gone" % clip)

	for name: String in ["front_kick", "side_kick", "round_kick", "axe_kick", "spin_kick"]:
		enemy = await duel(0, 1.4)
		player.fighter._attack(name, Vector3.ZERO)
		var gap := 9.0
		var move: Dictionary = Fighter.MOVES[name]
		for i in int(move.time * 60.0 * 0.62):
			await fight_frames(enemy, 1)
			gap = minf(gap, await foot_gap(enemy))
		check(enemy.health == 100 - int(move.damage), "%s lands" % name, "hp %d" % enemy.health)
		check(gap < 0.55, "%s: the foot reaches the body" % name, "%.2f m from its centre" % gap)

	for style: Array in [["karate", "flying_kick"], ["boxing", "flying_kick"]]:
		enemy = await duel(0, 3.8)
		player.fighter.style = style[0]
		player.fighter.kick(Vector3.ZERO, false, true)
		var named := player.fighter.move_name
		await fight_frames(enemy, 60)
		check(named == style[1] and enemy.health < 100, "a running KICK is a %s" % style[1].replace("_", " "), "%s hp %d" % [named, enemy.health])

	enemy = await duel()
	block(Vector3(0, 1.0, enemy.global_position.z - 1.2), Vector3(3, 2, 0.4))
	await frames(2)
	player.fighter._attack("side_kick", Vector3.ZERO)
	await fight_frames(enemy, 45)
	check(enemy.health <= 100 - 20 - 12, "a side kick into a wall hurts twice", "hp %d" % enemy.health)

	enemy = await duel(0, 3.0)
	player.look_yaw = 0.0
	var grab := get_first_node_in_group("grab")
	var crate: RigidBody3D = grab._prop(Vector3.ONE * 0.4, player.global_position + Vector3(0, 0.25, -0.9), 6.0, Color.BROWN)
	await frames(20)
	enemy.process_mode = Node.PROCESS_MODE_INHERIT
	player.fighter._attack("front_kick", Vector3.ZERO)
	await fight_frames(enemy, 60)
	check(enemy.health < 100, "a kicked crate flies into a raider", "hp %d, crate %.1f m on" % [enemy.health, 2.0 - crate.global_position.z])

	print("\n== Grappling ==")
	enemy = await duel()
	await tap("clinch")
	await fight_frames(enemy, 15)
	check(player.fighter.state == "clinch" and enemy.fighter.state == "clinched", "CLINCH takes hold", "%s / %s" % [player.fighter.state, enemy.fighter.state])
	var apart := player.global_position.distance_to(enemy.global_position)
	check(apart > 0.55 and apart < 1.0, "the two stand chest to chest", "%.2f m" % apart)
	check(pad.buttons.clinch.label == "THROW", "the button now says THROW")
	await tap("melee")
	await fight_frames(enemy, 40)
	check(enemy.health == 100 - 14, "a knee from the clinch", "hp %d" % enemy.health)
	await tap("clinch")
	await fight_frames(enemy, 30)
	check(enemy.fighter.state == "down" and enemy.health <= 100 - 14 - 22, "CLINCH again throws them down", "%s hp %d" % [enemy.fighter.state, enemy.health])
	await fight_frames(enemy, 30)
	check(player.fighter.state == "" and player.fighter.partner == null and enemy.fighter.partner == null, "the hold is let go after a throw")

	await fight_frames(enemy, 20)
	check(pad.groups.has("brawl") and pad.buttons.clinch.label == "MOUNT", "MOUNT is offered over a floored raider", pad.buttons.clinch.label)
	player.global_position = enemy.global_position + Vector3(0, 0, 1.2)
	await tap("clinch")
	await fight_frames(enemy, 30)
	check(player.fighter.state == "mount" and enemy.fighter.state == "mounted", "CLINCH drops astride them", "%s / %s" % [player.fighter.state, enemy.fighter.state])
	var head: Vector3 = await drawn(enemy, "Head")
	var hips: Vector3 = await drawn(player, "Hips")
	var under: Vector3 = await drawn(enemy, "Hips")
	check(head.y < 0.6 and hips.y < 0.75 and hips.distance_to(under) < 0.6, "one lies flat, the other sits on them",
		"head %.2f, hips %.2f, %.2f apart" % [head.y, hips.y, hips.distance_to(under)])
	var before := enemy.health
	await tap("melee")
	await fight_frames(enemy, 35)
	check(enemy.health == before - 11, "a punch from the mount", "%d -> %d" % [before, enemy.health])
	await tap("clinch")
	await fight_frames(enemy, 70)
	check(player.fighter.state == "" and enemy.fighter.state == "", "GET UP ends it and both stand", "%s / %s" % [player.fighter.state, enemy.fighter.state])

	enemy = await duel()
	enemy.fighter.escape_rate = 0.65
	player.fighter.grapple()
	await fight_frames(enemy, 110)
	check(enemy.fighter.partner == null and player.fighter.partner == null, "a strong fighter breaks the clinch unaided", enemy.fighter.state)

	enemy = await duel()
	enemy.fighter.grapple()
	await fight_frames(enemy, 12)
	check(player.fighter.state == "clinched", "a raider can clinch the operator", player.fighter.state)
	for i in 5:
		await tap("melee")
	await fight_frames(enemy, 4)
	check(player.fighter.partner == null and enemy.fighter.partner == null, "tapping breaks free", player.fighter.state)

	enemy = await duel()
	enemy.fighter.block(true, false)
	enemy.fighter.grab_defence = 0.0
	check(player.fighter.grapple() == "clinch", "a clinch goes through a block")
	enemy.health = 0
	enemy._die()
	await frames(5)
	check(player.fighter.partner == null and player.fighter.state == "", "the hold ends if they die in it", player.fighter.state)

	print("\n== Disarm ==")
	enemy = await duel()
	enemy.process_mode = Node.PROCESS_MODE_INHERIT
	await frames(3)
	check(pad.is_shown("disarm"), "DISARM appears beside an armed raider")
	await tap("disarm")
	await fight_frames(enemy, 45)
	check(enemy.disarmed and not enemy.visual.gun.visible, "the rifle is torn away")
	await frames(3)
	check(not pad.is_shown("disarm"), "DISARM goes once they are unarmed")
	enemy = await duel(3)
	check(not enemy.fighter.armed.call(), "the warlord cannot be disarmed while ready")
	enemy.fighter._broken(1.0)
	check(enemy.fighter.armed.call(), "he can while his guard is broken")

	print("\n== The warlord ==")
	await load_game()
	park_others(3)
	var boss := place_enemy(3, Vector3(0, 0.05, -2.0), PI)
	boss.process_mode = Node.PROCESS_MODE_INHERIT
	player.global_position = Vector3(0, 0.05, 2.2)
	player.look_yaw = 0.0
	player.max_health = 100000
	player.health = 100000
	boss.alert_to(player.global_position)
	var moves := {}
	var arts := {}
	var holds := {}
	var first_blow := -1
	for i in 2400:
		await frames(1)
		arts[boss.fighter.style] = true
		if boss.fighter.state == "attack":
			moves[boss.fighter.move_name] = true
		if boss.fighter.state in ["clinch", "mount", "throw"]:
			holds[boss.fighter.state] = true
		if first_blow < 0 and player.health < player.max_health:
			first_blow = i
	var lost := player.max_health - player.health
	check(moves.has("flying_kick"), "he leaps in from range", str(moves.keys()))
	check(arts.size() >= 3, "he switches between arts", str(arts.keys()))
	check(moves.keys().filter(func(m): return m.ends_with("kick") or m in []).size() >= 3, "he uses several kicks")
	check(not holds.is_empty(), "he takes the fight to a hold", str(holds.keys()))
	check(lost >= 200, "standing still against him is fatal", "%d damage in 40 s, first at %.1f s" % [lost, first_blow / 60.0])

	await load_game()
	park_others(3)
	boss = place_enemy(3, Vector3(0, 0.05, 0.8), PI)
	boss.process_mode = Node.PROCESS_MODE_INHERIT
	player.global_position = Vector3(0, 0.05, 2.2)
	player.look_yaw = 0.0
	player.max_health = 100000
	player.health = 100000
	boss.alert_to(player.global_position)
	boss._leap_wait = 60.0
	holds = {}
	# The BLOCK button only appears once the HUD has seen him.
	await frames(2)
	touch(4, pad.centre_of("block"), true)
	check(player.fighter.state == "block" or pad.buttons.block.down == 1, "the guard is up")
	for i in 900:
		await frames(1)
		if boss.fighter.state in ["clinch", "throw"]:
			holds[boss.fighter.state] = true
		if holds.has("throw"):
			break
	touch(4, pad.centre_of("block"), false)
	check(holds.has("clinch") and holds.has("throw"), "a guard held against him gets clinched and thrown", str(holds.keys()))

	await load_game()
	park_others(3)
	boss = place_enemy(3, Vector3(0, 0.05, 9.0), PI)
	boss.process_mode = Node.PROCESS_MODE_INHERIT
	boss.rotation.y = PI
	player.global_position = Vector3(0, 0.05, 15.0)
	block(Vector3(0, 0.5, 10.0), Vector3(14, 1.0, 0.4))
	await frames(3)
	boss.alert_to(player.global_position)
	var vaulted := false
	for i in 420:
		await frames(1)
		vaulted = vaulted or not boss._vault.is_empty()
		if boss.global_position.z > 11.0:
			break
	check(vaulted and boss.global_position.z > 10.5, "he vaults a wall to get at you", "z %.1f vaulted %s" % [boss.global_position.z, vaulted])

## Turns the camera until the crosshair lies on a point.
func aim_at(point: Vector3) -> void:
	var camera := player.camera
	for i in 14:
		var centre := camera.get_viewport().get_visible_rect().size * 0.5
		var from := camera.project_ray_origin(centre)
		var have := camera.project_ray_normal(centre)
		var want := (point - from).normalized()
		player.look_yaw += wrapf(atan2(-want.x, -want.z) - atan2(-have.x, -have.z), -PI, PI)
		player.look_pitch += asin(want.y) - asin(have.y)
		await frames(3)

func bone_spot(who: RaiderAI, bone: String) -> Vector3:
	var skeleton := who.visual.skeleton
	return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin

## A raider standing 8 m ahead of the operator, with every hit recorded.
func range_setup(hits: Array) -> RaiderAI:
	await load_game()
	park_others(0)
	player.global_position = Vector3(0, 0.1, 36)
	var enemy := dummy(0, Vector3(0, 0.05, 28))
	player.hit_confirmed.connect(func(region: String, amount: int, killed: bool, _t: Node3D, _p: Vector3): hits.append([region, amount, killed]))
	await frames(20)
	return enemy

func head_of(enemy: RaiderAI) -> Vector3:
	return bone_spot(enemy, "Head").lerp(bone_spot(enemy, "HeadTop_End"), 0.5)

## Presses where a real touch lands: before the frame's game logic, not between
## it and the camera's own update.
func shoot_once() -> void:
	await physics_frame
	await tap("fire")
	await frames(30)

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

## A raider's body is removed a while after death; nothing may still hold it.
func test_removed_body() -> void:
	print("\n== After a body is cleared away ==")
	var enemy := await duel()
	var second := dummy(1, Vector3(0.9, 0.05, 1.2))
	enemy.take_damage(999, player.global_position)
	enemy.free()
	await frames(10)
	check(player.fighter.nearest(4.5) == second.fighter and player.in_brawl(), "close combat still finds the next raider")
	check(player.fighter.floored() == null and pad.groups.has("brawl"), "the combat buttons stay")

func test_floored_target() -> void:
	print("\n== Shooting a raider on the ground ==")
	for bone: String in ["Head", "Spine2", "LeftLeg"]:
		var hits: Array = []
		var enemy := await range_setup(hits)
		enemy.set_physics_process(true)
		enemy.process_mode = Node.PROCESS_MODE_INHERIT
		var standing_head := head_of(enemy)
		# Face him so that he falls away, and flatten him for long enough.
		enemy.fighter.knockdown(player.global_position, 160.0)
		await frames(50)
		var spot: Vector3 = enemy.visual.joint(bone)
		if bone == "LeftLeg":
			spot = enemy.visual.joint("LeftUpLeg").lerp(enemy.visual.joint("LeftLeg"), 0.6)
		if bone == "Head":
			# Where he is drawn, ragdoll and all.
			spot = enemy.visual.joint("Head").lerp(enemy.visual.joint("HeadTop_End"), 0.5)
		check(spot.y < 0.7 and enemy.fighter.state == "down", "he lies on the ground", "%s at %.2f m" % [bone, spot.y])
		# Straight down on to it, past the upright capsule's reach.
		var bullet := Projectile.fire(game, spot + Vector3(0, 2.5, 0.01), Vector3(0, -1, 0), 75.0, 34, Projectile.WORLD | Projectile.ENEMY, player, Color.WHITE)
		bullet.head_damage = 68
		bullet.wounded.connect(func(_t, region, amount, killed, _p): hits.append([region, amount, killed]))
		await frames(15)
		var wanted := "head" if bone == "Head" else "body"
		check(hits.size() == 1 and hits[0][0] == wanted, "a shot on the fallen %s counts" % {"Head": "head", "Spine2": "chest", "LeftLeg": "leg"}[bone], str(hits))
		if bone == "Head":
			var before := enemy.health
			Projectile.fire(game, standing_head + Vector3(0, 0, 4), Vector3(0, 0, -1), 75.0, 34, Projectile.WORLD | Projectile.ENEMY, player, Color.WHITE)
			await frames(15)
			check(enemy.health == before, "the air where his head was is just air", "hp %d" % enemy.health)

	var hits: Array = []
	var enemy := await range_setup(hits)
	enemy.process_mode = Node.PROCESS_MODE_INHERIT
	enemy.set_physics_process(true)
	enemy.fighter.knockdown(player.global_position, 160.0)
	await frames(50)
	await aim_at(enemy.visual.joint("Spine2"))
	await shoot_once()
	check(enemy.health < 100 and hits.size() == 1, "the FIRE button hits a fallen raider under the crosshair", "hp %d %s" % [enemy.health, str(hits)])

func test_gunplay() -> void:
	print("\n== Gunplay ==")
	var hits: Array = []
	var enemy := await range_setup(hits)
	await aim_at(bone_spot(enemy, "Spine1"))
	var ammo := player.ammo
	touch(0, pad.centre_of("fire"), true)
	await frames(1)
	check(player.ammo == ammo - 1, "FIRE shoots on the touch itself", "%d -> %d after one frame" % [ammo, player.ammo])
	touch(0, pad.centre_of("fire"), false)
	await frames(30)
	check(enemy.health == 100 - 34, "body hit takes body damage from the real HP", "hp %d" % enemy.health)
	check(hits == [["body", 34, false]], "one shot reports one body hit", str(hits))
	check(enemy.hurt_time > 0.0, "the health bar is raised for the raider who was hit")
	check(hud.hit_region == "body" and hud.hit_amount == 34, "the marker shows a body hit")

	hits = []
	enemy = await range_setup(hits)
	await aim_at(head_of(enemy))
	await shoot_once()
	check(enemy.health == 100 - 68 and hits == [["head", 68, false]], "a head shot takes head damage", "hp %d %s" % [enemy.health, str(hits)])
	check(hud.hit_region == "head", "the marker says headshot")

	hits = []
	enemy = await range_setup(hits)
	await aim_at(enemy.global_position + Vector3(1.6, 1.2, 0))
	await shoot_once()
	check(enemy.health == 100 and hits.is_empty(), "a miss hurts nothing and shows nothing", "hp %d" % enemy.health)

	# Just beside the head is inside the collision capsule but not the head.
	var beside := head_of(enemy) + Vector3(0.27, 0.02, 0)
	var bullet := Projectile.fire(game, beside + Vector3(0, 0, 5), Vector3(0, 0, -1), 75.0, 34, Projectile.WORLD | Projectile.ENEMY, player, Color.WHITE)
	bullet.head_damage = 68
	await frames(20)
	check(enemy.health == 100, "a round past the ear is not a head shot, or a hit", "hp %d" % enemy.health)
	# The shoulder is high on the capsule and is not the head.
	var shoulder := bone_spot(enemy, "LeftArm").lerp(bone_spot(enemy, "LeftForeArm"), 0.15)
	bullet = Projectile.fire(game, shoulder + Vector3(0, 0, 5), Vector3(0, 0, -1), 75.0, 34, Projectile.WORLD | Projectile.ENEMY, player, Color.WHITE)
	bullet.head_damage = 68
	await frames(20)
	check(enemy.health == 100 - 34, "a shoulder hit counts as body", "hp %d" % enemy.health)

	hits = []
	enemy = await range_setup(hits)
	await aim_at(bone_spot(enemy, "Spine1"))
	block(Vector3(0, 1.5, 32), Vector3(8, 3, 0.4))
	await frames(5)
	await shoot_once()
	check(enemy.health == 100 and hits.is_empty(), "a wall blocks the shot", "hp %d" % enemy.health)

	hits = []
	enemy = await range_setup(hits)
	await aim_at(bone_spot(enemy, "Spine1"))
	touch(0, pad.centre_of("fire"), true)
	await frames(90)
	touch(0, pad.centre_of("fire"), false)
	await frames(30)
	var kills := hits.filter(func(h): return h[2])
	check(enemy.health == 0 and enemy.state == RaiderAI.State.DEAD and kills.size() == 1, "holding FIRE kills, and the death is reported once", str(hits))
	var total := 0
	for h in hits:
		total += h[1]
	check(total == 100, "damage reported adds up to exactly the health lost", "%d" % total)
	var reported := hits.size()
	check(enemy.take_damage(50, player.global_position) == 0, "a dead raider takes no more damage")
	await shoot_once()
	check(hits.size() == reported, "no hit feedback after death")

	enemy = await range_setup([])
	player.ammo = 0
	var said: Array = []
	player.dry_fired.connect(func(has_reserve: bool): said.append(has_reserve))
	var shots := player.shots_fired
	touch(0, pad.centre_of("fire"), true)
	await frames(10)
	check(player.shots_fired == shots and bullets().is_empty(), "an empty magazine does not fire")
	check(said == [true] and hud._toast.begins_with("MAGAZINE EMPTY") and player.is_reloading(), "it clicks, says so once and reloads", "%s '%s'" % [str(said), hud._toast])
	await frames(40)
	check(player.shots_fired == shots, "no shot while reloading")
	await frames(90)
	check(player.shots_fired > shots, "an automatic weapon carries on once reloaded")
	touch(0, pad.centre_of("fire"), false)
	await frames(30)
	ammo = player.ammo
	var reserve := player.reserve_ammo
	await tap("reload")
	await tap("fire")
	check(player.ammo == ammo, "FIRE does nothing during a reload")
	await frames(110)
	check(player.ammo == 30 and player.reserve_ammo == reserve - (30 - ammo), "a reload moves rounds from the reserve", "%d / %d" % [player.ammo, player.reserve_ammo])
	player.ammo = 0
	player.reserve_ammo = 0
	said.clear()
	await shoot_once()
	check(said == [false] and hud._toast == "OUT OF AMMO" and not player.is_reloading(), "with no reserve it says OUT OF AMMO", hud._toast)
	check(hud.ammo_text().begins_with("EMPTY"), "the ammo counter reads EMPTY", hud.ammo_text())

	enemy = await range_setup([])
	player.weapon = player.weapon.duplicate()
	player.weapon.automatic = false
	shots = player.shots_fired
	touch(0, pad.centre_of("fire"), true)
	await frames(60)
	touch(0, pad.centre_of("fire"), false)
	await frames(10)
	check(player.shots_fired == shots + 1, "a single-shot weapon fires once however long it is held", "%d" % (player.shots_fired - shots))
	await shoot_once()
	check(player.shots_fired == shots + 2, "and again on the next press")

	enemy = await range_setup([])
	shots = player.shots_fired
	key(KEY_ENTER, true)
	await frames(1)
	check(player.shots_fired == shots + 1, "the keyboard FIRE key shoots at once")
	await frames(40)
	check(player.shots_fired > shots + 3, "holding the key repeats", "%d" % (player.shots_fired - shots))
	key(KEY_ENTER, false)
	await frames(2)
	shots = player.shots_fired
	await frames(30)
	check(player.shots_fired == shots, "releasing the key stops it")

func test_melee() -> void:
	print("\n== Hand to hand ==")
	var enemy := await duel()
	enemy.state = RaiderAI.State.COMBAT
	check(pad.groups.has("brawl"), "BLOCK appears when a raider is close")
	var names: Array = []
	for i in 3:
		await tap("melee")
		names.append(player.fighter.move_name)
		await step_dummy(enemy, 30)
	check(names == ["jab", "cross", "hook"], "taps chain jab, cross, hook", str(names))
	check(enemy.health == 100 - 8 - 11 - 15, "each blow lands its damage", str(enemy.health))

	enemy = await duel()
	enemy.state = RaiderAI.State.COMBAT
	touch(3, pad.centre_of("melee"), true)
	await frames(30)
	touch(3, pad.centre_of("melee"), false)
	await frames(2)
	var heavy := player.fighter.move_name
	await step_dummy(enemy, 60)
	check(heavy == "hook" and enemy.health == 100 - 15, "holding MELEE throws one heavy blow", "%s hp %d" % [heavy, enemy.health])

	enemy = await duel()
	enemy.state = RaiderAI.State.COMBAT
	enemy.fighter.block(true, false)
	await tap("melee")
	await frames(30)
	check(enemy.health == 100 and enemy.fighter.guard < 100.0, "a raider's block stops a jab", "guard %.0f" % enemy.fighter.guard)
	enemy.fighter.guard = 5.0
	await frames(30)
	await tap("melee")
	await frames(20)
	check(enemy.fighter.vulnerable(), "a worn guard breaks", enemy.fighter.state)

	enemy = await duel()
	enemy.fighter.telegraphed("cross")
	await step_dummy(enemy, 9)
	touch(4, pad.centre_of("block"), true)
	await step_dummy(enemy, 25)
	touch(4, pad.centre_of("block"), false)
	check(player.health == 100 and enemy.fighter.vulnerable() and player.fighter.counter_time > 0.0, "a timed BLOCK parries", "%d %s" % [player.health, enemy.fighter.state])
	enemy.state = RaiderAI.State.COMBAT
	await tap("melee")
	await step_dummy(enemy, 40)
	check(enemy.health == 0, "a blow on a parried raider is a takedown", str(enemy.health))

	enemy = await duel()
	touch(4, pad.centre_of("block"), true)
	await frames(30)
	enemy.fighter.telegraphed("cross")
	await step_dummy(enemy, 40)
	touch(4, pad.centre_of("block"), false)
	check(player.health == 100 and player.fighter.guard < 100.0 and not enemy.fighter.vulnerable(), "a held BLOCK only blocks", "guard %.0f" % player.fighter.guard)

	enemy = await duel()
	enemy.fighter.telegraphed("cross")
	await step_dummy(enemy, 14)
	await tap("slide")
	await step_dummy(enemy, 30)
	check(player.health == 100 and player.global_position.z > 2.8, "DODGE slips the blow", "hp %d z %.1f" % [player.health, player.global_position.z])

	enemy = await duel()
	enemy.fighter.telegraphed("uppercut")
	await step_dummy(enemy, 75)
	check(player.health == 100 - 24 and player.fighter.state == "down", "an uppercut knocks you down", "%d %s" % [player.health, player.fighter.state])
	await frames(120)
	check(player.fighter.state == "", "and you get back up")

	enemy = await duel()
	enemy.rotation.y = 0.0
	await frames(2)
	await tap("melee")
	await frames(10)
	check(enemy.health == 0, "an unaware raider can be taken down from behind", str(enemy.health))

	# The raiders fight back on their own.
	await load_game(false)
	park_others(0)
	var raider := place_enemy(0, Vector3(0, 0.05, 0.6), PI)
	player.global_position = Vector3(0, 0.05, 2.0)
	raider.alert_to(player.global_position)
	var attacks := {}
	for i in 420:
		await frames(1)
		if raider.fighter.state == "attack":
			attacks[raider.fighter.serial] = raider.fighter.move_name
		player.health = 100
	check(attacks.size() >= 2, "a close raider attacks with strikes", str(attacks.values()))

func simulating(who: Node3D) -> int:
	if not who.visual.ragdoll.active:
		return 0
	return who.visual.ragdoll.bones.values().filter(func(b): return b.is_simulating_physics()).size()

func bone_at(who: Node3D, bone: String) -> Vector3:
	var skeleton: Skeleton3D = who.visual.skeleton
	return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin

## Where a bone is drawn. Outside this signal the skeleton reports the
## animation's pose, not the ragdoll's.
func drawn(who: Node3D, bone: String) -> Vector3:
	var seen := [Vector3.ZERO]
	who.visual.skeleton.skeleton_updated.connect(func(): seen[0] = bone_at(who, bone), CONNECT_ONE_SHOT)
	await frames(2)
	return seen[0]

## Steps a dummy, reporting what its bones did on the way. Bone positions are
## read as the skeleton is drawn, after the ragdoll has posed it.
func watch(enemy: RaiderAI, count: int) -> Dictionary:
	var seen := {"bodies": 0, "low": INF, "step": 0.0, "up": "", "pose": {}}
	var skeleton: Skeleton3D = enemy.visual.skeleton
	var read := func():
		for bone: String in ["Hips", "Head", "LeftHand", "RightFoot"]:
			var at := bone_at(enemy, bone)
			if seen.pose.has(bone):
				seen.step = maxf(seen.step, at.distance_to(seen.pose[bone]))
			seen.pose[bone] = at
			if bone == "Hips":
				seen.low = minf(seen.low, at.y - enemy.global_position.y)
	skeleton.skeleton_updated.connect(read)
	for i in count:
		await step_dummy(enemy, 1)
		seen.bodies = maxi(seen.bodies, simulating(enemy))
		if enemy.visual.posing.begins_with("GetUp"):
			seen.up = enemy.visual.posing
	skeleton.skeleton_updated.disconnect(read)
	return seen

func test_ragdoll() -> void:
	print("\n== Ragdoll physics ==")
	var enemy := await duel()
	enemy.state = RaiderAI.State.COMBAT
	var start := enemy.global_position
	enemy.fighter.knockdown(player.global_position, 130.0)
	var seen := await watch(enemy, 300)
	check(seen.bodies == 14, "a knockdown simulates the physical skeleton", "%d bodies" % seen.bodies)
	check(seen.low < 0.35, "the body falls to the ground", "hips %.2f m" % seen.low)
	check(enemy.global_position.z < start.z - 0.4, "it is thrown away from the blow", str(enemy.global_position - start))
	check(seen.up == "GetUp_Back" and enemy.fighter.state == "" and not enemy.visual.ragdoll.active, "it gets up off its back", seen.up)
	check(seen.step < 0.3, "without snapping or teleporting", "%.2f m in a frame" % seen.step)

	enemy = await duel()
	enemy.state = RaiderAI.State.COMBAT
	enemy.fighter.knockdown(enemy.global_position + Vector3(0, 0, -2), 140.0)
	seen = await watch(enemy, 300)
	check(seen.up == "GetUp_Front", "a shove from behind gets up off its front", seen.up)

	enemy = await duel()
	enemy.state = RaiderAI.State.COMBAT
	player.fighter._attack("hook", Vector3.ZERO)
	seen = await watch(enemy, 80)
	check(seen.bodies > 0 and seen.low > 0.5, "a heavy blow whips the torso without flooring", "hips %.2f" % seen.low)
	check(seen.step < 0.25, "and the torso is not flung", "%.2f m in a frame" % seen.step)

	enemy = await duel()
	enemy.take_damage(500, player.global_position, enemy.global_position + Vector3.UP * 1.2)
	await frames(420)
	var hips := await drawn(enemy, "Hips")
	check(not enemy.visual.ragdoll.active and hips.y - enemy.global_position.y < 0.35, "a dead body collapses and stays down", "hips %.2f m" % (hips.y - enemy.global_position.y))
	var rest := await drawn(enemy, "Head")
	await frames(30)
	check((await drawn(enemy, "Head")).distance_to(rest) < 0.01, "and lies still, its physics off")

	await load_game()
	await start_at(Vector3(0, 0.05, 2.0))
	player.take_damage(500, player.global_position + Vector3(0, 0, 3), player.global_position + Vector3.UP * 1.2)
	await frames(20)
	check(simulating(player) == 14, "the player's death is physical too")
	await frames(300)
	hips = await drawn(player, "Hips")
	check(player.is_alive and not player.visual.ragdoll.active and player.visual.gun.visible and hips.y - player.global_position.y > 0.8, "and respawning stands them up again")

	# A real collision, not a call to the handler.
	await load_game()
	park_others(0)
	var car: UrbanCoupe = game.get("car")
	enemy = dummy(0, Vector3(0, 0.05, 6.0))
	await start_at(Vector3(6, 0.05, 2.0))
	car.global_transform = Transform3D(Basis(), Vector3(0, 0.6, 14.0))
	enemy.health = 500
	var struck := false
	for i in 90:
		if not struck:
			car.linear_velocity = Vector3(0, car.linear_velocity.y, -12.0)
		await frames(1)
		struck = struck or enemy.health < 500
		if struck and simulating(enemy) > 0:
			break
	check(struck and simulating(enemy) == 14, "driving into a raider knocks them into physics", "hp %d" % enemy.health)

	await load_game()
	park_others(0)
	enemy = dummy(0, Vector3(0, 0.05, 6.0))
	await start_at(Vector3(6, 0.05, 2.0))
	await frames(30)
	var tool: Node = root.get_node("Grab")
	var heavy: RigidBody3D = null
	for prop: RigidBody3D in tool.props:
		if heavy == null or prop.mass > heavy.mass:
			heavy = prop
	heavy.global_position = enemy.chest_position() + Vector3(0, 0, -2.0)
	heavy.linear_velocity = Vector3(0, 1.0, 20.0)
	var thrown := false
	for i in 60:
		await frames(1)
		thrown = thrown or simulating(enemy) == 14
	check(thrown, "a heavy thrown prop does the same", "%.0f kg" % heavy.mass)

func block(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Projectile.WORLD
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	body.add_child(collider)
	game.add_child(body)
	body.global_position = at

## Distance from the left palm to the carbine's handguard.
func palm_gap(who: Node3D) -> float:
	var palm := await drawn(who, "LeftHandMiddle1")
	var gun: Transform3D = who.visual.gun.global_transform
	return palm.distance_to(Geometry3D.get_closest_point_to_segment(palm, gun * Vector3(0, 0.03, 0.17), gun * Vector3(0, 0.03, 0.27)))

func test_ik() -> void:
	print("\n== Inverse kinematics ==")
	await load_game()
	park_others(0)
	var enemy := dummy(0, Vector3(0, 0.05, -2))
	await start_at(Vector3(5, 0.05, 2.0))
	enemy.visual.set_locomotion("idle", 0.0)
	await frames(40)
	var gap := await palm_gap(enemy)
	check(gap < 0.02, "the free hand holds the carbine", "%.3f m" % gap)

	# A slab under the right foot only: the left hangs over the edge.
	block(Vector3(-0.3, 0.14, -2), Vector3(0.64, 0.28, 0.9))
	enemy.global_position = Vector3(0, 0.29, -2)
	await frames(60)
	var left := await drawn(enemy, "LeftFoot")
	var right := await drawn(enemy, "RightFoot")
	check(right.y - left.y > 0.2, "each foot finds its own ground", "left %.2f right %.2f" % [left.y, right.y])
	var lowered := await drawn(enemy, "Hips")
	enemy.visual.ik.enabled = false
	await frames(30)
	var plain := await drawn(enemy, "Hips")
	check(plain.y - lowered.y > 0.2, "and the hips come down to reach", "%.2f m" % (plain.y - lowered.y))
	enemy.visual.ik.enabled = true

	enemy.visual.ragdoll.start([])
	await frames(20)
	check(enemy.visual.ik.feet == 0.0 and enemy.visual.ik.hand == 0.0, "physics takes over from IK")

	# Hands on the real ledge, hanging and shimmying.
	await load_game()
	park_others(9)
	await start_at(Vector3(-5, 0.05, 44.2))
	await tap("jump")
	await frames(90)
	await check_grip("both palms rest on the lip of the ledge")
	stick(0, Vector2(-1, 0))
	await frames(75)
	touch(0, Vector2.ZERO, false)
	await frames(30)
	await check_grip("and are still on it after shimmying")

	enemy = await duel()
	touch(7, pad.centre_of("block"), true)
	await frames(30)
	var head := await drawn(player, "Head")
	var left_hand := await drawn(player, "LeftHandMiddle1")
	var right_hand := await drawn(player, "RightHandMiddle1")
	check(left_hand.distance_to(head) < 0.4 and right_hand.distance_to(head) < 0.4, "blocking holds the hands up before the face", "%.2f %.2f" % [left_hand.distance_to(head), right_hand.distance_to(head)])
	touch(7, pad.centre_of("block"), false)

	enemy = await duel()
	enemy.health = 500
	var closest := [9.0]
	var skeleton: Skeleton3D = player.visual.skeleton
	var read := func():
		var target := enemy.visual.ik.bone_point("Head")
		for bone: String in ["LeftHandMiddle1", "RightHandMiddle1"]:
			closest[0] = minf(closest[0], bone_at(player, bone).distance_to(target))
	skeleton.skeleton_updated.connect(read)
	player.fighter._attack("cross", Vector3.ZERO)
	await step_dummy(enemy, 40)
	skeleton.skeleton_updated.disconnect(read)
	check(closest[0] > 0.08 and closest[0] < 0.22, "a punch reaches the head and stops on it", "%.2f m from its centre" % closest[0])

## Both palms against the top of the ledge the player hangs from.
func check_grip(what: String) -> void:
	var climbing := player.parkour
	var face: Vector3 = climbing._origin + climbing._into * Parkour.HANG_REACH
	var worst := 0.0
	for bone: String in ["LeftHandMiddle1", "RightHandMiddle1"]:
		var palm := await drawn(player, bone)
		worst = maxf(worst, Vector2(palm.y - climbing._top, (palm - face).dot(climbing._into)).length())
	check(climbing.hanging() and worst < 0.07, what, "%.3f m off" % worst)

func test_feedback() -> void:
	print("\n== Hit feedback ==")
	var hits: Array = []
	var enemy := await range_setup(hits)
	var screen: CombatFeedback = hud.feedback
	check(screen.bar_position(enemy) == null and screen.numbers.is_empty() and screen.mark_left == 0.0, "nothing shows before a shot lands")
	await aim_at(enemy.global_position + Vector3(1.6, 1.2, 0))
	await shoot_once()
	check(screen.numbers.is_empty() and screen.mark_left == 0.0 and screen.bar_position(enemy) == null, "a miss shows no marker, number or bar")

	await aim_at(bone_spot(enemy, "Spine1"))
	await physics_frame
	await tap("fire")
	for i in 20:
		if not screen.numbers.is_empty():
			break
		await frames(1)
	check(screen.numbers.size() == 1 and screen.numbers[0].amount == 34 and not screen.numbers[0].head, "the number is the damage actually applied", str(screen.numbers.size()))
	check(screen.mark_left > 0.0 and screen.mark_length == CombatFeedback.MARK_SECONDS and not screen.mark_kill, "a body hit flashes the marker")
	check(screen.bar_position(enemy) != null and enemy.health == 66, "the bar is up with the new HP")
	await frames(10)
	check(screen.mark_left == 0.0, "the marker is gone within a fifth of a second")
	var sight := player.look_yaw
	player.look_yaw += PI
	await frames(3)
	check(screen.bar_position(enemy) == null, "the bar hides when he is out of view")
	player.look_yaw = sight
	await frames(3)
	block(Vector3(0, 1.5, 32), Vector3(8, 4, 0.4))
	await frames(3)
	check(screen.bar_position(enemy) == null, "and when cover is in the way")
	screen.numbers.clear()
	await shoot_once()
	check(screen.numbers.is_empty() and screen.mark_left == 0.0 and enemy.health == 66, "a blocked shot shows nothing", "hp %d" % enemy.health)
	enemy.set_physics_process(true)
	await frames(240)
	check(enemy.hurt_time == 0.0, "the bar is dropped after a few quiet seconds")

	enemy = await range_setup([])
	screen = hud.feedback
	await aim_at(head_of(enemy))
	await physics_frame
	await tap("fire")
	await frames(6)
	check(screen.numbers.size() == 1 and screen.numbers[0].head and screen.numbers[0].amount == 68, "a head hit is marked out")

	enemy = await range_setup([])
	screen = hud.feedback
	var kill_seen := false
	var widest := 0
	await aim_at(bone_spot(enemy, "Spine1"))
	touch(0, pad.centre_of("fire"), true)
	for i in 90:
		await frames(1)
		widest = maxi(widest, screen.numbers.size())
		kill_seen = kill_seen or (screen.mark_kill and screen.mark_left > 0.0)
	touch(0, pad.centre_of("fire"), false)
	check(kill_seen, "the killing shot has its own marker")
	check(widest == 1, "rapid fire on one raider adds into one number", "%d on screen" % widest)
	check(screen.bar_position(enemy) == null, "a dead raider has no bar")
	for i in 20:
		screen.confirm("body", 5, false, Node3D.new(), Vector3.ZERO)
	check(screen.numbers.size() <= CombatFeedback.NUMBER_LIMIT, "numbers on screen are capped", "%d" % screen.numbers.size())
	for entry in screen.numbers:
		entry.target.free()
	screen.numbers.clear()

func test_presentation() -> void:
	print("\n== Recoil, reload, impacts and reactions ==")
	var enemy := await range_setup([])
	await aim_at(enemy.global_position + Vector3(3.0, 2.0, 0))
	var pitch := asin(view().y)
	await physics_frame
	await tap("fire")
	check(player.visual._tree.get("parameters/shoot/active") == true, "the firing clip plays with the shot")
	var kicked := 0.0
	for i in 8:
		await frames(1)
		kicked = maxf(kicked, asin(view().y) - pitch)
	await frames(60)
	check(kicked > 0.002 and absf(asin(view().y) - pitch) < 0.0015, "the view kicks and settles back", "%.4f then %.4f" % [kicked, asin(view().y) - pitch])

	player.ammo = 5
	await tap("reload")
	await frames(5)
	check(player.visual.is_reload_animating(), "the reload clip plays")
	var length: float = player.visual._player.get_animation("Rifle reload").length
	check(absf(float(player.visual._tree.get("parameters/reload_speed/scale")) - length / player.weapon.reload_seconds) < 0.001, "it is paced to the weapon's reload time")
	var waited := 0
	while player.is_reloading() and waited < 200:
		await frames(1)
		waited += 1
	check(player.ammo == 30, "rounds arrive as the reload ends", "%d frames later" % waited)
	await frames(20)
	check(not player.visual.is_reload_animating(), "and the clip is finished")
	player.ammo = 5
	await tap("reload")
	await frames(10)
	player.cancel_weapon()
	await frames(20)
	check(player.ammo == 5 and not player.visual.is_reload_animating() and not player.is_reloading(), "a cut-off reload stops the clip and gives no rounds")

	var found := {}
	for body in game.find_children("*", "StaticBody3D", true, false):
		if body.has_meta("surface"):
			found[body.get_meta("surface")] = true
	check(found.has("concrete") and found.has("metal"), "walls know what they are made of", str(found.keys()))
	var before := Effects._marks.size()
	Projectile.fire(game, Vector3(0, 3, 30), Vector3(0, -1, 0), 75.0, 34, Projectile.WORLD, player, Color.WHITE)
	await frames(10)
	check(Effects._marks.size() > before, "a round leaves a mark where it lands")
	for i in 60:
		Effects.impact(game, Vector3(0, 0.1, 30), Vector3.UP, false, "metal")
	check(Effects._bursts["metal"].size() == Effects.BURSTS and Effects._marks.size() == Effects.MARKS, "impact effects are reused, not piled up")

	enemy = await range_setup([])
	enemy.process_mode = Node.PROCESS_MODE_INHERIT
	enemy.set_physics_process(true)
	enemy.take_damage(10, player.global_position)
	await frames(2)
	check(enemy.visual._tree.get("parameters/hit/active") == true, "a hit raider flinches")
	var first: float = enemy._flinch_wait
	await frames(8)
	enemy.take_damage(10, player.global_position)
	check(enemy._flinch_wait < first, "the next round in a burst does not restart it")

func test_scope() -> void:
	print("\n== Scope ==")
	var enemy := await range_setup([])
	await frames(10)
	check(pad.is_shown("scope") and not pad.is_shown("mode"), "SCOPE stands where HANDS was")
	var fov := player.camera.fov
	await tap("scope")
	await frames(30)
	check(player.scoped and player.camera.fov < 30.0 and player.camera.fov < fov, "SCOPE zooms in", "%.0f -> %.0f" % [fov, player.camera.fov])
	check(player.look_scale < 0.5, "looking is slower through the scope")
	check(not pad.is_shown("aim") and not pad.is_shown("view") and pad.is_shown("fire"), "nothing but the trigger side sits over the view")
	await aim_at(head_of(enemy))
	await shoot_once()
	check(enemy.health == 32, "the scope is true to the crosshair", "hp %d" % enemy.health)
	player.ammo = 5
	await tap("reload")
	await frames(10)
	check(not player.scoped, "it is lowered to reload")
	await frames(110)
	check(player.scoped, "and raised again after")
	await tap("scope")
	await frames(30)
	check(not player.scoped and player.camera.fov > 50.0 and player.look_scale == 1.0, "SCOPE again puts it away", "%.0f" % player.camera.fov)

	var grab := get_first_node_in_group("grab")
	touch(7, pad.centre_of("grab"), true)
	await frames(60)
	touch(7, pad.centre_of("grab"), false)
	await frames(2)
	check(grab.mode == 1 and pad.buttons.grab.label == "GRAVITY", "holding GRAB changes the mode HANDS used to", "%d" % grab.mode)

const DECK := 40.0

## A flat deck high over the city, so each move gets exactly the geometry it needs.
func deck() -> void:
	await load_game()
	block(Vector3(0, DECK - 0.5, -5), Vector3(40, 1, 30))

## A block standing on the deck, its near face at z.
func obstacle(z: float, height: float, depth: float, width := 6.0, x := 0.0) -> void:
	block(Vector3(x, DECK + height * 0.5, z + depth * 0.5), Vector3(width, height, depth))

## Makes the named move the one whose turn it is.
func turn_of(name: String) -> void:
	player.parkour._used.clear()
	for other: String in Parkour.VAULTS.keys() + Parkour.CLIMBS.keys() + Parkour.AERIALS.keys() \
			+ ["Wall run", "Tic-tac wall rebound", "Ledge grab and climb-up", "Muscle-up"]:
		player.parkour._used[other] = 1 if other != name else 0

## Sprints along +Z from start until z reaches at, then presses JUMP.
func run_and_jump(start: Vector3, at: float) -> void:
	await start_at(start)
	player.sprint_toggle = true
	stick(0, Vector2(0, -1))
	for i in 200:
		if player.global_position.z >= at or player.parkour.active():
			break
		await frames(1)
	if not player.parkour.active():
		touch(7, pad.centre_of("jump"), true)
		await frames(1)
		touch(7, pad.centre_of("jump"), false)

## Follows the move under way to its end: which clip showed, and whether it ended.
func finish_move(wanted: String) -> Dictionary:
	var clips := {}
	var seen := false
	var done := false
	for i in 300:
		if player.parkour.active() and player.parkour.trick == wanted:
			seen = true
			if player.visual.posing != "":
				clips[player.visual.posing] = true
		if seen and (not player.parkour.active() or player.parkour.hanging()):
			done = true
			break
		await frames(1)
	touch(0, Vector2.ZERO, false)
	player.sprint_toggle = false
	await frames(40)
	return {"seen": seen, "done": done, "clips": clips.keys()}

func expect(number: int, wanted: String, clip: String, landed: float, min_z := -INF, max_z := INF) -> void:
	var result := await finish_move(wanted)
	var height := player.global_position.y - DECK
	var extra := player.global_position.z > min_z and player.global_position.z < max_z
	var good: bool = result.seen and result.done and result.clips.has(clip) and extra and player.health == 100
	if landed >= 0.0:
		good = good and absf(height - landed) < 0.2 and not player.parkour.active()
	check(good, "%d. %s" % [number, wanted], "plays %s, ends %.2f m up at z %.1f (%s)" % [str(result.clips), height, player.global_position.z, player.parkour.trick])

func test_thirty_moves() -> void:
	print("\n== The thirty parkour moves ==")
	var number := 0
	var vaults := {"Speed vault": 1, "Kong vault": 2, "Dash vault": 3, "Lazy vault": 4, "Thief vault": 5,
		"Reverse vault": 6, "Safety vault": 7, "Turn vault": 8, "Wall-spin vault": 10}
	await deck()
	obstacle(0.0, 0.9, 0.3)
	for name: String in vaults:
		turn_of(name)
		if float(Parkour.VAULTS[name].run) > 0.0:
			await run_and_jump(Vector3(0, DECK + 0.05, -7), -1.7)
		else:
			await start_at(Vector3(0, DECK + 0.05, -1.1))
			await tap("jump")
		var result := await finish_move(name)
		check(result.seen and result.done and result.clips.has(Parkour.VAULTS[name].clip) and player.global_position.z > 0.4 and absf(player.global_position.y - DECK) < 0.2,
			"%d. %s" % [vaults[name], name], "over to z %.1f, plays %s" % [player.global_position.z, str(result.clips)])

	await deck()
	obstacle(0.0, 0.45, 0.3, 6.0)
	block(Vector3(0, DECK + 1.35, 6.15), Vector3(6, 0.45, 0.3))
	await run_and_jump(Vector3(0, DECK + 0.05, 1.0), 4.4)
	await expect(9, "Underbar swing-through", "PK_Underbar", 0.0, 6.4)

	await deck()
	obstacle(0.0, 2.1, 3.0)
	turn_of("Running wall climb")
	await run_and_jump(Vector3(0, DECK + 0.05, -6), -1.6)
	await expect(11, "Running wall climb", "PK_Wall_Climb_Run", 2.1)
	turn_of("Wall pop-up")
	await start_at(Vector3(0, DECK + 0.05, -1.0))
	await tap("jump")
	await expect(19, "Wall pop-up", "PK_Wall_Pop_Up", 2.1)

	await deck()
	block(Vector3(1.2, DECK + 2.0, 0), Vector3(0.5, 4, 16))
	turn_of("Wall run")
	await run_and_jump(Vector3(0.2, DECK + 0.05, -7), -3.0)
	await expect(12, "Wall run", "WallRun_R_Loop" if player.parkour._side > 0.0 else "WallRun_L_Loop", -1.0)
	turn_of("Wall run")
	await run_and_jump(Vector3(0.2, DECK + 0.05, -7), -3.0)
	await frames(10)
	await tap("jump")
	await expect(13, "Wall run into a jump", "PK_Wall_Jump", 0.0)
	turn_of("Tic-tac wall rebound")
	await run_and_jump(Vector3(0.2, DECK + 0.05, -7), -3.0)
	await expect(14, "Tic-tac wall rebound", "PK_Tic_Tac", 0.0)

	await deck()
	obstacle(0.0, 2.9, 3.0)
	await start_at(Vector3(0, DECK + 0.05, -1.0))
	await tap("jump")
	await expect(15, "Cat leap and wall catch", "Ledge_Grab", -1.0)
	await frames(10)
	var x := player.global_position.x
	stick(0, Vector2(-1, 0))
	await frames(40)
	var shimmied := player.parkour.trick == "Ledge shimmy" and player.visual.posing.begins_with("Shimmy")
	touch(0, Vector2.ZERO, false)
	check(shimmied and absf(player.global_position.x - x) > 0.3, "17. Ledge shimmy", "%.2f m, plays %s" % [player.global_position.x - x, player.visual.posing])
	turn_of("Ledge grab and climb-up")
	await tap("jump")
	await expect(16, "Ledge grab and climb-up", "Pull_Up", 2.9)
	turn_of("Muscle-up")
	await start_at(Vector3(0, DECK + 0.05, -1.0))
	await tap("jump")
	await finish_move("Cat leap and wall catch")
	await tap("jump")
	await expect(18, "Muscle-up", "PK_Muscle_Up", 2.9)

	await deck()
	obstacle(-4.0, 2.5, 4.0)
	await start_at(Vector3(0, DECK + 2.55, -0.5))
	await tap("jump")
	await expect(20, "Wall dismount", "PK_Dismount", 0.0, 0.3)

	await deck()
	obstacle(0.0, 0.9, 3.0)
	await run_and_jump(Vector3(0, DECK + 0.05, -7), -1.7)
	await expect(21, "Precision leap", "PK_Precision_Leap", 0.9)

	await deck()
	block(Vector3(0, DECK - 0.5, 21.5), Vector3(40, 1, 16))
	await run_and_jump(Vector3(0, DECK + 0.05, 3), 9.0)
	await expect(22, "Long-distance gap jump", "PK_Gap_Jump", 0.0, 13.4)

	await deck()
	for entry: Array in [[23, "Front flip"], [24, "Backflip"], [25, "Side flip"], [26, "Aerial cartwheel"], [27, "Corkscrew flip"], [29, "Dive roll"], [0, "Cartwheel"], [0, "Front handspring"]]:
		turn_of(entry[1])
		if float(Parkour.AERIALS[entry[1]].run) > 0.0:
			await run_and_jump(Vector3(0, DECK + 0.05, -14), -9.0)
		else:
			await start_at(Vector3(0, DECK + 0.05, -5))
			await tap("jump")
		var result := await finish_move(entry[1])
		var label: String = "%d. %s" % entry if entry[0] > 0 else "extra: %s" % entry[1]
		check(result.seen and result.done and result.clips.has(Parkour.AERIALS[entry[1]].clip) and absf(player.global_position.y - DECK) < 0.2,
			label, "ends at z %.1f, plays %s" % [player.global_position.z, str(result.clips)])

	await deck()
	obstacle(0.0, 5.0, 1.0)
	await run_and_jump(Vector3(0, DECK + 0.05, -7), -1.55)
	await expect(28, "Wall flip", "PK_Wall_Flip", 0.0, -INF, -1.0)

	await deck()
	obstacle(-14.0, 3.0, 9.0)
	await start_at(Vector3(0, DECK + 3.05, -9))
	player.sprint_toggle = true
	stick(0, Vector2(0, -1))
	await expect(30, "Shoulder roll", "PK_Shoulder_Roll", 0.0)

	# No room, no move.
	await deck()
	obstacle(1.0, 3.6, 0.5)
	obstacle(-0.9, 3.6, 0.5)
	await start_at(Vector3(0, DECK + 0.05, 0.3))
	await tap("jump")
	await frames(4)
	check(not player.parkour.active(), "boxed in by walls, JUMP is only a jump", player.parkour.trick)

## A round from 4 m to one side, at the chest of wherever he is now.
func shoot_player(damage := 7, side := 4.0) -> void:
	var chest := player.global_position + Vector3.UP * (0.5 if player.parkour.move in ["underbar", "slide"] else 1.1)
	var from := chest + Vector3(side, 0, 0)
	Projectile.fire(game, from, chest - from, 120.0, damage, Projectile.WORLD | Projectile.PLAYER, game.enemies[1], Color.RED)

## After a hit: what happened in the next half second, then whether he is on
## his feet again, in the clear, within seven seconds.
func recover() -> Dictionary:
	var seen := {"states": {}, "rag": false, "clear": false, "up": false, "low": INF}
	for i in 420:
		await frames(1)
		if player.fighter.state != "":
			seen.states[player.fighter.state] = true
		seen.rag = seen.rag or player.visual.ragdoll.active
		seen.low = minf(seen.low, player.global_position.y - DECK)
		if i > 20 and player.fighter.state == "" and player.is_on_floor():
			seen.up = true
			break
	await frames(10)
	seen.clear = player.parkour.fits(player.global_position + Vector3.UP * 0.02)
	return seen

func hit_case(label: String, wait: int, move: String, state: String, height := 0.0, side := 4.0) -> void:
	await frames(wait)
	var was := player.parkour.move
	var health := player.health
	shoot_player(7, side)
	await frames(4)
	var broken := not player.parkour.active()
	var struck := player.fighter.state
	var seen := await recover()
	check(was == move and player.health < health and broken and struck == state and player.health == health - 7 and seen.up and seen.clear and seen.low > -0.3
			and absf(player.global_position.y - DECK - height) < 0.25,
		label, "%s -> %s%s, health %d, ends %.2f m up" % [was, struck, " (ragdoll)" if seen.rag else "", player.health, player.global_position.y - DECK])

func test_hit_out_of_moves() -> void:
	print("\n== Hit in the middle of a move ==")
	await deck()
	obstacle(0.0, 0.9, 0.3)
	turn_of("Speed vault")
	await run_and_jump(Vector3(0, DECK + 0.05, -7), -1.7)
	await hit_case("a bullet knocks him out of a vault", 18, "vault", "down", minf(0.0, 0.0))

	turn_of("Safety vault")
	await start_at(Vector3(0, DECK + 0.05, -1.1))
	await tap("jump")
	await hit_case("and out of a standing vault", 20, "vault", "down")

	await deck()
	obstacle(0.0, 0.45, 0.3, 6.0)
	block(Vector3(0, DECK + 1.35, 6.15), Vector3(6, 0.45, 0.3))
	await run_and_jump(Vector3(0, DECK + 0.05, 1.0), 4.4)
	await hit_case("under a bar he is not left inside it", 22, "underbar", "down")
	check(is_equal_approx((player._collision.shape as CapsuleShape3D).height, 1.82), "and stands at full height again")

	await deck()
	obstacle(0.0, 2.9, 3.0)
	await start_at(Vector3(0, DECK + 0.05, -1.0))
	await tap("jump")
	await finish_move("Cat leap and wall catch")
	check(player.parkour.hanging(), "hanging from the ledge")
	await hit_case("shot off a ledge, he falls to the ground", 1, "hang", "down")

	await deck()
	block(Vector3(1.2, DECK + 2.0, 0), Vector3(0.5, 4, 16))
	turn_of("Wall run")
	await run_and_jump(Vector3(0.2, DECK + 0.05, -7), -3.0)
	touch(0, Vector2.ZERO, false)
	player.sprint_toggle = false
	await hit_case("shot off a wall run", 12, "wall_run", "down", 0.0, -4.0)

	await deck()
	await run_and_jump(Vector3(0, DECK + 0.05, -14), -9.0)
	touch(0, Vector2.ZERO, false)
	player.sprint_toggle = false
	await hit_case("shot out of a flip", 15, "aerial", "down")

	await deck()
	obstacle(0.0, 0.45, 2.0)
	await start_at(Vector3(0, DECK + 0.05, -0.8))
	await tap("jump")
	await hit_case("a low slow step only costs his balance", 2, "step", "hit")

	# Shot dead half way over: the move ends with him.
	await deck()
	obstacle(0.0, 0.9, 0.3)
	turn_of("Safety vault")
	await start_at(Vector3(0, DECK + 0.05, -1.1))
	await tap("jump")
	await frames(20)
	player.health = 5
	shoot_player()
	await frames(10)
	check(not player.is_alive and not player.parkour.active(), "shot dead mid-vault ends the move")

	# A raider within reach now swings at someone who is mid-move.
	await load_game()
	park_others(0)
	await start_at(Vector3(5, 0.05, 2.0))
	var enemy := place_enemy(0, Vector3(5, 0.05, 0.6), PI)
	enemy.process_mode = Node.PROCESS_MODE_INHERIT
	player.parkour._into = Vector3.BACK
	player.parkour._length = 0.0
	player.parkour._height = 0.0
	player.parkour._begin("step", 30.0)
	var punched := false
	for i in 360:
		await frames(1)
		if not player.parkour.active():
			punched = enemy.global_position.distance_to(player.global_position) < 2.6 and enemy.fighter.state == "attack"
			break
	check(punched and player.health < 100, "a raider's own punch breaks a move", "health %d, raider %s" % [player.health, enemy.fighter.state])

## How far each hand is from a place while the move named is under way, read
## from the skeleton as drawn. gap: hand position -> metres from the surface.
func watch_hands(move: String, from_u: Array, to_u: Array, gap: Callable) -> Array:
	var log := [[], []]
	var read := func():
		if player.parkour.move != move:
			return
		var u := player.parkour.time / player.parkour.duration
		for i in 2:
			if u >= from_u[i] and u <= to_u[i]:
				log[i].append(gap.call(bone_at(player, ["LeftHandMiddle1", "RightHandMiddle1"][i])))
	player.visual.skeleton.skeleton_updated.connect(read)
	await finish_move(player.parkour.trick)
	player.visual.skeleton.skeleton_updated.disconnect(read)
	return log

func mean(values: Array) -> float:
	var sum := 0.0
	for value: float in values:
		sum += value
	return sum / maxf(values.size(), 1.0)

func test_hands() -> void:
	print("\n== Hands on what is being crossed ==")
	for size: Array in [[0.9, 0.3], [1.2, 0.3], [0.9, 0.9]]:
		await deck()
		var height: float = size[0]
		var depth: float = size[1]
		obstacle(0.0, height, depth)
		var top := func(hand: Vector3) -> float:
			return hand.distance_to(Vector3(hand.x, DECK + height, clampf(hand.z, 0.0, depth)))
		for name: String in Parkour.VAULTS:
			var data: Dictionary = Parkour.VAULTS[name]
			turn_of(name)
			if float(data.run) > 0.0:
				await run_and_jump(Vector3(0, DECK + 0.05, -7), -1.7)
			else:
				await start_at(Vector3(0, DECK + 0.05, -1.1))
				await tap("jump")
			var from_u := [9.0, 9.0]
			var to_u := [0.0, 0.0]
			for i in 2:
				var key: String = ["left", "right"][i]
				if data.has(key):
					from_u[i] = data[key][0] + 0.08
					to_u[i] = data[key][1]
			var log := await watch_hands("vault", from_u, to_u, top)
			var good := true
			var said := ""
			for i in 2:
				if data.has(["left", "right"][i]):
					good = good and log[i].size() > 3 and mean(log[i]) < 0.09
					said += "%s %.0f cm (worst %.0f)  " % [["left", "right"][i], mean(log[i]) * 100.0, (log[i].max() if not log[i].is_empty() else 9.0) * 100.0]
			check(good, "%s, %.1f high %.1f deep" % [name, height, depth], said)

	await deck()
	obstacle(0.0, 0.45, 0.3, 6.0)
	block(Vector3(0, DECK + 1.35, 6.15), Vector3(6, 0.45, 0.3))
	await run_and_jump(Vector3(0, DECK + 0.05, 1.0), 4.4)
	var bar := Vector3(0, DECK + 1.575, 6.15)
	var on_bar := func(hand: Vector3) -> float:
		return hand.distance_to(Vector3(hand.x, bar.y, clampf(hand.z, 6.0, 6.3)))
	var held := await watch_hands("underbar", [0.25, 0.25], [0.55, 0.55], on_bar)
	check(mean(held[0]) < 0.12 and mean(held[1]) < 0.12 and held[0].size() > 3, "underbar, both hands on the bar",
		"left %.0f cm, right %.0f cm" % [mean(held[0]) * 100.0, mean(held[1]) * 100.0])

	for name: String in ["Running wall climb", "Wall pop-up", "Muscle-up"]:
		await deck()
		var height := 2.9 if name == "Muscle-up" else 2.1
		obstacle(0.0, height, 3.0)
		turn_of(name)
		if name == "Running wall climb":
			await run_and_jump(Vector3(0, DECK + 0.05, -6), -1.6)
		else:
			await start_at(Vector3(0, DECK + 0.05, -1.0))
			await tap("jump")
			if name == "Muscle-up":
				await finish_move("Cat leap and wall catch")
				await tap("jump")
		var lip := func(hand: Vector3) -> float:
			return hand.distance_to(Vector3(hand.x, DECK + height, clampf(hand.z, 0.0, 0.1)))
		var move := "pull_up" if name == "Muscle-up" else "climb"
		var span := [0.0, 0.2] if name == "Muscle-up" else [0.33, 0.52]
		var on_lip := await watch_hands(move, [span[0], span[0]], [span[1], span[1]], lip)
		check(mini(on_lip[0].size(), on_lip[1].size()) > 2 and minf(mean(on_lip[0]), mean(on_lip[1])) < 0.12, "%s, hands on the lip" % name,
			"left %.0f cm, right %.0f cm" % [mean(on_lip[0]) * 100.0, mean(on_lip[1]) * 100.0])

func view() -> Vector3:
	return -player.camera.global_basis.z

## Compass heading of the view; grows turning left.
func heading() -> float:
	return atan2(-view().x, -view().z)

## A finger put down on open screen and dragged, one event a frame.
func swipe(finger: int, from: Vector2, step: Vector2, count: int, each := Callable()) -> void:
	touch(finger, from, true)
	for i in count:
		drag(finger, from + step * (i + 1), step)
		await frames(1)
		if each.is_valid():
			each.call()
	touch(finger, from + step * count, false)

func open_screen() -> Vector2:
	return Vector2(pad.size.x * 0.56, pad.size.y * 0.3)

## Is this point clear of every wall by the camera's own small margin.
func in_open(point: Vector3) -> bool:
	var shape := SphereShape3D.new()
	shape.radius = 0.1
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis(), point)
	query.collision_mask = Projectile.WORLD
	return player.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func test_free_look() -> void:
	print("\n== Free look ==")
	LookSettings.horizontal = 1.0
	LookSettings.vertical = 1.0
	LookSettings.aim_assist = false
	await deck()
	await start_at(Vector3(0, DECK + 0.05, -5))
	var seen := {"turns": [], "last": heading(), "offset": [], "wild": 0.0}
	var watch := func():
		var now := heading()
		seen.turns.append(wrapf(now - seen.last, -PI, PI))
		seen.last = now
		seen.offset.append(player.camera.global_basis.inverse() * (player.camera.global_position - player.camera_pivot.global_position))
	await swipe(1, open_screen(), Vector2(12, 0), 130, watch)
	var total := 0.0
	var backwards := 0
	for turn: float in seen.turns:
		total += turn
		backwards += int(turn > 0.001)
	var want := 12.0 * 130 * LookSettings.BASE.x
	check(backwards == 0 and absf(-total - want) < 0.08 and want > TAU, "dragging right turns right, all the way round and past it", "%.0f degrees, %d frames backwards" % [rad_to_deg(-total), backwards])
	var steady := 0.0
	for offset: Vector3 in seen.offset:
		steady = maxf(steady, offset.distance_to(seen.offset[0]))
	check(steady < 0.01, "the camera holds its place while turning", "moves %.1f cm" % (steady * 100.0))
	var was := heading()
	await swipe(1, open_screen(), Vector2(-12, 0), 20)
	check(wrapf(heading() - was, -PI, PI) > 0.9, "dragging left turns left", "%.0f degrees" % rad_to_deg(wrapf(heading() - was, -PI, PI)))

	await frames(2)
	var rest := player.camera.global_transform
	await frames(150)
	check(player.camera.global_transform.is_equal_approx(rest), "let go, the view stays exactly where it was left")

	await swipe(1, Vector2(pad.size.x * 0.56, pad.size.y * 0.2), Vector2(0, 40), 20)
	await frames(30)
	var down := rad_to_deg(asin(view().y))
	check(down < -60.0 and down > -70.0 and in_open(player.camera.global_position), "looks well down", "%.0f degrees" % down)
	await swipe(1, Vector2(pad.size.x * 0.56, pad.size.y * 0.8), Vector2(0, -40), 40)
	await frames(30)
	var up := rad_to_deg(asin(view().y))
	check(up > 55.0 and up < 63.0 and player.camera.global_position.y > DECK + 0.1 and in_open(player.camera.global_position),
		"and well up, without going under the floor", "%.0f degrees, camera %.2f m up" % [up, player.camera.global_position.y - DECK])

	# The stick thumb down too, with the browser's mistaken drag distances.
	await start_at(Vector3(0, DECK + 0.05, -5))
	player.look_pitch = -0.08
	stick(0, Vector2(0, -0.01))
	var at := open_screen()
	touch(1, at, true)
	was = heading()
	for i in 10:
		var wrong := InputEventScreenDrag.new()
		wrong.index = 1
		wrong.position = root.get_final_transform() * (at + Vector2(5 * (i + 1), 0))
		wrong.relative = Vector2(900, -500)
		Input.parse_input_event(wrong)
		Input.flush_buffered_events()
		await frames(1)
	touch(1, at, false)
	touch(0, Vector2.ZERO, false)
	var turned := rad_to_deg(wrapf(heading() - was, -PI, PI))
	check(absf(turned + rad_to_deg(50.0 * LookSettings.BASE.x)) < 0.5 and absf(player.look_pitch + 0.08) < 0.2,
		"a second thumb does not make the view leap", "%.1f degrees for a 50 unit drag" % turned)

	# Run, turn and shoot with three fingers at once.
	await start_at(Vector3(0, DECK + 0.05, -12))
	var from := player.global_position
	var ammo := player.ammo
	was = heading()
	stick(0, Vector2(0, -0.8))
	touch(2, pad.centre_of("fire"), true)
	seen.offset = []
	seen.last = heading()
	await swipe(1, open_screen(), Vector2(3, 0), 60, watch)
	touch(2, pad.centre_of("fire"), false)
	touch(0, Vector2.ZERO, false)
	var moved := player.global_position.distance_to(from)
	check(moved > 1.5 and ammo - player.ammo >= 6 and absf(wrapf(heading() - was, -PI, PI)) > 0.6,
		"move, look and fire at the same time", "%.1f m, %d rounds, %.0f degrees" % [moved, ammo - player.ammo, rad_to_deg(wrapf(heading() - was, -PI, PI))])
	ammo = player.ammo
	was = heading()
	var level := player.look_pitch
	await swipe(2, pad.centre_of("fire"), Vector2(0, -12), 5)
	await frames(30)
	check(player.look_pitch - level > 0.05 and ammo > player.ammo, "dragging from FIRE aims as it shoots", "%.1f degrees" % rad_to_deg(player.look_pitch - level))
	level = player.look_pitch
	was = player.look_yaw
	touch(2, pad.centre_of("fire"), true)
	for i in 30:
		drag(2, pad.centre_of("fire") + Vector2(5, -4) * (1 if i % 2 == 0 else -1), Vector2(10, -8))
		await frames(1)
	touch(2, pad.centre_of("fire"), false)
	check(player.look_pitch == level and player.look_yaw == was, "a thumb rocking on FIRE does not turn the view")
	was = heading()
	await swipe(3, pad.centre_of("jump"), Vector2(20, 0), 5)
	await frames(60)
	check(absf(wrapf(heading() - was, -PI, PI)) < 0.01, "other buttons keep their touches to themselves")

	LookSettings.horizontal = 2.2
	was = heading()
	await swipe(1, open_screen(), Vector2(10, 0), 10)
	await frames(2)
	var fast := -wrapf(heading() - was, -PI, PI)
	LookSettings.horizontal = 1.0
	check(absf(fast - 100.0 * LookSettings.BASE.x * 2.2) < 0.02, "the sensitivity setting scales the turn", "%.0f degrees at 2.2" % rad_to_deg(fast))

	# The pause screen holds the settings.
	await tap("pause")
	check(paused, "the pause button pauses")
	var skin := root.get_node("HudSkin")
	var rects: Dictionary = skin.settings_rects()
	touch(5, rects["h+"].get_center(), true)
	touch(5, rects["h+"].get_center(), false)
	touch(5, rects["assist"].get_center(), true)
	touch(5, rects["assist"].get_center(), false)
	check(paused and LookSettings.horizontal == 1.2 and LookSettings.aim_assist, "sensitivity and aim assist are set from it")
	touch(5, rects["assist"].get_center(), true)
	touch(5, rects["assist"].get_center(), false)
	touch(5, rects["h-"].get_center(), true)
	touch(5, rects["h-"].get_center(), false)
	touch(5, rects["resume"].get_center(), true)
	touch(5, rects["resume"].get_center(), false)
	check(not paused and LookSettings.horizontal == 1.0 and not LookSettings.aim_assist, "and RESUME goes back to the game")

	# Walls: backed against one, then shut in a small room, turning all round.
	await deck()
	obstacle(-8.0, 4.0, 0.5, 8.0)
	await start_at(Vector3(0, DECK + 0.05, -7.1), 0.0)
	player.look_yaw = PI
	await frames(20)
	var wall_ok := in_open(player.camera.global_position) and player.camera.global_position.z > -7.55
	check(wall_ok, "backed against a wall, the camera stays in front of it", "camera z %.2f, wall face -7.50" % player.camera.global_position.z)
	player.look_yaw = 0.0
	await frames(60)
	check(player.camera.global_position.distance_to(player.camera_pivot.global_position) > 2.2, "and eases back out in the open",
		"%.1f m" % player.camera.global_position.distance_to(player.camera_pivot.global_position))

	await deck()
	for side: float in [-1.0, 1.0]:
		block(Vector3(side * 1.6, DECK + 1.5, -5), Vector3(0.4, 3, 3.6))
		block(Vector3(0, DECK + 1.5, -5 + side * 1.6), Vector3(3.6, 3, 0.4))
	block(Vector3(0, DECK + 3.0, -5), Vector3(3.6, 0.4, 3.6))
	await start_at(Vector3(0, DECK + 0.05, -5))
	var room := {"out": 0, "jump": 0.0, "was": player.camera.global_position}
	var inside := func():
		var eye: Vector3 = player.camera.global_position
		room.out += int(not in_open(eye) or absf(eye.x) > 1.4 or absf(eye.z + 5.0) > 1.4 or eye.y > DECK + 2.8)
		room.jump = maxf(room.jump, eye.distance_to(room.was))
		room.was = eye
	await swipe(1, open_screen(), Vector2(12, 0), 120, inside)
	check(room.out == 0, "indoors it never goes through a wall or ceiling", "%d frames outside, largest step %.2f m" % [room.out, room.jump])

	for shape: Vector2i in [Vector2i(2400, 1080), Vector2i(1280, 960)]:
		root.size = shape
		await load_game()
		await frames(10)
		was = heading()
		await swipe(1, open_screen(), Vector2(10, 0), 10)
		await frames(2)
		var fits: bool = Rect2(Vector2.ZERO, pad.size).has_point(pad.centre_of("fire"))
		check(absf(-wrapf(heading() - was, -PI, PI) - 100.0 * LookSettings.BASE.x) < 0.02 and fits, "%d x %d: the same swipe, the same turn" % [shape.x, shape.y], "screen %s" % str(pad.size.round()))
	root.size = Vector2i(1280, 720)

## The bullet just fired: where it began and which way it went.
func fired_shot() -> Dictionary:
	await physics_frame
	touch(0, pad.centre_of("fire"), true)
	var shot := {}
	for i in 20:
		await physics_frame
		if not bullets().is_empty():
			var bullet: Projectile = bullets()[0]
			shot = {"from": bullet.global_position - bullet.velocity.normalized() * bullet.travelled, "way": bullet.velocity.normalized(), "muzzle": player.visual.muzzle.global_position}
			break
		await process_frame
	touch(0, pad.centre_of("fire"), false)
	await frames(40)
	return shot

## How far a shot's line passes from a point.
func miss(shot: Dictionary, point: Vector3) -> float:
	var from: Vector3 = shot.from
	var way: Vector3 = shot.way
	return point.distance_to(from + way * (point - from).dot(way))

func test_camera_shooting() -> void:
	print("\n== Shooting where the camera looks ==")
	for range_to: float in [4.0, 15.0, 35.0]:
		var hits: Array = []
		var enemy := await range_setup(hits)
		enemy.global_position = Vector3(0, 0.05, 36.0 - range_to)
		# Facing right away from the target before the trigger.
		player.rotation.y = 2.4
		await frames(10)
		await aim_at(bone_spot(enemy, "Spine1"))
		player.rotation.y = wrapf(player.look_yaw + 2.6, -PI, PI)
		var target := player.aim_point()
		var shot := await fired_shot()
		check(not shot.is_empty() and miss(shot, target) < 0.08 and shot.from.distance_to(player.camera.global_position) > 1.0 and enemy.health < 100,
			"%.0f m, facing away: the round goes to the crosshair" % range_to,
			"misses the aim point by %.1f cm, hp %d" % [(miss(shot, target) if not shot.is_empty() else -1.0) * 100.0, enemy.health])

	await deck()
	await start_at(Vector3(0, DECK + 0.05, -8))
	block(Vector3(0, DECK + 2.0, 6), Vector3(10, 4, 0.4))
	await frames(10)
	var shot := await fired_shot()
	var flat := player.aim_point()
	check(miss(shot, flat) < 0.15 and shot.from.distance_to(player.global_position) < 1.8 and shot.from.distance_to(player.camera.global_position) > 1.5,
		"it leaves from the weapon, not the camera", "starts %.2f m from him, %.2f from the camera" % [shot.from.distance_to(player.global_position), shot.from.distance_to(player.camera.global_position)])

	# The camera looks past a corner that the muzzle is still behind.
	var hits: Array = []
	var enemy := await range_setup(hits)
	await aim_at(bone_spot(enemy, "Spine1"))
	var muzzle_line := player.global_position + Vector3(0.12, 1.4, -1.6)
	block(Vector3(muzzle_line.x - 0.75, 1.3, muzzle_line.z), Vector3(1.6, 2.6, 0.15))
	await frames(10)
	var sees := player.aim_point()
	shot = await fired_shot()
	check(sees.distance_to(enemy.chest_position()) < 1.0 and enemy.health == 100, "seeing round a wall is not shooting through it",
		"crosshair %.1f m from him, hp %d" % [sees.distance_to(enemy.chest_position()), enemy.health])

	# No pull and no bent shot unless aim assist is chosen.
	enemy = await range_setup([])
	await aim_at(enemy.chest_position() + Vector3(0.75, 0.0, 0))
	var yaw := player.look_yaw
	touch(0, pad.centre_of("fire"), true)
	await frames(45)
	touch(0, pad.centre_of("fire"), false)
	check(absf(player.look_yaw - yaw) < 0.001 and enemy.health == 100, "beside a raider: the view is not pulled and nothing hits", "turned %.2f degrees, hp %d" % [rad_to_deg(player.look_yaw - yaw), enemy.health])
	LookSettings.aim_assist = true
	await aim_at(enemy.chest_position() + Vector3(0.45, 0.0, 0))
	await shoot_once()
	LookSettings.aim_assist = false
	check(enemy.health < 100, "with aim assist chosen, a near miss is helped on", "hp %d" % enemy.health)

	# The kick moves the view, then gives it back.
	await deck()
	await start_at(Vector3(0, DECK + 0.05, -5))
	await frames(10)
	var pitch := asin(view().y)
	var look := Vector2(player.look_yaw, player.look_pitch)
	var climb := 0.0
	touch(0, pad.centre_of("fire"), true)
	for i in 90:
		await frames(1)
		climb = maxf(climb, asin(view().y) - pitch)
	touch(0, pad.centre_of("fire"), false)
	await frames(60)
	check(climb > 0.004 and climb < 0.07 and absf(asin(view().y) - pitch) < 0.002 and Vector2(player.look_yaw, player.look_pitch) == look,
		"recoil climbs a little, stays in bounds and settles", "%.1f degrees at most" % rad_to_deg(climb))

	# Standing and shooting a little aside: chest first. Far aside: feet too.
	await start_at(Vector3(0, DECK + 0.05, -5), 0.0)
	var body := player.rotation.y
	player.look_yaw = 0.7
	touch(0, pad.centre_of("fire"), true)
	await frames(45)
	var twist := player.visual._modifier.yaw
	check(absf(wrapf(player.rotation.y - body, -PI, PI)) < 0.05 and twist > 0.55, "aimed 40 degrees aside, only the upper body turns",
		"body %.0f, chest %.0f degrees" % [rad_to_deg(wrapf(player.rotation.y - body, -PI, PI)), rad_to_deg(twist)])
	player.look_yaw = 1.5
	var largest := 0.0
	var last := player.rotation.y
	for i in 45:
		await frames(1)
		largest = maxf(largest, absf(wrapf(player.rotation.y - last, -PI, PI)))
		last = player.rotation.y
	touch(0, pad.centre_of("fire"), false)
	check(absf(wrapf(player.rotation.y - 1.5, -PI, PI)) < 0.15 and largest < 0.45, "far aside, he turns round to it, not in one jump",
		"ends %.0f degrees off, at most %.0f in a frame" % [rad_to_deg(wrapf(player.rotation.y - 1.5, -PI, PI)), rad_to_deg(largest)])

## Holds FIRE for a time and counts the rounds, then those after letting go.
func held(seconds: float) -> Array:
	var before := player.shots_fired
	touch(0, pad.centre_of("fire"), true)
	for i in int(seconds * 60.0):
		await physics_frame
	touch(0, pad.centre_of("fire"), false)
	var during := player.shots_fired - before
	for i in 40:
		await physics_frame
	return [during, player.shots_fired - before - during]

func arm(path: String) -> void:
	player.weapon = load(path)
	player.ammo = player.weapon.magazine
	await frames(40)

func test_weapon_modes() -> void:
	print("\n== Weapons ==")
	await deck()
	await start_at(Vector3(0, DECK + 0.05, -5))
	for entry: Array in [["res://data/carbine.tres", 3.0], ["res://data/machine_gun.tres", 3.0]]:
		await arm(entry[0])
		var got := await held(entry[1])
		var want := int(ceil(entry[1] / player.weapon.fire_interval))
		check(absi(got[0] - want) <= 1 and got[1] == 0, "%s: held, it fires at its own rate and stops on release" % player.weapon.display_name,
			"%d rounds in %.0f s (%d due), %d after" % [got[0], entry[1], want, got[1]])
	await arm("res://data/pistol.tres")
	var got := await held(1.5)
	check(got[0] == 1 and got[1] == 0, "PISTOL: held, one shot only", str(got))
	var before := player.shots_fired
	for i in 4:
		await tap("fire")
		await frames(20)
	check(player.shots_fired - before == 4, "PISTOL: four taps, four shots", "%d" % (player.shots_fired - before))
	var seen: Array = []
	for i in 2:
		await physics_frame
		var kick := player.view_recoil.y
		await tap("fire")
		seen.append(player.view_recoil.y - kick)
		await frames(30)
	await arm("res://data/burst_rifle.tres")
	got = await held(1.5)
	check(got[0] == 3 and got[1] == 0, "BURST RIFLE: one press, one burst of three", str(got))
	before = player.shots_fired
	await tap("fire")
	await frames(40)
	check(player.shots_fired - before == 3, "BURST RIFLE: a tap gives the whole burst", "%d" % (player.shots_fired - before))
	player.ammo = 2
	before = player.shots_fired
	await tap("fire")
	await frames(40)
	check(player.shots_fired - before == 2 and player.ammo == 0, "a burst stops at an empty magazine")
	var carbine: WeaponData = load("res://data/carbine.tres")
	var pistol: WeaponData = load("res://data/pistol.tres")
	var heavy: WeaponData = load("res://data/machine_gun.tres")
	check(pistol.recoil_up > heavy.recoil_up and heavy.recoil_up > carbine.recoil_up and heavy.recoil_limit > carbine.recoil_limit and seen[0] > 0.0,
		"pistol, rifle and machine gun each kick their own way")
	player.weapon = carbine
