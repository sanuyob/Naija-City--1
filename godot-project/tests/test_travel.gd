extends "res://tests/test_gameplay.gd"
## Through the gate on foot, both ways, and once by car.
##   godot --headless --fixed-fps 60 --path . -s tests/test_travel.gd

func arrived(scene: String) -> bool:
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 60000:
		await frames(1)
		if current_scene != null and current_scene.scene_file_path == scene and current_scene.get("player") != null and current_scene.player.is_inside_tree():
			await frames(30)
			game = current_scene
			player = game.player
			hud = game.hud
			pad = hud.controls
			pad.visible = true
			return true
	return false

func walk(x: float, z: float, seconds: float) -> void:
	for i in int(seconds * 60.0):
		if not is_instance_valid(player) or not player.is_inside_tree() or Travel.destination != "":
			return
		var off := Vector2(x - player.global_position.x, z - player.global_position.z)
		player.look_yaw = atan2(-off.x, -off.y)
		if i % 12 == 0:
			stick(0, Vector2(0, -0.9))
		await frames(1)

func _run() -> void:
	# The road over opens once mission 1 has been done; that is tested elsewhere.
	Progress.record(1, 3)
	Mission.calm = true
	root.size = Vector2i(1280, 720)
	Travel.destination = ""
	Travel.carried = {}
	change_scene_to_file(Travel.HOME)
	check(await arrived(Travel.HOME), "Alimosho loads")
	check(game.has_node("Waterfront_Gate"), "with the gate on its road")
	player.health = 63
	player.ammo = 7
	player.reserve_ammo = 41
	player.global_position = Vector3(0, 0.2, -50)
	player.reset_fall()
	await frames(20)
	await walk(0.0, -60.0, 8.0)
	touch(0, Vector2.ZERO, false)
	check(await arrived(Travel.WATERFRONT), "walking through it reaches the waterfront")
	check(player.health == 63 and player.ammo == 7 and player.reserve_ammo == 41, "health and ammunition come along", "%d %d %d" % [player.health, player.ammo, player.reserve_ammo])
	await frames(90)
	check(game.scene_file_path == Travel.WATERFRONT and player.is_on_floor(), "he is not sent straight back")
	player.global_position = Vector3(-84.0, 3.3, 84.0)
	player.reset_fall()
	await frames(20)
	await walk(-96.0, 84.0, 9.0)
	touch(0, Vector2.ZERO, false)
	check(await arrived(Travel.HOME), "the gate there leads home")
	check(player.health == 63 and player.ammo == 7, "still carrying the same")
	check(player.global_position.distance_to(Vector3(0, 0, -50)) < 3.0, "and he steps out beside the gate", str(player.global_position))

	# By car: put it on the road short of the arch and roll it through.
	var car: Node3D = game.car
	# The boss walks this road and shoves whatever is set down on him.
	for enemy in get_nodes_in_group("enemies"):
		enemy.queue_free()
	car.global_position = Vector3(0, 0.8, -46)
	car.rotation = Vector3.ZERO
	car.linear_velocity = Vector3.ZERO
	player.global_position = car.global_position + Vector3(2.0, 0.0, 0.0)
	await frames(30)
	player.try_enter_or_exit_vehicle()
	await frames(10)
	check(player.is_driving, "he gets into the car", "at %s, car %s, alive %s health %d parkour %s" % [player.global_position, car.global_position, player.is_alive, player.health, player.parkour.active()])
	for i in 600:
		if Travel.destination != "" or not is_instance_valid(car) or not car.is_inside_tree():
			break
		car.global_position.z -= 0.12
		await frames(1)
	check(await arrived(Travel.WATERFRONT), "a car through the gate goes too")
	print("\n%d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)
