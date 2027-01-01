extends CanvasLayer
## Development-only performance readout. Removes itself from release builds.

const SAMPLES := 600
const SPIKE_MS := 100.0

var _label: Label
var _times := PackedFloat32Array()
var _next := 0
var _last := 0
var _since := 0.0

func _ready() -> void:
	if not OS.is_debug_build() or DisplayServer.get_name() == "headless":
		queue_free()
		return
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS
	_label = Label.new()
	_label.position = Vector2(420, 8)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 15)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 4)
	add_child(_label)

func _process(delta: float) -> void:
	if _label == null:
		return
	var now := Time.get_ticks_usec()
	if _last > 0:
		var ms := (now - _last) / 1000.0
		if _times.size() < SAMPLES:
			_times.append(ms)
		else:
			_times[_next] = ms
			_next = (_next + 1) % SAMPLES
		# Spikes also go to the log, for reading over adb logcat.
		if ms > SPIKE_MS:
			print("PERF spike %.0f ms at %.1f s" % [ms, now / 1000000.0])
	_last = now
	_since += delta
	if _since >= 0.5 and not _times.is_empty():
		_since = 0.0
		_refresh()

func _refresh() -> void:
	var sorted := _times.duplicate()
	sorted.sort()
	var total := 0.0
	for ms in sorted:
		total += ms
	var average := total / sorted.size()
	var slow_count := maxi(1, sorted.size() / 100)
	var slow := 0.0
	for i in slow_count:
		slow += sorted[sorted.size() - 1 - i]
	slow /= slow_count

	var enemies := 0
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy.state != RaiderAI.State.DEAD:
			enemies += 1
	var pedestrians := get_tree().get_nodes_in_group("pedestrians").size()

	var district := "-"
	var buildings := 0
	var scene := get_tree().current_scene
	if scene != null:
		district = scene.scene_file_path.get_file().get_basename()
		var built = scene.get("built")
		if built is Dictionary:
			buildings = built.size()

	_label.text = "\n".join([
		"FPS %d  avg %.1f ms  worst %.1f ms  1%% low %.0f fps" % [Engine.get_frames_per_second(), average, sorted[-1], 1000.0 / maxf(slow, 0.001)],
		"physics %.1f ms  active bodies %d" % [Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS)],
		"objects %d  draw calls %d  primitives %d" % [Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)],
		"memory %.0f MB  video %.0f MB  textures %.0f MB" % [Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0],
		"enemies %d  pedestrians %d" % [enemies, pedestrians],
		"district %s  buildings built %d" % [district, buildings],
	])
