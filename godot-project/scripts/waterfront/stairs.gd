extends RefCounted
class_name StairCore
## A switchback stair that fits a 3.1 x 5.2 m core: two lanes, a half landing at
## the back, and the floor itself as the landing at the front. People see steps;
## the body walks a ramp.

const LANE := 1.5
const BACK := 1.2
const RUN := 2.3
## Level walking at the top of a flight, so the floor's edge is never met on the
## slope, where a body stubs on it.
const LIP := 0.3
const STEPS := 8

## floors: heights of the floor tops, lowest first. core: the stair's box.
static func build(core: AABB, floors: Array, look: Material) -> Node3D:
	var root := Node3D.new()
	var solid := PackedVector3Array()
	var seen := SurfaceTool.new()
	seen.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x0 := core.position.x
	var z0 := core.position.z
	var front := z0 + BACK + RUN
	var edge := front + LIP
	var lane_a := x0
	var lane_b := x0 + core.size.x - LANE
	for f in floors.size() - 1:
		var low: float = floors[f]
		var rise: float = (floors[f + 1] - low) * 0.5
		# Up and back in one lane, turn, up and forward in the other.
		_ramp(solid, lane_a, front, low, z0 + BACK, low + rise)
		_ramp(solid, lane_b, z0 + BACK, low + rise, front, low + rise * 2.0)
		var top_step := AABB(Vector3(lane_b, low + rise * 2.0 - 0.14, front), Vector3(LANE, 0.14, LIP))
		_box(solid, top_step)
		_box_mesh(seen, top_step)
		# And at its foot, where the floor's opening would leave a slot.
		var foot := AABB(Vector3(lane_a, low - 0.14, front), Vector3(LANE, 0.14, LIP))
		if f > 0:
			_box(solid, foot)
			_box_mesh(seen, foot)
		var landing := AABB(Vector3(x0, low + rise - 0.16, z0), Vector3(core.size.x, 0.16, BACK))
		_box(solid, landing)
		_box_mesh(seen, landing)
		for i in STEPS:
			var run := RUN / STEPS
			var up := rise / STEPS
			_box_mesh(seen, AABB(Vector3(lane_a, low + up * (i + 1) - 0.14, front - run * (i + 1)), Vector3(LANE, 0.14, run)))
			_box_mesh(seen, AABB(Vector3(lane_b, low + rise + up * (i + 1) - 0.14, z0 + BACK + run * i), Vector3(LANE, 0.14, run)))
	var bottom: float = floors[0]
	var top: float = floors[-1]
	# The wall between the lanes, and the rail at the top where one lane ends.
	var spine := AABB(Vector3(x0 + LANE, bottom, z0 + BACK), Vector3(core.size.x - LANE * 2.0, top - bottom + 1.0, RUN))
	_box(solid, spine)
	_box_mesh(seen, spine)
	var rail := AABB(Vector3(lane_a, top, edge - 0.08), Vector3(LANE, 1.05, 0.08))
	_box(solid, rail)
	_box_mesh(seen, rail)

	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var faces := ConcavePolygonShape3D.new()
	faces.backface_collision = true
	faces.set_faces(solid)
	shape.shape = faces
	body.add_child(shape)
	root.add_child(body)
	seen.generate_normals()
	var mesh := MeshInstance3D.new()
	mesh.mesh = seen.commit()
	mesh.material_override = look
	root.add_child(mesh)
	return root

static func _ramp(into: PackedVector3Array, x: float, z_from: float, y_from: float, z_to: float, y_to: float) -> void:
	var a := Vector3(x, y_from, z_from)
	var b := Vector3(x + LANE, y_from, z_from)
	var c := Vector3(x + LANE, y_to, z_to)
	var d := Vector3(x, y_to, z_to)
	into.append_array([a, b, c, a, c, d])

static func _corners(box: AABB) -> Array:
	var found := []
	for i in 8:
		found.append(box.position + box.size * Vector3(i & 1, (i >> 1) & 1, (i >> 2) & 1))
	return found

const FACES := [[0, 1, 3, 2], [5, 4, 6, 7], [4, 0, 2, 6], [1, 5, 7, 3], [2, 3, 7, 6], [4, 5, 1, 0]]

static func _box(into: PackedVector3Array, box: AABB) -> void:
	var p := _corners(box)
	for f: Array in FACES:
		into.append_array([p[f[0]], p[f[1]], p[f[2]], p[f[0]], p[f[2]], p[f[3]]])

static func _box_mesh(tool: SurfaceTool, box: AABB) -> void:
	var faces := PackedVector3Array()
	_box(faces, box)
	for i in range(0, faces.size(), 3):
		var out := (faces[i] + faces[i + 1] + faces[i + 2]) / 3.0 - box.get_center()
		var n := (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i])
		# Godot's front faces wind clockwise.
		var order := [0, 1, 2] if n.dot(out) > 0.0 else [0, 2, 1]
		tool.set_smooth_group(-1)
		for j: int in order:
			tool.add_vertex(faces[i + j])
