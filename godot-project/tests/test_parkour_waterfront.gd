extends "res://tests/test_waterfront.gd"
## Takes the real player up each scaffold to the roof with the JUMP button.
##   godot --headless --fixed-fps 60 --path . -s tests/test_parkour_waterfront.gd

func _run() -> void:
	root.size = Vector2i(1280, 720)
	Travel.destination = ""
	Travel.carried = {}
	await load_district()
	for way: Array in district.SCAFFOLDS:
		var at: Vector3 = way[0]
		var steps := ceili(way[1] / Scaffold.STEP)
		var front := at.z + Scaffold.DEPTH * (steps - 1)
		await place(Vector3(at.x, at.y + 0.05, front + 0.9))
		var moves: Array = []
		for i in steps:
			# Up to the next edge, facing the wall, and jump.
			player.look_yaw = 0.0
			await walk_to(at.x, front - Scaffold.DEPTH * i + 0.6, 4.0)
			player.look_yaw = 0.0
			stick(0, Vector2(0, -0.3))
			await frames(12)
			await press("jump")
			still()
			var waited := 0
			while (player.parkour.active() or not player.is_on_floor()) and waited < 240:
				if player.parkour.hanging():
					await press("jump")
				await frames(1)
				waited += 1
			moves.append(player.parkour.trick)
			await frames(15)
			var want: float = at.y + way[1] / steps * (i + 1)
			check(absf(player.global_position.y - want) < 0.25, "climb %d of %d" % [i + 1, steps], "%s, at %s, wanted y %.2f" % [player.parkour.trick, str(player.global_position.snapped(Vector3.ONE * 0.01)), want])
		check(player.is_on_floor() and player.parkour.fits(player.global_position), "stands on the roof, clear of everything")
	print("\n%d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)
