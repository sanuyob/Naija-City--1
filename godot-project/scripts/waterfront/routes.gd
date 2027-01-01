extends RefCounted
class_name ParkourRoutes
## Free-running routes set up in the open ground beside the waterfront blocks:
## shop rows, construction yards and bus shelters. Every height and gap in them
## is within what parkour.gd can do with the player's own body.
##
## Each route is laid out facing +Z: you come in from +Z and work towards -Z.

## The middle of each route's plan, on the ground.
const SHOPS: Array[Vector3] = [Vector3(-50.2, 3.18, 14), Vector3(-84.4, 3.18, 59),
	Vector3(95.1, 3.18, 14), Vector3(-45.0, 3.18, -31), Vector3(10.6, 3.18, -76)]
const YARDS: Array[Vector3] = [Vector3(-83.0, 3.18, 14), Vector3(154.1, 3.18, 14),
	Vector3(-23.7, 3.18, -31), Vector3(96.1, 3.18, -76)]
const SHELTERS: Array[Vector3] = [Vector3(-82.0, 3.18, 29.5), Vector3(-31.0, 3.18, 29.5),
	Vector3(31.0, 3.18, 29.5), Vector3(-31.0, 3.18, -15.0)]

## The ground each kind covers, as x, z, width, depth about its middle.
const PLANS := {
	"shops": Rect2(-3.2, -11.2, 7.8, 23.4),
	"yards": Rect2(-3.0, -11.2, 6.0, 20.6),
	"shelters": Rect2(-2.2, -1.2, 4.4, 2.4),
}

const NAMES := ["MAMA NKECHI STORE", "GOD'S TIME PHONES", "ILUPEJU PHARMACY", "BOLA'S BUKA", "UNITY HARDWARE"]

static func footprints() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for kind: String in PLANS:
		var plan: Rect2 = PLANS[kind]
		for at: Vector3 in {"shops": SHOPS, "yards": YARDS, "shelters": SHELTERS}[kind]:
			out.append(Rect2(plan.position + Vector2(at.x, at.z), plan.size))
	return out

static func build_all(parent: Node3D) -> void:
	var looks := Looks.new()
	for i in SHOPS.size():
		parent.add_child(_shop_row(SHOPS[i], looks, i))
	for at in YARDS:
		parent.add_child(_yard(at, looks))
	for at in SHELTERS:
		parent.add_child(_shelter(at, looks))

## Materials shared by every route.
class Looks:
	var steel := _make(Color(0.42, 0.44, 0.47), 0.7, 0.45)
	var rust := _make(Color(0.48, 0.24, 0.13), 0.4, 0.7)
	var yellow := _make(Color(0.93, 0.66, 0.08), 0.1, 0.55)
	var wood := _make(Color(0.56, 0.39, 0.21), 0.0, 0.9)
	var concrete := _make(Color(0.62, 0.6, 0.56), 0.0, 0.95)
	var tin := _make(Color(0.2, 0.42, 0.55), 0.55, 0.5)
	var red := _make(Color(0.68, 0.14, 0.1), 0.2, 0.6)
	var white := _make(Color(0.88, 0.86, 0.8), 0.0, 0.8)
	var dark := _make(Color(0.09, 0.1, 0.12), 0.3, 0.4)
	var walls := [_make(Color(0.86, 0.68, 0.42), 0.0, 0.9), _make(Color(0.5, 0.66, 0.55), 0.0, 0.9),
		_make(Color(0.74, 0.5, 0.4), 0.0, 0.9), _make(Color(0.55, 0.62, 0.74), 0.0, 0.9),
		_make(Color(0.8, 0.76, 0.66), 0.0, 0.9)]

	static func _make(colour: Color, metal: float, rough: float) -> StandardMaterial3D:
		var material := StandardMaterial3D.new()
		material.albedo_color = colour
		material.metallic = metal
		material.roughness = rough
		return material

## One route under construction: gathers its shapes so that each material ends
## up as a single mesh, which keeps the drawing cheap on a phone.
class Kit:
	var root := Node3D.new()
	var body := StaticBody3D.new()
	var tools := {}

	func _init(at: Vector3) -> void:
		root.position = at
		root.add_child(body)

	func add(mesh: PrimitiveMesh, where: Transform3D, look: Material) -> void:
		if not tools.has(look):
			tools[look] = SurfaceTool.new()
		tools[look].append_from(mesh, 0, where)

	func solid(where: Transform3D, size: Vector3) -> void:
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = size
		shape.transform = where
		body.add_child(shape)

	## Drawn only.
	func box(at: Vector3, size: Vector3, look: Material, turn := Basis()) -> void:
		var mesh := BoxMesh.new()
		mesh.size = size
		add(mesh, Transform3D(turn, at), look)

	## Drawn, and in the way: stood on, held and bumped into.
	func block(at: Vector3, size: Vector3, look: Material, turn := Basis()) -> void:
		box(at, size, look, turn)
		solid(Transform3D(turn, at), size)

	func tube(from: Vector3, to: Vector3, look: Material, radius := 0.035) -> void:
		var mesh := CylinderMesh.new()
		mesh.top_radius = radius
		mesh.bottom_radius = radius
		mesh.height = from.distance_to(to)
		mesh.radial_segments = 6
		mesh.rings = 0
		var up := (to - from).normalized()
		var basis := Basis(Quaternion(Vector3.UP, up)) if absf(up.dot(Vector3.UP)) < 0.999 else Basis()
		add(mesh, Transform3D(basis, from.lerp(to, 0.5)), look)

	## reach: how far off it is still drawn; 0 for always.
	func done(reach := 170.0) -> Node3D:
		for look: Material in tools:
			var instance := MeshInstance3D.new()
			instance.mesh = tools[look].commit()
			instance.material_override = look
			instance.visibility_range_end = reach
			root.add_child(instance)
		return root

## A plank deck on steel legs. The board along its front edge is what hands take
## hold of. x, z: its middle; top: height of the surface.
static func _deck(kit: Kit, looks: Looks, x: float, z: float, width: float, depth: float, top: float) -> void:
	for i in int(depth / 0.28):
		kit.box(Vector3(x, top - 0.03, z - depth * 0.5 + 0.14 + i * (depth / int(depth / 0.28))), Vector3(width, 0.06, 0.25), looks.wood)
	kit.solid(Transform3D(Basis(), Vector3(x, top - 0.06, z)), Vector3(width, 0.12, depth))
	kit.block(Vector3(x, top - Scaffold.FASCIA * 0.5, z + depth * 0.5 - 0.06), Vector3(width, Scaffold.FASCIA, 0.12), looks.wood)
	for side: float in [-width * 0.5 + 0.06, width * 0.5 - 0.06]:
		for end: float in [-depth * 0.5 + 0.06, depth * 0.5 - 0.06]:
			kit.tube(Vector3(x + side, 0, z + end), Vector3(x + side, top - 0.08, z + end), looks.steel)
		kit.tube(Vector3(x + side, 0.2, z - depth * 0.5 + 0.06), Vector3(x + side, top - 0.25, z + depth * 0.5 - 0.06), looks.steel)

## A concrete road barrier: a wide foot and a narrower top.
static func _barrier(kit: Kit, looks: Looks, z: float, height: float) -> void:
	kit.block(Vector3(0, height * 0.5, z), Vector3(3.2, height, 0.24), looks.concrete)
	kit.box(Vector3(0, 0.12, z), Vector3(3.24, 0.24, 0.5), looks.concrete)
	for i in 6:
		kit.box(Vector3(-1.33 + i * 0.53, height - 0.14, z), Vector3(0.26, 0.16, 0.27), looks.red if i % 2 else looks.white)

## A lock-up shop: walls, a roller shutter, a sign and a flat roof.
static func _shop_block(kit: Kit, looks: Looks, z: float, depth: float, height: float, wall: Material) -> void:
	kit.block(Vector3(0, height * 0.5, z), Vector3(6, height, depth), wall)
	var front := z + depth * 0.5
	kit.box(Vector3(-1.2, 1.15, front + 0.02), Vector3(2.6, 2.3, 0.04), looks.steel)
	for i in 11:
		kit.box(Vector3(-1.2, 0.2 + i * 0.2, front + 0.045), Vector3(2.55, 0.03, 0.02), looks.dark)
	kit.box(Vector3(1.6, 1.1, front + 0.02), Vector3(1.1, 2.2, 0.05), looks.dark)
	for side: float in [-1.0, 1.0]:
		for i in 2:
			kit.box(Vector3(side * 3.02, 3.0, z - depth * 0.25 + i * depth * 0.5), Vector3(0.05, 1.0, 1.0), looks.dark)
			kit.box(Vector3(side * 3.05, 2.45, z - depth * 0.25 + i * depth * 0.5), Vector3(0.14, 0.07, 1.2), looks.concrete)
	# A drain pipe and a line of weathering at the foot.
	kit.tube(Vector3(2.9, 0.1, front + 0.07), Vector3(2.9, height, front + 0.07), looks.rust, 0.05)
	kit.box(Vector3(0, 0.15, z), Vector3(6.04, 0.3, depth + 0.04), looks.concrete)

## Street barrier, low wall, awning, balcony and roof; a jump to the next roof,
## the tank room above it, and an outside stair back down.
static func _shop_row(at: Vector3, looks: Looks, number: int) -> Node3D:
	var kit := Kit.new(at)
	var wall: Material = looks.walls[number % looks.walls.size()]
	_barrier(kit, looks, 11.6, 1.0)
	_barrier(kit, looks, 8.8, 1.1)
	_shop_block(kit, looks, 0.0, 6.0, 5.8, wall)
	# Balcony, set back over the awning.
	_deck(kit, looks, 0.0, 3.85, 6.0, 1.7, 4.3)
	for side: float in [-2.96, 2.96]:
		kit.tube(Vector3(side, 5.3, 3.0), Vector3(side, 5.3, 4.7), looks.dark)
		for i in 5:
			kit.tube(Vector3(side, 4.3, 3.1 + i * 0.39), Vector3(side, 5.3, 3.1 + i * 0.39), looks.dark, 0.018)
	# Awning: corrugated sheet on a frame, its front edge a painted board.
	_deck(kit, looks, 0.0, 5.55, 6.0, 1.7, 2.15)
	for i in 30:
		kit.box(Vector3(-2.9 + i * 0.2, 2.165, 5.55), Vector3(0.09, 0.03, 1.7), looks.tin)
	kit.box(Vector3(0, 1.9, 6.42), Vector3(6.0, 0.5, 0.02), looks.red)
	var sign := Label3D.new()
	sign.text = NAMES[number % NAMES.size()]
	sign.font_size = 90
	sign.pixel_size = 0.0036
	sign.outline_size = 10
	sign.position = Vector3(0, 1.9, 6.44)
	sign.visibility_range_end = 60.0
	kit.root.add_child(sign)
	# The next building, across a drop, with its tank room.
	_shop_block(kit, looks, -8.25, 5.5, 5.8, looks.walls[(number + 2) % looks.walls.size()])
	kit.block(Vector3(0, 6.8, -10.0), Vector3(6, 2.0, 2.0), looks.concrete)
	kit.box(Vector3(0, 7.75, -8.98), Vector3(6.0, 0.14, 0.08), looks.yellow)
	for x: float in [-1.6, 1.6]:
		var tank := CylinderMesh.new()
		tank.top_radius = 0.6
		tank.bottom_radius = 0.6
		tank.height = 1.2
		tank.radial_segments = 14
		kit.add(tank, Transform3D(Basis(), Vector3(x, 8.55, -10.25)), looks.dark)
		kit.solid(Transform3D(Basis(), Vector3(x, 8.55, -10.25)), Vector3(1.0, 1.2, 1.0))
	_stair(kit, looks, 3.7, 1.0, -7.0, 5.8)
	kit.block(Vector3(3.7, 5.74, -7.9), Vector3(1.4, 0.12, 1.8), looks.concrete)
	kit.tube(Vector3(4.38, 0, -8.7), Vector3(4.38, 5.7, -8.7), looks.steel, 0.06)
	return kit.done()

## An outside stair along a wall, from the ground at z0 up to `rise` at z1.
## Walked as a slope, drawn as treads.
static func _stair(kit: Kit, looks: Looks, x: float, z0: float, z1: float, rise: float) -> void:
	var run := absf(z0 - z1)
	var length := Vector2(run, rise).length()
	var turn := Basis(Vector3.RIGHT, atan2(rise, run))
	var middle := Vector3(x, rise * 0.5, (z0 + z1) * 0.5)
	kit.solid(Transform3D(turn, middle - turn.y * 0.1), Vector3(1.4, 0.2, length))
	var treads := int(rise / 0.26)
	for i in treads:
		var share := (i + 1.0) / treads
		kit.box(Vector3(x, rise * share - 0.04, lerpf(z0, z1, share - 0.5 / treads)), Vector3(1.4, 0.08, run / treads + 0.04), looks.concrete)
	for side: float in [-0.66, 0.66]:
		kit.box(middle + Vector3(side, 0, 0) - turn.y * 0.18, Vector3(0.08, 0.26, length), looks.rust, turn)
	kit.tube(Vector3(x + 0.68, 1.0, z0), Vector3(x + 0.68, rise + 1.0, z1), looks.dark)
	for i in 6:
		var share := i / 5.0
		var foot := Vector3(x + 0.68, rise * share, lerpf(z0, z1, share))
		kit.tube(foot, foot + Vector3.UP, looks.dark, 0.02)

## A builders' yard: a pole to swing under, a deck, a jump to a steel joist and
## two more lifts of staging.
static func _yard(at: Vector3, looks: Looks) -> Node3D:
	var kit := Kit.new(at)
	kit.block(Vector3(0, 1.4, 9.2), Vector3(3.2, 0.1, 0.1), looks.yellow)
	for x: float in [-1.6, 1.6]:
		kit.tube(Vector3(x, 0, 9.2), Vector3(x, 1.45, 9.2), looks.steel, 0.05)
	_deck(kit, looks, 0.0, 4.0, 3.0, 4.0, 2.15)
	# Across a drop to a steel joist, and along it to the next lift.
	kit.block(Vector3(0, 2.05, -2.0), Vector3(0.6, 0.2, 4.0), looks.rust)
	kit.box(Vector3(0, 2.16, -2.0), Vector3(0.66, 0.02, 4.0), looks.yellow)
	for z: float in [-3.6, -0.3]:
		kit.tube(Vector3(0, 0, z), Vector3(0, 1.9, z), looks.steel, 0.07)
	_deck(kit, looks, 0.0, -5.25, 3.0, 2.5, 4.3)
	_deck(kit, looks, 0.0, -8.75, 3.0, 4.5, 6.45)
	# Site clutter beside the run, kept off the line.
	for i in 3:
		kit.block(Vector3(2.4, 0.18 + i * 0.36, 6.6 - i * 0.12), Vector3(0.9, 0.34, 1.4), looks.concrete)
		kit.tube(Vector3(-2.6 + i * 0.09, 0.07 + i * 0.12, 2.0), Vector3(-2.6 + i * 0.09, 0.07 + i * 0.12, 7.5), looks.steel, 0.06)
	for x: float in [-1.55, 1.55]:
		for z: float in [-10.9, -6.6]:
			kit.tube(Vector3(x, 6.45, z), Vector3(x, 7.5, z), looks.steel)
		kit.tube(Vector3(x, 7.5, -10.9), Vector3(x, 7.5, -6.6), looks.yellow)
	return kit.done()

## A bus shelter: its roof is one jump and a pull-up above the pavement.
static func _shelter(at: Vector3, looks: Looks) -> Node3D:
	var kit := Kit.new(at)
	kit.block(Vector3(0, 2.68, 0), Vector3(4.2, 0.14, 2.0), looks.tin)
	kit.block(Vector3(0, 2.5, 0.96), Vector3(4.2, 0.5, 0.08), looks.yellow)
	for x: float in [-1.95, 1.95]:
		kit.tube(Vector3(x, 0, -0.9), Vector3(x, 2.62, -0.9), looks.steel, 0.06)
	kit.block(Vector3(0, 1.35, -0.92), Vector3(3.8, 1.3, 0.04), looks.white)
	kit.block(Vector3(0, 0.5, -0.62), Vector3(3.2, 0.08, 0.42), looks.wood)
	var sign := Label3D.new()
	sign.text = "BRT  •  WATERFRONT"
	sign.font_size = 80
	sign.pixel_size = 0.0033
	sign.modulate = Color(0.08, 0.08, 0.1)
	sign.outline_size = 0
	sign.position = Vector3(0, 2.5, 1.01)
	sign.visibility_range_end = 50.0
	kit.root.add_child(sign)
	return kit.done()
