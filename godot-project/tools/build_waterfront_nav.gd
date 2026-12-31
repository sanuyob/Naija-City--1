extends SceneTree
## Bakes navigation from the collision that build_waterfront.gd made, so people
## walk only where the player can.
##   godot --headless --path . -s tools/build_waterfront_nav.gd

const OUT := "res://data/waterfront/nav.res"
const GROUND := 3.18

func _init() -> void:
	_run.call_deferred()

func settings(bounds: AABB) -> NavigationMesh:
	var mesh := NavigationMesh.new()
	mesh.cell_size = WaterfrontNav.CELL
	mesh.cell_height = WaterfrontNav.CELL_HEIGHT
	mesh.agent_radius = WaterfrontNav.CELL * 2.0
	mesh.agent_height = 1.9
	mesh.agent_max_climb = 0.3
	mesh.agent_max_slope = 45.0
	mesh.region_min_size = 4.0
	mesh.filter_baking_aabb = bounds
	return mesh

func bake(faces: PackedVector3Array, mesh: NavigationMesh, blocked: Array = []) -> NavigationMesh:
	var source := NavigationMeshSourceGeometryData3D.new()
	source.add_faces(faces, Transform3D.IDENTITY)
	for box: AABB in blocked:
		var a := box.position
		var b := box.end
		source.add_projected_obstruction(PackedVector3Array([Vector3(a.x, 0, a.z), Vector3(b.x, 0, a.z), Vector3(b.x, 0, b.z), Vector3(a.x, 0, b.z)]), box.position.y, box.size.y, false)
	NavigationServer3D.bake_from_source_geometry_data(mesh, source)
	return mesh

## Two triangles lying flat, facing up.
func flat(x0: float, z0: float, x1: float, z1: float, y: float) -> PackedVector3Array:
	var a := Vector3(x0, y, z0)
	var b := Vector3(x1, y, z0)
	var c := Vector3(x1, y, z1)
	var d := Vector3(x0, y, z1)
	return PackedVector3Array([a, b, c, a, c, d])

## Triangles that lie near flat are wound to face up, so they count as floor.
func upward(faces: PackedVector3Array) -> PackedVector3Array:
	for t in range(0, faces.size(), 3):
		var n := (faces[t + 2] - faces[t]).cross(faces[t + 1] - faces[t]).normalized()
		if n.y < -0.5:
			var keep := faces[t + 1]
			faces[t + 1] = faces[t + 2]
			faces[t + 2] = keep
	return faces

func _run() -> void:
	var layout: WaterfrontLayout = load(Travel.LAYOUT)
	var nav := WaterfrontNav.new()
	# Every triangle, filed by the tile it stands in.
	var everything: Array = []
	for key: String in layout.keys():
		var f := layout.faces(key)
		for t in range(0, f.size(), 3):
			everything.append([AABB(f[t], Vector3.ZERO).expand(f[t + 1]).expand(f[t + 2]), f[t], f[t + 1], f[t + 2]])
	var tiles := {}
	for tri: Array in everything:
		var box: AABB = tri[0]
		for x in range(floori((box.position.x - 2.0) / WaterfrontNav.TILE), floori((box.end.x + 2.0) / WaterfrontNav.TILE) + 1):
			for z in range(floori((box.position.z - 2.0) / WaterfrontNav.TILE), floori((box.end.z + 2.0) / WaterfrontNav.TILE) + 1):
				var list: Array = tiles.get_or_add(Vector2i(x, z), [])
				list.append(tri)

	var footprints: Array = []
	for record: Dictionary in layout.buildings:
		var shell: AABB = record.shell
		footprints.append(AABB(Vector3(shell.position.x, 0, shell.position.z), Vector3(shell.size.x, 200, shell.size.z)))
		if record.floors.is_empty() or record.name == "BLD_Block":
			continue
		var bounds := AABB(Vector3(shell.position.x, GROUND - 0.5, shell.position.z), Vector3(shell.size.x, shell.size.y + 4.0, shell.size.z))
		var faces := PackedVector3Array()
		for x in range(floori(shell.position.x / WaterfrontNav.TILE), floori(shell.end.x / WaterfrontNav.TILE) + 1):
			for z in range(floori(shell.position.z / WaterfrontNav.TILE), floori(shell.end.z / WaterfrontNav.TILE) + 1):
				for tri: Array in tiles.get(Vector2i(x, z), []):
					if (tri[0] as AABB).intersects(bounds):
						faces.append_array([tri[1], tri[2], tri[3]])
		if record.floors.size() > 1 and record.stair.size != Vector3.ZERO:
			var stairs := StairCore.build(record.stair, record.floors, null)
			faces.append_array(upward((stairs.get_child(0).get_child(0).shape as ConcavePolygonShape3D).get_faces()))
			stairs.free()
		# Nobody walks into a lift shaft or out through the doorway's leaves.
		var blocked: Array = []
		for lift: AABB in record.lifts:
			blocked.append(AABB(Vector3(lift.position.x, GROUND - 0.5, lift.position.z), Vector3(lift.size.x, shell.size.y + 4.0, lift.size.z + 0.1)))
		var door: Vector3 = record.door
		blocked.append(AABB(Vector3(door.x - 1.0, GROUND - 0.5, door.z - 0.25), Vector3(2.0, door.y - GROUND + 2.5, 1.5)))
		nav.buildings[record.name] = bake(faces, settings(bounds), blocked)
		print(record.name, " ", nav.buildings[record.name].get_polygon_count())

	# The streets, a tile at a time so neighbouring edges line up.
	var border := WaterfrontNav.CELL * 6.0
	var from := Vector2i(floori(-352.0 / WaterfrontNav.TILE), floori(-150.0 / WaterfrontNav.TILE))
	var to := Vector2i(floori(352.0 / WaterfrontNav.TILE), floori(97.0 / WaterfrontNav.TILE))
	for x in range(from.x, to.x + 1):
		for z in range(from.y, to.y + 1):
			var at := Vector3(x * WaterfrontNav.TILE, GROUND - 0.5, z * WaterfrontNav.TILE)
			var bounds := AABB(at, Vector3(WaterfrontNav.TILE, 3.0, WaterfrontNav.TILE)).grow(0.0)
			bounds = AABB(bounds.position - Vector3(border, 0, border), bounds.size + Vector3(border * 2.0, 0, border * 2.0))
			var faces := flat(maxf(bounds.position.x, -352.0), maxf(bounds.position.z, -150.0), minf(bounds.end.x, 352.0), minf(bounds.end.z, 97.0), GROUND)
			for tri: Array in tiles.get(Vector2i(x, z), []):
				if (tri[0] as AABB).intersects(bounds):
					faces.append_array([tri[1], tri[2], tri[3]])
			var mesh := settings(bounds)
			mesh.border_size = border
			bake(faces, mesh, footprints + ParkourRoutes.footprints().map(func(r: Rect2): return AABB(Vector3(r.position.x, 0, r.position.y), Vector3(r.size.x, 200, r.size.y))))
			if mesh.get_polygon_count() > 0:
				nav.streets[Vector2i(x, z)] = mesh
	print("saved ", ResourceSaver.save(nav, OUT, ResourceSaver.FLAG_COMPRESS), ": ", nav.buildings.size(), " buildings, ", nav.streets.size(), " street tiles")
	quit()
