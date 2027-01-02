extends RefCounted
class_name Effects
## Short-lived combat effects and synthesised sounds (no audio files needed).

static var _sounds: Dictionary = {}

static func _expire(node: Node, seconds: float) -> void:
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = seconds
	timer.autostart = true
	timer.timeout.connect(node.queue_free)
	node.add_child(timer)

static func muzzle_flash(muzzle: Node3D, tint: Color) -> void:
	var flash := Node3D.new()
	muzzle.add_child(flash)
	for i in 3:
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.21, 0.035, 0.05) if i < 2 else Vector3(0.05, 0.05, 0.24)
		var blade := MeshInstance3D.new()
		blade.mesh = mesh
		blade.material_override = Projectile.glow_material(tint, 0.95)
		blade.position.z = 0.07
		blade.rotation.z = i * PI * 0.5 + randf()
		flash.add_child(blade)
	# A new light makes slow phones stutter while shaders are built.
	if not Quality.low:
		var light := OmniLight3D.new()
		light.light_color = tint
		light.light_energy = 2.5
		light.omni_range = 4.5
		flash.add_child(light)
	_expire(flash, 0.06)

## What a bullet throws up, by what it struck: colour, speed, size, how many.
const SURFACES := {
	"": [Color(1.0, 0.72, 0.3), 4.5, 0.035, 14, true],
	"body": [Color(1.0, 0.12, 0.08), 3.5, 0.035, 12, true],
	"concrete": [Color(0.72, 0.7, 0.66), 2.6, 0.06, 12, false],
	"brick": [Color(0.72, 0.32, 0.2), 2.6, 0.06, 12, false],
	"wood": [Color(0.55, 0.36, 0.18), 3.2, 0.05, 10, false],
	"metal": [Color(1.0, 0.85, 0.45), 6.5, 0.025, 14, true],
}
## Bursts and bullet marks are reused, oldest first, to spare slow phones.
const BURSTS := 8
const MARKS := 24
static var _bursts: Dictionary = {}
static var _marks: Array = []
static var _mark_next := 0

static func impact(parent: Node, point: Vector3, normal: Vector3, is_body: bool, surface := "") -> void:
	var kind := "body" if is_body else surface if SURFACES.has(surface) else "concrete"
	var sparks := _burst(parent, kind)
	sparks.global_position = point + normal * 0.03
	sparks.direction = normal
	sparks.restart()
	sparks.emitting = true
	if not is_body and surface != "":
		_mark(parent, point, normal, kind)

static func _burst(parent: Node, kind: String) -> CPUParticles3D:
	var pool: Array = _bursts.get(kind, [])
	pool = pool.filter(func(n): return is_instance_valid(n) and n.get_parent() == parent)
	_bursts[kind] = pool
	if pool.size() >= BURSTS:
		var oldest: CPUParticles3D = pool.pop_front()
		pool.append(oldest)
		return oldest
	var style: Array = SURFACES[kind]
	var sparks := CPUParticles3D.new()
	sparks.one_shot = true
	sparks.emitting = false
	sparks.explosiveness = 0.95
	sparks.amount = int(style[3]) / (2 if Quality.low else 1)
	sparks.lifetime = 0.35 if style[4] else 0.5
	sparks.spread = 50.0
	sparks.initial_velocity_min = float(style[1]) * 0.35
	sparks.initial_velocity_max = style[1]
	sparks.gravity = Vector3(0, -9.0 if style[4] else -5.0, 0)
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * float(style[2])
	var paint := StandardMaterial3D.new()
	paint.albedo_color = style[0]
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = paint
	sparks.mesh = mesh
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(sparks)
	pool.append(sparks)
	return sparks

static func _mark(parent: Node, point: Vector3, normal: Vector3, kind: String) -> void:
	_marks = _marks.filter(func(n): return is_instance_valid(n) and n.get_parent() == parent)
	var mark: MeshInstance3D
	if _marks.size() < MARKS:
		mark = MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * 0.11
		mark.mesh = quad
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mark)
		_marks.append(mark)
	else:
		_mark_next = (_mark_next + 1) % MARKS
		mark = _marks[_mark_next]
	mark.material_override = Projectile.glow_material(Color(0, 0, 0), 1.0) if kind != "metal" else Projectile.glow_material(Color(0.8, 0.82, 0.85), 0.8)
	if kind != "metal":
		mark.material_override = _hole_material()
	var up := Vector3.UP if absf(normal.y) < 0.95 else Vector3.RIGHT
	mark.global_transform = Transform3D(Basis.looking_at(-normal, up), point + normal * 0.012)

static var _hole: StandardMaterial3D

static func _hole_material() -> StandardMaterial3D:
	if _hole == null:
		_hole = StandardMaterial3D.new()
		_hole.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_hole.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_hole.albedo_color = Color(0.05, 0.04, 0.035, 0.8)
	return _hole

## The synthesised sound of that name, for players that are reused.
static func stream(kind: String) -> AudioStreamWAV:
	return _synth(kind)

static func _synth(kind: String) -> AudioStreamWAV:
	if _sounds.has(kind):
		return _sounds[kind]
	var rate := 22050
	var seconds: float = {"shot": 0.18, "click": 0.05, "ping": 0.35, "hit": 0.07, "crit": 0.12, "kill": 0.28, "punch": 0.14, "block": 0.09, "horn": 0.45}[kind]
	var count := int(rate * seconds)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	var low := 0.0
	for i in count:
		var t := float(i) / rate
		var fade := 1.0 - float(i) / count
		var sample := 0.0
		if kind == "shot":
			low = lerpf(low, rng.randf_range(-1.0, 1.0), 0.35)
			sample = (low * 0.8 + sin(TAU * 90.0 * t) * 0.35) * pow(fade, 3.0)
		elif kind == "ping":
			sample = sin(TAU * (880.0 + 660.0 * t / seconds) * t) * 0.4 * fade
		elif kind == "punch":
			low = lerpf(low, rng.randf_range(-1.0, 1.0), 0.18)
			sample = (low * 0.9 + sin(TAU * (130.0 - 500.0 * t) * t) * 0.8) * pow(fade, 2.5)
		elif kind == "block":
			low = lerpf(low, rng.randf_range(-1.0, 1.0), 0.6)
			sample = (low * 0.5 + sin(TAU * 420.0 * t) * 0.3) * pow(fade, 4.0)
		elif kind == "crit":
			sample = (sin(TAU * 2300.0 * t) + sin(TAU * 3450.0 * t) * 0.6) * 0.28 * pow(fade, 2.0)
		elif kind == "kill":
			# Two falling notes over a thud.
			var note := 1050.0 if t < 0.09 else 700.0
			sample = sin(TAU * note * t) * 0.32 * pow(fade, 1.2) + sin(TAU * (150.0 - 250.0 * t) * t) * 0.5 * pow(fade, 3.0)
		elif kind == "horn":
			# Two reeds a little apart, square enough to carry.
			sample = (signf(sin(TAU * 420.0 * t)) + signf(sin(TAU * 525.0 * t))) * 0.22 * minf(1.0, minf(t * 60.0, fade * 8.0))
		elif kind == "hit":
			sample = sin(TAU * 1500.0 * t) * 0.35 * fade
		else:
			sample = rng.randf_range(-1.0, 1.0) * 0.35 * pow(fade, 6.0)
		data.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 32000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = data
	_sounds[kind] = stream
	return stream

static func sound(parent: Node, kind: String, at: Vector3, volume_db := 0.0) -> void:
	var player := AudioStreamPlayer3D.new()
	player.stream = _synth(kind)
	player.volume_db = volume_db
	player.unit_size = 14.0
	player.pitch_scale = randf_range(0.94, 1.06)
	parent.add_child(player)
	player.global_position = at
	player.play()
	_expire(player, 0.6)
