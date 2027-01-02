extends SceneTree
## Squad behaviour of the raiders: falling back, reloading in cover, flanking.

var passed := 0
var failed := 0

func check(ok: bool, text: String) -> void:
	if ok:
		passed += 1
		print("  ok  ", text)
	else:
		failed += 1
		print("FAIL  ", text)

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func _initialize() -> void:
	_run()

func _run() -> void:
	Progress.forget()
	Travel.destination = ""
	Travel.carried = {}
	change_scene_to_file(Travel.HOME)
	await frames(30)
	var world: Node3D = current_scene
	var player: UrbanPlayer = world.player
	var squad: Array = world.enemies.filter(func(e: RaiderAI): return not e.is_boss)
	var a: RaiderAI = squad[0]
	var b: RaiderAI = squad[1]
	for e: RaiderAI in world.enemies:
		if e != a and e != b:
			e.process_mode = Node.PROCESS_MODE_DISABLED
			e.state = RaiderAI.State.DEAD
	player.global_position = Vector3(0, 0.2, -8)
	a.global_position = Vector3(0, 0.1, -22)
	b.global_position = Vector3(1.5, 0.1, -38)
	await frames(5)
	var calls: Array[String] = []
	player.combat_call.connect(func(text: String): calls.append(text))

	a.alert_to(player.global_position)
	b.alert_to(player.global_position)
	var flanked := false
	var widest := 0.0
	for i in 480:
		player.health = 100
		await physics_frame
		if a.flanking or b.flanking:
			flanked = true
			var who: RaiderAI = a if a.flanking else b
			widest = maxf(widest, absf(who.global_position.x - player.global_position.x))
			if i % 60 == 0:
				print("    flank at ", who.global_position, " to ", who._destination)
	check(flanked, "one of two raiders goes round the side")
	check(widest > 4.0, "and gets well off the straight line (%.1f m)" % widest)
	check(not (a.flanking and b.flanking), "never both at once")
	check(calls.size() > 0, "the squad shouts and the operator hears it")

	a.alert_to(player.global_position)
	var before := a.global_position.distance_to(player.global_position)
	a.take_damage(70, player.global_position)
	check(a.fell_back, "a badly hurt raider decides to fall back")
	check(a.last_call.contains("FALLING BACK"), "and says so")
	var farthest := before
	for i in 360:
		player.health = 100
		await physics_frame
		if a.state == RaiderAI.State.COMBAT:
			farthest = maxf(farthest, a.global_position.distance_to(player.global_position))
	check(farthest > before + 1.5, "he moves away (%.1f m to %.1f m)" % [before, farthest])

	b.alert_to(player.global_position)
	b.flanking = false
	b._has_cover = false
	b._rounds = 1
	b._burst = 1
	b._cover_time = 5.0
	b._fire_round()
	check(b._reload > 0.0 and b._cover_time <= 0.0, "emptying the magazine in the open means a new plan")
	check(b.last_call.contains("RELOADING"), "and a call for cover")

	Progress.forget()
	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
