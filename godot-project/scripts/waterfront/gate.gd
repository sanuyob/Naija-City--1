extends Node3D
class_name DistrictGate
## A road arch. Walking or driving through it leads to the other district.

var player: UrbanPlayer
var leads_to := ""
var title := ""
var _armed := false
## Shut until something is done; `title` then says what.
var locked := false
var _signs: Array[Label3D] = []

func _ready() -> void:
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.08, 0.35, 0.4)
	for part: Array in [[Vector3(-5.2, 2.6, 0), Vector3(0.7, 5.2, 0.7)], [Vector3(5.2, 2.6, 0), Vector3(0.7, 5.2, 0.7)], [Vector3(0, 5.5, 0), Vector3(11.8, 1.1, 0.5)]]:
		var mesh := MeshInstance3D.new()
		mesh.mesh = BoxMesh.new()
		mesh.mesh.size = part[1]
		mesh.material_override = steel
		mesh.position = part[0]
		add_child(mesh)
		if part[1].y > 2.0:
			var body := StaticBody3D.new()
			var shape := CollisionShape3D.new()
			shape.shape = BoxShape3D.new()
			shape.shape.size = part[1]
			body.position = part[0]
			body.add_child(shape)
			add_child(body)
	for side: float in [0.27, -0.27]:
		var label := Label3D.new()
		label.text = title
		label.font_size = 130
		label.position = Vector3(0, 5.5, side)
		label.rotation.y = 0.0 if side > 0.0 else PI
		add_child(label)
		_signs.append(label)

func open_up(name_of: String) -> void:
	locked = false
	title = name_of
	for label in _signs:
		label.text = name_of

func _physics_process(_delta: float) -> void:
	if not is_instance_valid(player):
		return
	var at := to_local(player.vehicle.global_position if player.is_driving else player.global_position)
	var under := absf(at.x) < 4.6 and absf(at.z) < 1.0 and absf(at.y) < 4.0
	# Not until they have been clear of it once, so an arrival is not sent back.
	if not under:
		_armed = _armed or absf(at.z) > 3.0
	elif _armed and not locked:
		_armed = false
		Travel.go(player, leads_to)
