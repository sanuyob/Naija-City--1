extends SceneTree

func _initialize() -> void:
	call_deferred("_bake")

func _bake() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		push_error("Could not load main scene for navigation bake")
		quit(1)
		return
	var game := packed.instantiate()
	root.add_child(game)
	await process_frame
	var mesh := NavigationMesh.new()
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_collision_mask = Projectile.WORLD
	mesh.cell_size = 0.25
	mesh.cell_height = 0.25
	mesh.agent_radius = 0.5
	mesh.agent_height = 2.0
	mesh.agent_max_climb = 0.25
	mesh.filter_baking_aabb = AABB(Vector3(-62, -2, -66), Vector3(124, 4.5, 132))
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(mesh, source, game)
	NavigationServer3D.bake_from_source_geometry_data(mesh, source)
	var output := "res://assets/navigation/urban_district_navigation.tres"
	var error := ResourceSaver.save(mesh, output)
	if error != OK:
		push_error("Could not save cached navigation mesh: %s" % error)
		quit(1)
		return
	print("Saved cached district navigation mesh: %d polygons" % mesh.get_polygon_count())
	quit(0)
[exit status 0]