extends "res://tests/test_waterfront.gd"
## Takes the real player along every free-running route with the JUMP button.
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
	await routes_test()
	print("\n%d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)

## Waits out a move, pulling up when left hanging.
func settle() -> void:
	var waited := 0
	while (player.parkour.active() or not player.is_on_floor()) and waited < 300:
		if player.parkour.hanging():
			await press("jump")
		await frames(1)
		waited += 1
	await frames(12)

## Comes at the line z = from going -Z, pressing JUMP on reaching it.
func jump_at(x: float, from: float, push := 0.3) -> void:
	player.look_yaw = 0.0
	stick(0, Vector2(0, -push))
	var waited := 0
	while player.global_position.z > from and waited < 240:
		await frames(1)
		waited += 1
	if push < 0.5:
		await frames(8)
	await press("jump")
	still()
	await settle()

## One move of a route, and where it has to leave him.
func step(route: String, x: float, from: float, height: float, past: float, push := 0.3) -> bool:
	await jump_at(x, from, push)
	var p := player.global_position
	var good: bool = absf(p.y - (3.18 + height)) < 0.3 and p.z < past
	check(good, route, "%s -> %s, wanted height %.1f beyond z %.1f" % [player.parkour.trick, str(p.snapped(Vector3.ONE * 0.01)), 3.18 + height, past])
	return good

func shop_row(at: Vector3, number: int) -> void:
	var route := "shops %d" % number
	var z := at.z
	await place(at + Vector3(0, 0.05, 13.6))
	if not await step(route + ": over the barrier", at.x, z + 13.0, 0.0, z + 11.4): return
	await walk_to(at.x, z + 10.2)
	if not await step(route + ": over the low wall", at.x, z + 10.1, 0.0, z + 8.6): return
	await walk_to(at.x, z + 7.1)
	if not await step(route + ": up to the awning", at.x, z + 7.0, 2.15, z + 6.4): return
	await walk_to(at.x, z + 5.4)
	if not await step(route + ": up to the balcony", at.x, z + 5.3, 4.3, z + 4.7): return
	await walk_to(at.x, z + 3.7)
	if not await step(route + ": up to the roof", at.x, z + 3.6, 5.8, z + 3.0): return
	await walk_to(at.x, z + 2.6)
	if not await step(route + ": the jump to the next roof", at.x, z - 1.2, 5.8, z - 5.4, 1.0): return
	await walk_to(at.x, z - 8.3)
	if not await step(route + ": up the tank room", at.x, z - 8.4, 7.8, z - 9.0): return
	# Down by the outside stair.
	await place(at + Vector3(0, 5.85, -7.8))
	await walk_to(at.x + 3.7, z - 7.8)
	await walk_to(at.x + 3.7, z + 2.0, 14.0)
	check(player.global_position.y < 3.5, route + ": down the outside stair", str(player.global_position))
	await walk_to(at.x + 3.7, z - 7.8, 14.0)
	check(absf(player.global_position.y - 8.98) < 0.3, route + ": and back up it", str(player.global_position))

func yard(at: Vector3, number: int) -> void:
	var route := "yard %d" % number
	var z := at.z
	await place(at + Vector3(0, 0.05, 11.6))
	if not await step(route + ": under the pole", at.x, z + 10.6, 0.0, z + 8.8): return
	await walk_to(at.x, z + 6.8)
	if not await step(route + ": on to the deck", at.x, z + 6.7, 2.15, z + 6.0): return
	await walk_to(at.x, z + 5.6)
	if not await step(route + ": the jump to the joist", at.x, z + 3.6, 2.15, z + 0.2, 1.0): return
	await walk_to(at.x, z - 3.3)
	if not await step(route + ": up from the joist", at.x, z - 3.4, 4.3, z - 4.0): return
	await walk_to(at.x, z - 5.8)
	await step(route + ": up to the top deck", at.x, z - 5.9, 6.45, z - 6.5)

func shelter(at: Vector3, number: int) -> void:
	await place(at + Vector3(0, 0.05, 3.2))
	await step("shelter %d: up on to the roof" % number, at.x, at.z + 2.1, 2.75, at.z + 1.1)

func routes_test() -> void:
	for i in ParkourRoutes.SHELTERS.size():
		await shelter(ParkourRoutes.SHELTERS[i], i)
	for i in ParkourRoutes.YARDS.size():
		await yard(ParkourRoutes.YARDS[i], i)
	for i in ParkourRoutes.SHOPS.size():
		await shop_row(ParkourRoutes.SHOPS[i], i)
