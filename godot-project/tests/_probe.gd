extends SceneTree
var game
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	root.size = Vector2i(1280, 576)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	for i in 30: await process_frame
	var views := {"spawn": [game.player.global_position, 0.0], "yard": [Vector3(0,0,27), PI], "north": [Vector3(0,0,-5), 0.0], "side": [Vector3(0,0,20), PI/2]}
	var meshes: int = game.find_children("*", "MeshInstance3D", true, false).size()
	print("mesh instances ", meshes, "  omni ", game.find_children("*", "OmniLight3D", true, false).size(), "  labels ", game.find_children("*","Label3D",true,false).size())
	for n in views:
		game.player.global_position = views[n][0]
		game.player.look_yaw = views[n][1]
		for i in 40: await process_frame
		var t0 := Time.get_ticks_usec()
		for i in 60: await process_frame
		var ms := (Time.get_ticks_usec() - t0) / 60000.0
		print("%s draws=%d objects=%d tris=%d vram=%.0fMB  frame=%.1fms" % [n, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1e6, ms])
		if OS.get_cmdline_user_args().size() > 0:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("/home/claude/perf/%s_%s.png" % [OS.get_cmdline_user_args()[0], n])
	quit()
