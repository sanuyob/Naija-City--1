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

static func impact(parent: Node, point: Vector3, normal: Vector3, is_body: bool) -> void:
	var sparks := CPUParticles3D.new()
	sparks.one_shot = true
	sparks.explosiveness = 0.95
	sparks.amount = 6 if Quality.low else 14
	sparks.lifetime = 0.35
	sparks.direction = normal
	sparks.spread = 50.0
	sparks.initial_velocity_min = 1.5
	sparks.initial_velocity_max = 4.5
	sparks.gravity = Vector3(0, -9.0, 0)
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 0.035
	mesh.material = Projectile.glow_material(Color(1.0, 0.12, 0.08) if is_body else Color(1.0, 0.72, 0.3), 1.0)
	sparks.mesh = mesh
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(sparks)
	sparks.global_position = point + normal * 0.03
	sparks.emitting = true
	_expire(sparks, 0.6)

static func _synth(kind: String) -> AudioStreamWAV:
	if _sounds.has(kind):
		return _sounds[kind]
	var rate := 22050
	var seconds: float = {"shot": 0.18, "click": 0.05, "ping": 0.35, "hit": 0.07, "punch": 0.14, "block": 0.09}[kind]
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
