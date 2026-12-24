extends Node3D
class_name HoloMap
## Wrist-projected 3D tactical map: a live miniature of the district floating in
## front of the operator, with a sweeping radar plane and tracked contacts.

const SCALE := 0.0165
const REACH := 46.0

var operator: UrbanPlayer
var drone: ReconDrone
## Array of {position: Vector3, size: Vector3} for the district's solid blocks.
var blocks: Array = []
var is_open := false

var _build := 0.0
var _time := 0.0
var _root: Node3D
var _model: Node3D
var _sweep: MeshInstance3D
var _cone: MeshInstance3D
var _title: Label3D
var _pips: Dictionary = {}
var _block_nodes: Array = []
var _materials: Array[ShaderMaterial] = []

func _ready() -> void:
	top_level = true
	_root = Node3D.new()
	add_child(_root)
	_model = Node3D.new()
	_root.add_child(_model)
	var cyan := Color(0.12, 0.8, 1.0)
	# A dark backing keeps the projection readable against a bright street.
	var shade := CylinderMesh.new()
	shade.top_radius = REACH * SCALE * 1.06
	shade.bottom_radius = REACH * SCALE * 1.06
	shade.height = 0.004
	shade.radial_segments = 48
	var dim := StandardMaterial3D.new()
	dim.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dim.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dim.albedo_color = Color(0.01, 0.07, 0.12, 0.72)
	dim.render_priority = 1
	_mesh(_root, shade, Vector3(0, -0.01, 0), dim)
	var disc := CylinderMesh.new()
	disc.top_radius = REACH * SCALE
	disc.bottom_radius = REACH * SCALE
	disc.height = 0.006
	disc.radial_segments = 48
	_mesh(_root, disc, Vector3.ZERO, _holo(cyan, 0.22))
	for i in [0.34, 0.67, 1.0]:
		var ring := TorusMesh.new()
		ring.inner_radius = REACH * SCALE * i - 0.006
		ring.outer_radius = REACH * SCALE * i
		ring.rings = 64
		ring.ring_segments = 4
		_mesh(_root, ring, Vector3(0, 0.006, 0), _holo(cyan, 0.9))
	var blade := PlaneMesh.new()
	blade.size = Vector2(REACH * SCALE, 0.05)
	blade.center_offset = Vector3(REACH * SCALE * 0.5, 0, 0)
	blade.orientation = PlaneMesh.FACE_Z
	_sweep = _mesh(_root, blade, Vector3(0, 0.03, 0), _holo(cyan, 0.8))
	var cone := CylinderMesh.new()
	cone.top_radius = REACH * SCALE
	cone.bottom_radius = 0.02
	cone.height = 0.3
	cone.cap_top = false
	cone.cap_bottom = false
	_cone = _mesh(_root, cone, Vector3(0, -0.15, 0), _holo(cyan, 0.1))
	for block in blocks:
		var box := BoxMesh.new()
		box.size = block.size * Vector3(1.0, 0.35, 1.0) * SCALE
		var node := _mesh(_model, box, block.position * Vector3(1.0, 0.35, 1.0) * SCALE, _holo(cyan, 0.2))
		_block_nodes.append([node, block.position])
	_title = Label3D.new()
	_title.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_title.no_depth_test = true
	_title.pixel_size = 0.0016
	_title.font_size = 40
	_title.outline_size = 8
	_title.modulate = Color(0.55, 0.97, 1.0)
	_title.position = Vector3(0, 0.34, -REACH * SCALE)
	_root.add_child(_title)
	visible = false

func _holo(tint: Color, strength: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/hologram.gdshader")
	material.set_shader_parameter("tint", tint)
	material.set_shader_parameter("strength", strength)
	material.render_priority = 2
	material.set_meta("strength", strength)
	_materials.append(material)
	return material

func _mesh(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = at
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance

func toggle() -> void:
	is_open = not is_open
	if is_open:
		Effects.sound(get_parent(), "ping", operator.global_position, -8.0)

func _pip(key: Object, tint: Color, radius: float) -> Node3D:
	if not _pips.has(key):
		var holder := Node3D.new()
		_root.add_child(holder)
		var gem := SphereMesh.new()
		gem.radius = radius
		gem.height = radius * 3.0
		gem.radial_segments = 4
		gem.rings = 1
		_mesh(holder, gem, Vector3(0, radius * 2.6, 0), _holo(tint, 1.0))
		var stem := CylinderMesh.new()
		stem.top_radius = 0.0025
		stem.bottom_radius = 0.0025
		stem.height = radius * 2.0
		_mesh(holder, stem, Vector3(0, radius, 0), _holo(tint, 0.9))
		_pips[key] = holder
	return _pips[key]

func _place(pip: Node3D, world: Vector3, centre: Vector3) -> void:
	var offset := world - centre
	var flat := Vector2(offset.x, offset.z).limit_length(REACH - 2.0)
	pip.position = Vector3(flat.x, 0.0, flat.y) * SCALE
	pip.visible = true

func _process(delta: float) -> void:
	_time += delta
	var wanted := 1.0 if is_open and operator.is_alive and not operator.is_driving and not drone.deployed else 0.0
	_build = move_toward(_build, wanted, delta * 2.8)
	visible = _build > 0.001
	if not visible:
		return
	# Projected into the operator's view, left of the crosshair, tipped to read.
	var view := operator.camera.get_camera_transform()
	var half := view.origin.distance_to(operator.global_position + Vector3.UP * 1.4)
	global_position = view * Vector3(-1.55, -0.28, -maxf(2.4, half - 0.4))
	global_transform.basis = Basis(Vector3.UP, operator.look_yaw) * Basis(Vector3.RIGHT, 0.5 + operator.look_pitch)
	var ease := ease(_build, 0.35)
	_root.scale = Vector3(ease, clampf(ease * 1.4 - 0.4, 0.02, 1.0), ease)
	for material in _materials:
		material.set_shader_parameter("build", _build)
	_sweep.rotation.y = -_time * 2.4

	var centre := operator.global_position
	centre.y = 0.0
	_model.position = -Vector3(centre.x, 0.0, centre.z) * SCALE
	for entry in _block_nodes:
		var offset: Vector3 = entry[1] - centre
		entry[0].visible = Vector2(offset.x, offset.z).length() < REACH
	for pip in _pips.values():
		pip.visible = false
	_place(_pip(operator, Color(0.3, 1.0, 0.4), 0.033), centre, centre)
	var known := 0
	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as RaiderAI
		if enemy.health > 0 and (enemy.tagged_time > 0.0 or enemy.sees_target):
			_place(_pip(enemy, Color(1.0, 0.22, 0.16), 0.045 if enemy.is_boss else 0.033), enemy.global_position, centre)
			known += 1
	_title.text = "TACTICAL HOLO-MAP\n%s" % ("%d HOSTILE%s TRACKED" % [known, "" if known == 1 else "S"] if known > 0 else "NO CONTACTS - SCAN WITH DRONE")
