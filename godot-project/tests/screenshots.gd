extends "res://tests/test_gameplay.gd"
## Captures gameplay screenshots into user://screenshots/ (needs a display):
##   godot --path godot-project --resolution 1280x720 --fixed-fps 60 -s tests/screenshots.gd
const OUT := "user://screenshots/"
func snap(n: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUT + n + ".png")
	print(n)
func _run() -> void:
	root.size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(OUT)
	await load_game()
	await snap("01_idle")
	stick(0, Vector2(0, -1)); await frames(40); await snap("02_jog")
	player.sprint_toggle = true; await frames(30); await snap("03_sprint")
	player.sprint_toggle = false; touch(0, Vector2.ZERO, false); await frames(30)
	player.global_position = Vector3(0, 0.1, 6); player.look_yaw = 0.0; player.look_pitch = -0.07
	var e := dummy(0, Vector3(-0.3, 0.05, -10)); e.visual.set_aim(1.0, 0.0, 0.0)
	await frames(30)
	touch(1, pad.centre_of("fire"), true); await frames(14); await snap("04_firing")
	await frames(2); await snap("05_firing_b")
	touch(1, pad.centre_of("fire"), false)
	await frames(20)
	# side view of the aiming pose
	var cam := Camera3D.new(); game.add_child(cam); cam.global_position = player.global_position + Vector3(2.3, 1.4, -0.4); cam.look_at(player.global_position + Vector3(0, 1.1, -0.4)); cam.current = true
	touch(1, pad.centre_of("fire"), true); await frames(20); await snap("06_side_aim")
	touch(1, pad.centre_of("fire"), false); await frames(90); await snap("07_side_ready")
	cam.global_position = player.global_position + Vector3(0.8, 1.5, -2.2); cam.look_at(player.global_position + Vector3(0, 1.1, 0)); await frames(5); await snap("08_front")
	player.camera.current = true; cam.queue_free()
	await load_game(false)
	player.global_position = Vector3(0, 0.1, 2); player.look_pitch = -0.1
	player.health = 100
	await frames(100); await snap("09_enemies_fight")
	player.health = 100
	await tap("drone"); await frames(70); await snap("10_drone")
	await tap("scan"); await frames(30); await snap("11_scan")
	await frames(90); game.drone.look_pitch = -0.75; await frames(20); await snap("12_tagged")
	await tap("recall"); await frames(60)
	for en in game.enemies: en.process_mode = Node.PROCESS_MODE_DISABLED
	player.health = 100
	await frames(20); await snap("13_holomap")
	quit()
