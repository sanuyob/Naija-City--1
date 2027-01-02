extends "res://tests/test_gameplay.gd"
## Walks the waterfront district with the real player: in through the door, up
## the stairs, up in the lift, and back out, in every building.
##   godot --headless --fixed-fps 60 --path . -s tests/test_waterfront.gd
## Add `-- BLD_Block_003 HERO_Tower` to try only those, `-- all` for all 57.

const ARRIVAL_STREET := Vector3(-66.0, 3.2, 84.0)

var district: Node3D
var table: Array = []

func load_district() -> void:
	Mission.calm = true
	if game:
		game.queue_free()
		await frames(2)
	game = load(Travel.WATERFRONT).instantiate()
	root.add_child(game)
	current_scene = game
	district = game
	await frames(6)
	player = game.player
	hud = game.hud
	pad = hud.controls
	pad.visible = true

func still() -> void:
	touch(0, Vector2.ZERO, false)

func place(at: Vector3) -> void:
	still()
	player.parkour.cancel()
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.health = 100
	player.reset_fall()
	district.stream(true)
	await frames(20)

## Walks, watching for arrival. True when the player gets there.
func walk_to(x: float, z: float, seconds := 8.0) -> bool:
	for i in int(seconds * 60.0):
		var off := Vector2(x - player.global_position.x, z - player.global_position.z)
		if off.length() < 0.22:
			still()
			await frames(6)
			return true
		player.look_yaw = atan2(-off.x, -off.y)
		if i % 12 == 0:
			stick(0, Vector2(0, -0.42 if off.length() > 0.8 else -0.25))
		await frames(1)
	still()
	await frames(6)
	return false

## The real button, under a real finger.
func press(id: String) -> void:
	await frames(3)
	if not pad.is_shown(id):
		check(false, "the %s button is on screen" % id)
		return
	touch(1, pad.centre_of(id), true)
	await frames(2)
	touch(1, pad.centre_of(id), false)
	await frames(1)

func door_test(record: Dictionary) -> Array:
	var door: Vector3 = record.door
	await place(Vector3(door.x, 3.25, door.z + 3.6))
	await frames(10)
	var shut_holds: bool = not await walk_to(door.x, door.z - 1.6, 4.0) and player.global_position.z > door.z - 0.2
	await place(Vector3(door.x, 3.25, door.z + 3.6))
	await frames(10)
	await walk_to(door.x, door.z + 1.6)
	await press("use")
	await frames(50)
	var went_in := await walk_to(door.x, door.z - 1.8)
	await frames(60)
	if not district.built[record.name].door.wanted:
		await press("use")
	await frames(50)
	var came_out := await walk_to(door.x, door.z + 3.6, 14.0)
	return [shut_holds, went_in, came_out]

## Up every flight from the ground floor. Returns how many floors were reached.
func climb(record: Dictionary) -> int:
	var core: AABB = record.stair
	var floors: Array = record.floors
	var front := core.position.z + StairCore.BACK + StairCore.RUN + StairCore.LIP
	var a := core.position.x + StairCore.LANE * 0.5
	var b := core.position.x + core.size.x - StairCore.LANE * 0.5
	var back := core.position.z + StairCore.BACK * 0.5
	await place(Vector3(a, floors[0] + 0.05, front + 0.7))
	var reached := 0
	for f in floors.size() - 1:
		var ok := await walk_to(a, back, 9.0) and await walk_to(b, back, 5.0) and await walk_to(b, front + 0.6, 9.0)
		if not ok or absf(player.global_position.y - floors[f + 1]) > 0.35:
			break
		reached += 1
		if f < floors.size() - 2:
			await walk_to(a, front + 0.6, 5.0)
	return reached

## Calls each lift, rides it to the top, steps out, and rides back.
func ride(record: Dictionary) -> Array:
	var results := []
	var lifts: Array = district.built[record.name].lifts
	var floors: Array = record.floors
	for lift: Lift in lifts:
		var x := lift.car.position.x
		var out := lift.shaft.end.z + 0.7
		await place(Vector3(x, floors[0] + 0.05, out))
		await press("use")
		await frames(80)
		var opened: bool = lift.doors[0].open_amount > 0.9
		var boarded := await walk_to(x, lift.car.position.z, 5.0) and lift.holds(player.global_position)
		var top: int = floors.size() - 1
		for i in top:
			await press("floor_up")
		await press("use")
		var waited := 0
		while waited < 2400 and (lift.at_floor != top or lift.doors[top].open_amount < 0.9):
			await frames(1)
			waited += 1
		if lift.at_floor != top or absf(player.global_position.y - floors[top]) >= 0.2:
			print("    lift at ", lift.at_floor, "/", top, " target ", lift.target, " car ", lift.car.position, " player ", player.global_position, " waited ", waited, " holds ", lift.holds(player.global_position), " usable ", district.usable)
		var up: bool = lift.at_floor == top and absf(player.global_position.y - floors[top]) < 0.2
		var stepped := await walk_to(x, out, 5.0) and absf(player.global_position.y - floors[top]) < 0.35
		await walk_to(x, lift.car.position.z, 5.0)
		for i in top:
			await press("floor_down")
		await press("use")
		waited = 0
		while waited < 2400 and (lift.at_floor != 0 or lift.doors[0].open_amount < 0.9):
			await frames(1)
			waited += 1
		var down: bool = lift.at_floor == 0 and absf(player.global_position.y - floors[0]) < 0.3
		results.append([opened, boarded, up, stepped, down and await walk_to(x, out, 5.0)])
	return results

## The navigation map is rebuilt on its own thread, so wait in real time.
func synced(map: RID) -> void:
	var before := NavigationServer3D.map_get_iteration_id(map)
	var start := Time.get_ticks_msec()
	while NavigationServer3D.map_get_iteration_id(map) == before and Time.get_ticks_msec() - start < 2000:
		await frames(1)
		OS.delay_msec(5)

## Is there a route from the street to each upper floor, and none while the
## door is shut? Returns the floors reached and whether the shut door holds.
func routes(record: Dictionary) -> Array:
	var link: NavigationLink3D = district.doorways[record.name]
	var door: Vector3 = record.door
	var core: AABB = record.stair
	var map := district.get_world_3d().navigation_map
	var from := Vector3(door.x, district.GROUND, door.z + 6.0)
	var goal := func(level: float) -> Vector3:
		return Vector3(core.position.x + core.size.x - StairCore.LANE * 0.5, level, core.position.z + StairCore.BACK + StairCore.RUN + StairCore.LIP + 0.6)
	var reaches := func(to: Vector3) -> bool:
		var path := NavigationServer3D.map_get_path(map, from, to, true)
		return not path.is_empty() and Vector2(path[-1].x - to.x, path[-1].z - to.z).length() < 0.8 and absf(path[-1].y - to.y) < 0.6
	# Otherwise the district keeps the link in step with the real door.
	district.set_physics_process(false)
	link.enabled = false
	await synced(map)
	var shut: bool = not reaches.call(goal.call(record.floors[0]))
	link.enabled = true
	await synced(map)
	var reached := 0
	for f in record.floors.size():
		if reaches.call(goal.call(record.floors[f])):
			reached += 1
	link.enabled = false
	district.set_physics_process(true)
	return [reached, shut]

## On foot along that route, from the street to the foot of the stairs.
func door_to_stairs(record: Dictionary) -> bool:
	var door: Vector3 = record.door
	var core: AABB = record.stair
	var link: NavigationLink3D = district.doorways[record.name]
	var map := district.get_world_3d().navigation_map
	var from := Vector3(door.x, 3.25, door.z + 3.6)
	var to := Vector3(core.position.x + core.size.x - StairCore.LANE * 0.5, record.floors[0], core.position.z + StairCore.BACK + StairCore.RUN + StairCore.LIP + 0.6)
	await place(from)
	await walk_to(door.x, door.z + 1.6)
	await press("use")
	await frames(60)
	district.set_physics_process(false)
	link.enabled = true
	await synced(map)
	var path := NavigationServer3D.map_get_path(map, from, to, true)
	district.set_physics_process(true)
	for point: Vector3 in path:
		if not await walk_to(point.x, point.z, 14.0):
			print("    stopped at ", player.global_position, " heading for ", point)
			return false
	return Vector2(to.x - player.global_position.x, to.z - player.global_position.z).length() < 0.8

func _run() -> void:
	root.size = Vector2i(1280, 720)
	var wanted: Array = OS.get_cmdline_user_args()
	Travel.destination = ""
	Travel.carried = {}
	await load_district()

	var map := district.get_world_3d().navigation_map
	var waited := Time.get_ticks_msec()
	while NavigationServer3D.map_get_closest_point(map, ARRIVAL_STREET) == Vector3.ZERO and Time.get_ticks_msec() - waited < 60000:
		await frames(1)
		OS.delay_msec(10)
	print("\n== The district ==")
	check(Time.get_ticks_msec() - waited < 5000, "the navigation map is ready quickly", "%d ms" % (Time.get_ticks_msec() - waited))
	var street := NavigationServer3D.map_get_path(map, ARRIVAL_STREET, Vector3(150.0, 3.2, 84.0), true)
	check(not street.is_empty() and street[-1].distance_to(Vector3(150.0, 3.2, 84.0)) < 1.5, "there is a route along the streets, tile to tile", "%d points, ends %s" % [street.size(), str(street[-1] if not street.is_empty() else null)])
	await frames(90)
	check(player.is_on_floor() and absf(player.global_position.y - district.GROUND) < 0.2, "he arrives standing on the ground", "y %.2f" % player.global_position.y)
	check(district.layout.buildings.size() == 58, "every building is known", "%d" % district.layout.buildings.size())
	var from := player.global_position
	stick(0, Vector2(0, -1))
	player.look_yaw = -PI * 0.5
	await frames(90)
	still()
	check(player.global_position.distance_to(from) > 4.0 and player.is_on_floor(), "and can run along the street", "%.1f m" % player.global_position.distance_to(from))

	var records: Array = district.layout.buildings.filter(func(r): return r.name != "BLD_Block")
	if wanted.is_empty():
		wanted = ["BLD_Block_003", "HERO_Tower"]
	if wanted != ["all"]:
		records = records.filter(func(r): return wanted.has(r.name))
	for record: Dictionary in records:
		print("\n== ", record.name, " ==")
		var door := await door_test(record)
		check(door[0], "the shut door stops him")
		check(door[1], "open, he walks in", "at %s, door %s" % [str(player.global_position.snapped(Vector3.ONE * 0.1)), str(record.door.snapped(Vector3.ONE * 0.1))])
		check(door[2], "and walks back out")
		var flights: int = record.floors.size() - 1
		var reached := await climb(record)
		check(reached == flights, "climbs every flight", "%d of %d, at %s" % [reached, flights, str(player.global_position.snapped(Vector3.ONE * 0.1))])
		var rides := []
		if not record.lifts.is_empty():
			rides = await ride(record)
			for i in rides.size():
				check(rides[i] == [true, true, true, true, true], "lift %d: opens, boards, rides up, steps out, comes down" % (i + 1), str(rides[i]))
		var nav := await routes(record)
		check(nav[1], "no route in while the door is shut")
		check(nav[0] == record.floors.size(), "a route from the street to every floor", "%d of %d" % [nav[0], record.floors.size()])
		var walked := await door_to_stairs(record)
		check(walked, "walks from the door to the stairs")
		table.append({"name": record.name, "to_stairs": walked, "nav_floors": nav[0], "door_shut": door[0], "in": door[1], "out": door[2], "flights": flights, "reached": reached, "lifts": rides})
	if not table.is_empty():
		FileAccess.open("user://waterfront_results.json", FileAccess.WRITE).store_string(JSON.stringify(table))
	print("\n%d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)
