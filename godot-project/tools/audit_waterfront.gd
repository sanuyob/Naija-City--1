extends SceneTree
## Measures the imported Lagos waterfront: sizes, what it costs to draw, and
## whether the player's capsule can get into each building and stand at its
## floor markers, with plain triangle-mesh collision made from the art.
##   godot --headless --path . -s tools/audit_waterfront.gd -- out.json

const RADIUS := 0.34
const HEIGHT := 1.82

var scene: Node3D
var meshes: Array = []
var shapes: Dictionary = {}

func _init() -> void:
	_run.call_deferred()

func box_of(node: MeshInstance3D) -> AABB:
	return node.global_transform * node.get_aabb()

## Static trimesh bodies for every mesh that reaches into this box.
func collide(area: AABB) -> Node3D:
	var holder := Node3D.new()
	root.add_child(holder)
	for entry in meshes:
		if not area.intersects(entry.box):
			continue
		var node: MeshInstance3D = entry.node
		if not shapes.has(node.mesh):
			var made: ConcavePolygonShape3D = node.mesh.create_trimesh_shape()
			if made:
				made.backface_collision = true
			shapes[node.mesh] = made
		if shapes[node.mesh] == null:
			continue
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = shapes[node.mesh]
		body.add_child(shape)
		holder.add_child(body)
		body.global_transform = node.global_transform
		body.set_meta("mesh", String(node.name))
	return holder

func capsule() -> CapsuleShape3D:
	var shape := CapsuleShape3D.new()
	shape.radius = RADIUS
	shape.height = HEIGHT
	return shape

func query_at(feet: Vector3) -> PhysicsShapeQueryParameters3D:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule()
	query.transform = Transform3D(Basis(), feet + Vector3.UP * HEIGHT * 0.5)
	return query

func space() -> PhysicsDirectSpaceState3D:
	return root.world_3d.direct_space_state

func floor_under(point: Vector3, reach := 3.0) -> Variant:
	var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.6, point + Vector3.DOWN * reach)
	var hit := space().intersect_ray(ray)
	return hit.position if hit else null

func blockers(query: PhysicsShapeQueryParameters3D) -> Array:
	var names: Array = []
	for hit in space().intersect_shape(query, 8):
		names.append(hit.collider.get_meta("mesh"))
	return names

## Walking the capsule level from one point to another, lifted a step clear of
## the floor. Returns the names of what is in the way, or nothing.
func walk(from: Vector3, to: Vector3) -> Array:
	var query := query_at(from + Vector3.UP * 0.3)
	var start := blockers(query)
	if not start.is_empty():
		return start
	query.motion = to - from
	var safe := space().cast_motion(query)
	if safe[1] >= 1.0:
		return []
	var there := query_at(from + Vector3.UP * 0.3 + query.motion * safe[1])
	there.margin = 0.02
	var names := blockers(there)
	return names if not names.is_empty() else ["?"]

func _run() -> void:
	scene = load("res://assets/environment/LagosWaterfront_v41.glb").instantiate()
	root.add_child(scene)
	await process_frame
	var total := AABB()
	var triangles := 0
	var surfaces := 0
	var unique := {}
	var lights: int = scene.find_children("*", "Light3D", true, false).size()
	for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var box := box_of(node)
		total = box if meshes.is_empty() else total.merge(box)
		meshes.append({"node": node, "box": box})
		unique[node.mesh] = true
		surfaces += node.mesh.get_surface_count()
		for i in node.mesh.get_surface_count():
			var arrays := node.mesh.surface_get_arrays(i)
			var indices = arrays[Mesh.ARRAY_INDEX]
			triangles += (indices.size() if indices != null and not indices.is_empty() else arrays[Mesh.ARRAY_VERTEX].size()) / 3
	var out := {"meshes": meshes.size(), "unique_meshes": unique.size(), "surfaces": surfaces, "triangles": triangles,
		"lights": lights, "min": total.position, "max": total.end, "buildings": []}

	var nodes := {}
	for node: Node in scene.find_children("*", "", true, false):
		nodes[String(node.name)] = node
	var names: Array = []
	for name: String in nodes:
		if nodes[name] is MeshInstance3D and (name == "BLD_Block" or name == "HERO_Tower"
				or (name.begins_with("BLD_Block_") or name.begins_with("HERO_Tower_")) and name.get_slice("_", 2).is_valid_int()):
			names.append(name)
	names.sort()
	for name: String in names:
		var shell: AABB = box_of(nodes[name])
		var holder := collide(shell.grow(4.0))
		await physics_frame
		await physics_frame
		var entry: Node3D = nodes.get("NAV_ENTRY_INSIDE_" + name, nodes.get("INT_ENTRY_" + name))
		var record := {"name": name, "size": shell.size, "at": shell.get_center(), "base": shell.position.y}
		var markers: Array = []
		var floors := {}
		var no_floor := 0
		var cramped := 0
		var cramped_by := {}
		var kinds := {}
		var suffix := name + "_F"
		for other: String in nodes:
			if not other.begins_with("NAV_") or other.find(suffix) < 0:
				continue
			# BLD_Block_F00 is the first building's own, not every block's.
			markers.append(nodes[other])
		for marker: Node3D in markers:
			var ground: Variant = floor_under(marker.global_position)
			if ground == null:
				no_floor += 1
				continue
			floors[snappedf(ground.y, 0.5)] = true
			var inside := blockers(query_at(ground + Vector3.UP * 0.12))
			var kind: String = String(marker.name).get_slice("_" + name, 0)
			var tally: Array = kinds.get_or_add(kind, [0, 0])
			tally[0] += 1
			tally[1] += int(not inside.is_empty())
			if not inside.is_empty():
				cramped += 1
				for what: String in inside:
					cramped_by[what] = int(cramped_by.get(what, 0)) + 1
		record.markers = markers.size()
		record.no_floor = no_floor
		record.cramped = cramped
		record.cramped_by = cramped_by
		record.by_marker = kinds
		record.floor_heights = floors.keys()
		if entry:
			var inside := entry.global_position
			# The doors all face +Z here (Blender's -Y).
			var outside := Vector3(inside.x, inside.y, shell.end.z + 1.0)
			var ground_in: Variant = floor_under(inside)
			var ground_out: Variant = floor_under(outside, 8.0)
			record.entry = inside
			record.floor_in = ground_in.y if ground_in != null else null
			record.floor_out = ground_out.y if ground_out != null else null
			var level: float = maxf(record.floor_in if record.floor_in != null else inside.y, record.floor_out if record.floor_out != null else -100.0)
			record.door_blocked_by = walk(Vector3(outside.x, level, outside.z), Vector3(inside.x, level, inside.z))
		out.buildings.append(record)
		holder.free()
		print(name, " markers ", record.markers, " no floor ", no_floor, " cramped ", cramped, " door ", record.get("door_blocked_by", "no entry marker"))
	var path: String = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "user://waterfront.json"
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(out, "\t"))
	print("done ", names.size(), " buildings; ", out.meshes, " meshes, ", out.surfaces, " surfaces, ", triangles, " triangles, lights ", lights, " bounds ", total)
	quit()
