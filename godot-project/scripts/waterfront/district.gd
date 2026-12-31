extends "res://scripts/main.gd"
## The Lagos waterfront, its own district. The art is loaded once; what a body
## can touch (walls, floors, stairs, doors, lifts) is built around the player
## and dropped again behind them, and interiors are only drawn from nearby.

const GROUND := 3.18
## Ways up to roofs: the foot of the wall, and the roof's height above it.
const SCAFFOLDS := [[Vector3(-151.9, 3.18, -24.15), 8.82]]
const ARRIVAL := Vector3(-66.0, 3.25, 84.0)
## Buildings within this of the player have collision, doors, stairs and lifts.
const NEAR := 40.0
const STREET_NEAR := 110.0

var layout: WaterfrontLayout
## name -> the way in: open only while that door is.
var doorways: Dictionary = {}
var art: Node3D
## name -> what is built for that building just now.
var built: Dictionary = {}
var streets: Dictionary = {}
var _interiors: Dictionary = {}
var _shapes: Dictionary = {}
var _stair_look: Material
var _records: Dictionary = {}
var _controls: TouchControls
## What USE would do now: a door, or a lift and how.
var usable: Variant = null
var _since := 0.0

func _exit_tree() -> void:
	# The map outlives the district; give it its usual cells back.
	var map := get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(map, 0.25)
	NavigationServer3D.map_set_cell_height(map, 0.25)
	NavigationServer3D.map_set_use_edge_connections(map, true)

func _ready() -> void:
	layout = load(Travel.LAYOUT)
	_setup_input()
	_setup_world_environment()
	_load_materials()
	_build_art()
	_build_ground()
	for way: Array in SCAFFOLDS:
		add_child(Scaffold.build(way[0], way[1]))
	_build_navigation()
	_spawn_player()
	player.zip_lines = []
	player.global_position = ARRIVAL
	player._spawn_position = ARRIVAL
	_spawn_car()
	car.global_position = ARRIVAL + Vector3(7.0, 0.8, 4.0)
	car.rotation.y = PI * 0.5
	_spawn_recon_gear()
	_spawn_hud()
	hud.district_name = "Waterfront"
	# After the HUD each frame, which resets which buttons show.
	process_priority = 10
	var gate := DistrictGate.new()
	gate.player = player
	gate.leads_to = Travel.HOME
	gate.title = "ALIMOSHO"
	gate.position = Vector3(-92.0, GROUND, 84.0)
	gate.rotation.y = PI * 0.5
	add_child(gate)
	stream(true)
	Travel.arrive(player)
	Quality.load_choice()
	Quality.apply(self)

func _build_art() -> void:
	art = load(Travel.ART).instantiate()
	add_child(art)
	for extra: Node in art.find_children("*", "Light3D", true, false) + art.find_children("*", "Camera3D", true, false) + art.find_children("*", "AnimationPlayer", true, false):
		extra.queue_free()
	var named := {}
	for node: MeshInstance3D in art.find_children("*", "MeshInstance3D", true, false):
		named[String(node.name)] = node
	for name: String in layout.hidden:
		named[name].visible = false
	for name: String in layout.recut:
		var node: MeshInstance3D = named[name]
		var old: Mesh = node.mesh
		var mesh := ArrayMesh.new()
		for surface: int in layout.recut[name]:
			var part: ArrayMesh = layout.recut[name][surface]
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part.surface_get_arrays(0))
			mesh.surface_set_material(mesh.get_surface_count() - 1, old.surface_get_material(surface))
		node.mesh = mesh
	_stair_look = StandardMaterial3D.new()
	_stair_look.albedo_color = Color(0.62, 0.6, 0.56)
	_stair_look.roughness = 0.9
	# Small and repeated things are not drawn from across the district.
	for name: String in named:
		var node: MeshInstance3D = named[name]
		if name.begins_with("VEG_"):
			node.visibility_range_end = 120.0
		elif name.begins_with("DETAIL") or name.begins_with("NG_") or name.begins_with("P3_") or name.begins_with("OPT_"):
			node.visibility_range_end = 220.0
	for record: Dictionary in layout.buildings:
		_records[record.name] = record
		var inside: Array = []
		for name: String in record.interior:
			if named.has(name):
				named[name].visible = false
				if not layout.hidden.has(name):
					inside.append(named[name])
		_interiors[record.name] = inside

func _build_ground() -> void:
	var land := AABB(Vector3(-352.0, GROUND - 2.0, -150.0), Vector3(704.0, 2.0, 247.0))
	_box_body(land)
	# Kept off the water and in the district.
	for side: AABB in [AABB(Vector3(-354, GROUND, -152), Vector3(708, 4, 2)), AABB(Vector3(-354, GROUND, 97), Vector3(708, 1.2, 2)),
			AABB(Vector3(-354, GROUND, -152), Vector3(2, 4, 251)), AABB(Vector3(352, GROUND, -152), Vector3(2, 4, 251))]:
		_box_body(side)

## Where people can walk, floors and streets, for whoever needs a route.
func _build_navigation() -> void:
	var map := get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(map, WaterfrontNav.CELL)
	NavigationServer3D.map_set_cell_height(map, WaterfrontNav.CELL_HEIGHT)
	# Tiles share their corners and doors are links, so nothing needs matching
	# edge against edge, which takes half a minute over a district this size.
	NavigationServer3D.map_set_use_edge_connections(map, false)
	var nav: WaterfrontNav = load(Travel.NAV)
	for mesh: NavigationMesh in nav.buildings.values() + nav.streets.values():
		var region := NavigationRegion3D.new()
		region.navigation_mesh = mesh
		add_child(region)
	for record: Dictionary in layout.buildings:
		if not nav.buildings.has(record.name):
			continue
		var door: Vector3 = record.door
		var link := NavigationLink3D.new()
		link.start_position = Vector3(door.x, GROUND, door.z + 3.0)
		link.end_position = Vector3(door.x, door.y, door.z - 1.2)
		link.enabled = false
		add_child(link)
		doorways[record.name] = link

func _box_body(box: AABB) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = box.size
	body.position = box.get_center()
	body.add_child(shape)
	add_child(body)

func _soup(parent: Node3D, key: String) -> void:
	if not layout.collision.has(key):
		return
	if not _shapes.has(key):
		var faces := ConcavePolygonShape3D.new()
		faces.backface_collision = true
		faces.set_faces(layout.collision[key])
		_shapes[key] = faces
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = _shapes[key]
	body.add_child(shape)
	parent.add_child(body)

## A short slope up to the door's level, clear of any plinth edge in front,
## which a capsule would otherwise stub on.
func _sill(parent: Node3D, door: Vector3) -> void:
	if door.y - GROUND < 0.03:
		return
	var head := door.z + 1.9
	var foot := head + maxf(0.8, (door.y - GROUND) * 2.0)
	var a := Vector3(door.x - 1.0, GROUND, foot)
	var b := Vector3(door.x + 1.0, GROUND, foot)
	var c := Vector3(door.x + 1.0, door.y + 0.005, head)
	var d := Vector3(door.x - 1.0, door.y + 0.005, head)
	var e := Vector3(door.x + 1.0, door.y + 0.005, door.z - 0.6)
	var f := Vector3(door.x - 1.0, door.y + 0.005, door.z - 0.6)
	var faces := ConcavePolygonShape3D.new()
	faces.backface_collision = true
	faces.set_faces(PackedVector3Array([a, b, c, a, c, d, d, c, e, d, e, f]))
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = faces
	body.add_child(shape)
	parent.add_child(body)

func build_building(name: String) -> Dictionary:
	var record: Dictionary = _records[name]
	var holder := Node3D.new()
	holder.name = "Near_" + name
	add_child(holder)
	_soup(holder, name)
	var made := {"root": holder, "door": null, "lifts": []}
	var door := SlidingDoor.new()
	door.position = record.door + Vector3(0, 0, -0.05)
	holder.add_child(door)
	made.door = door
	_sill(holder, record.door)
	var floors: Array = record.floors
	if floors.size() > 1 and record.stair.size != Vector3.ZERO:
		holder.add_child(StairCore.build(record.stair, floors, _stair_look))
	for shaft: AABB in record.lifts:
		var lift := Lift.new()
		lift.shaft = shaft
		lift.floors = floors
		holder.add_child(lift)
		lift.arrived.connect(func(i: int): hud.show_toast("FLOOR " + Lift.floor_name(i), 1.2))
		made.lifts.append(lift)
	return made

## Builds what is near and drops what is not.
func stream(at_once := false) -> void:
	var here: Vector3 = car.global_position if player.is_driving else player.global_position
	var budget := 100 if at_once else 1
	for record: Dictionary in layout.buildings:
		var shell: AABB = record.shell
		var away := here.distance_to(here.clamp(shell.position, shell.end))
		if away < NEAR and not built.has(record.name) and budget > 0:
			built[record.name] = build_building(record.name)
			budget -= 1
		elif away > NEAR + 15.0 and built.has(record.name):
			built[record.name].root.queue_free()
			if doorways.has(record.name):
				doorways[record.name].enabled = false
			built.erase(record.name)
		var drawn := away < 14.0
		for node: MeshInstance3D in _interiors[record.name]:
			node.visible = drawn
	for key: String in layout.collision:
		if not key.begins_with("street_"):
			continue
		var centre := Vector2((float(key.get_slice("_", 1)) + 0.5) * 80.0, (float(key.get_slice("_", 2)) + 0.5) * 80.0)
		var away := centre.distance_to(Vector2(here.x, here.z))
		if away < STREET_NEAR and not streets.has(key):
			var holder := Node3D.new()
			add_child(holder)
			_soup(holder, key)
			streets[key] = holder
		elif away > STREET_NEAR + 20.0 and streets.has(key):
			streets[key].queue_free()
			streets.erase(key)

func _find_usable() -> Variant:
	if player.is_driving:
		return null
	var at := player.global_position
	for name: String in built:
		var made: Dictionary = built[name]
		for lift: Lift in made.lifts:
			if lift.holds(at):
				return {"lift": lift, "inside": true}
			var front := Vector3(lift.car.position.x, at.y, lift.shaft.end.z + 0.5)
			var level := lift.floor_of(at)
			if at.distance_to(front) < 1.3 and absf(at.y - lift.floors[level]) < 0.8 and not (lift.at_floor == level and lift.doors[level].wanted):
				return {"lift": lift, "floor": level}
		var door: SlidingDoor = made.door
		if at.distance_to(door.position) < 2.4:
			return {"door": door}
	return null

func use(id: String) -> void:
	if usable == null:
		return
	if usable.has("door"):
		if id == "use":
			usable.door.use()
	elif usable.get("inside", false):
		var lift: Lift = usable.lift
		match id:
			"floor_up": lift.choose(1)
			"floor_down": lift.choose(-1)
			"use": lift.go()
	elif id == "use":
		usable.lift.call_to(usable.floor)

func _show_buttons() -> void:
	if _controls == null:
		if hud == null or hud.controls == null:
			return
		_controls = hud.controls
		_controls._add("use", "USE", Vector2.ZERO, 46, Color(0.75, 0.5, 0.08), "use")
		_controls._add("floor_up", "FLOOR\n+", Vector2.ZERO, 42, Color(0.1, 0.4, 0.6), "lift")
		_controls._add("floor_down", "FLOOR\n-", Vector2.ZERO, 42, Color(0.1, 0.4, 0.6), "lift")
		_controls.pressed.connect(use)
	var spots := {"use": Vector2(_controls.size.x * 0.59, _controls.size.y * 0.68), "floor_up": Vector2(_controls.size.x * 0.48, _controls.size.y * 0.58), "floor_down": Vector2(_controls.size.x * 0.48, _controls.size.y * 0.77)}
	for id: String in spots:
		_controls.buttons[id].from = spots[id] - _controls.size
	var inside: bool = usable != null and usable.get("inside", false)
	if usable != null and usable.has("door"):
		_controls.buttons.use.label = "CLOSE" if usable.door.wanted else "OPEN"
	else:
		_controls.buttons.use.label = "GO" if inside else "CALL\nLIFT"
	for pair: Array in [["use", usable != null], ["lift", inside]]:
		if pair[1] and not _controls.groups.has(pair[0]):
			_controls.groups.append(pair[0])
		elif not pair[1]:
			_controls.groups.erase(pair[0])
	_controls.queue_redraw()

func _physics_process(delta: float) -> void:
	_since += delta
	if _since > 0.12:
		_since = 0.0
		stream()
	for name: String in built:
		var door: SlidingDoor = built[name].door
		door.step(delta, player.global_position.distance_to(door.position) < 2.4)
		if doorways.has(name):
			doorways[name].enabled = door.open_amount > 0.8
	usable = _find_usable()

func _process(_delta: float) -> void:
	_show_buttons()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact"):
		use("use")
	elif event is InputEventKey and event.pressed and event.keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:
		use("floor_up" if event.keycode == KEY_PAGEUP else "floor_down")
