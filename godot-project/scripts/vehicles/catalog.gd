extends RefCounted
class_name VehicleCatalog
## Every generated model: how it drives and where its file is. Numbers are
## chosen per class, so that a motorcycle, a bus and a boat feel different.

## kind, mass kg, drive force N, top speed km/h, steering rad
const MODELS := {
	"sedan": ["car", 1400, 4600, 180, 0.55], "hatchback": ["car", 1150, 3900, 165, 0.6],
	"suv": ["car", 2000, 6200, 170, 0.5], "luxury_suv": ["car", 2400, 8500, 200, 0.5],
	"sports_car": ["car", 1350, 8000, 270, 0.52], "luxury_saloon": ["car", 1900, 7000, 220, 0.5],
	"family_mpv": ["car", 1800, 5200, 165, 0.52], "pickup": ["car", 2100, 6800, 160, 0.48],
	"lagos_taxi": ["car", 1350, 4200, 155, 0.56], "ride_hail_taxi": ["car", 1350, 4400, 170, 0.56],
	"police_patrol": ["car", 1650, 7000, 210, 0.55], "frsc_patrol": ["car", 2000, 6500, 175, 0.5],
	"security_pickup": ["car", 2200, 7000, 165, 0.48], "road_maintenance": ["car", 2200, 6400, 140, 0.48],
	"danfo": ["bus", 2100, 5200, 130, 0.5], "minibus": ["bus", 2600, 6000, 135, 0.48],
	"passenger_van": ["bus", 2300, 5600, 140, 0.5], "brt_bus": ["bus", 11000, 22000, 90, 0.55],
	"intercity_bus": ["bus", 12000, 25000, 110, 0.5], "ambulance": ["bus", 3200, 9000, 150, 0.48],
	"military_transport": ["bus", 4500, 14000, 100, 0.45],
	"keke_napep": ["keke", 450, 1500, 65, 0.6], "okada": ["bike", 190, 1100, 110, 0.55],
	"delivery_bike": ["bike", 210, 1100, 95, 0.55],
	"flatbed_truck": ["truck", 7500, 17000, 100, 0.48], "box_truck": ["truck", 8000, 17000, 95, 0.48],
	"tanker": ["truck", 14000, 27000, 85, 0.45], "articulated_lorry": ["truck", 18000, 34000, 85, 0.5],
	"refuse_truck": ["truck", 11000, 21000, 75, 0.46], "tow_truck": ["truck", 6500, 16000, 95, 0.48],
	"tipper_truck": ["truck", 12000, 25000, 80, 0.46], "fire_engine": ["truck", 12000, 30000, 110, 0.46],
	"crane": ["truck", 16000, 27000, 65, 0.45],
	"excavator": ["tracked", 9000, 22000, 14, 0.0], "bulldozer": ["tracked", 11000, 30000, 16, 0.0],
	"speedboat": ["boat", 900, 9000, 90, 0.9], "fishing_boat": ["boat", 600, 2600, 40, 0.8],
	"small_cargo_boat": ["boat", 5000, 12000, 30, 0.45], "patrol_boat": ["boat", 4500, 24000, 70, 0.6],
	"harbour_tug": ["boat", 14000, 30000, 25, 0.45], "passenger_ferry": ["boat", 30000, 60000, 35, 0.55],
	"passenger_vessel": ["ship", 120000, 0, 0, 0.0],
	"helicopter": ["heli", 1600, 0, 210, 0.0], "police_helicopter": ["heli", 1800, 0, 230, 0.0],
	"propeller_plane": ["plane", 1100, 5200, 260, 0.45], "training_plane": ["plane", 850, 4200, 230, 0.45],
	"private_jet": ["plane", 5200, 30000, 560, 0.4],
	"airliner": ["scenery", 60000, 0, 0, 0.0], "cargo_plane": ["scenery", 70000, 0, 0, 0.0],
	"military_transport_plane": ["scenery", 50000, 0, 0, 0.0],
}

static var _scenes := {}
static var _merged := {}

static func folder(model: String) -> String:
	var kind: String = MODELS[model][0]
	if kind in ["boat", "ship"]:
		return "water"
	return "air" if kind in ["heli", "plane", "scenery"] else "land"

static func scene(model: String) -> PackedScene:
	if not _scenes.has(model):
		_scenes[model] = load("res://assets/vehicles/%s/%s.glb" % [folder(model), model])
	return _scenes[model]

## The whole vehicle as one mesh, a surface for each material. Traffic and
## anything seen from a distance is drawn with this: far fewer draw calls.
static func merged(model: String) -> ArrayMesh:
	if _merged.has(model):
		return _merged[model]
	var source: Node3D = scene(model).instantiate()
	var tools := {}
	for part: MeshInstance3D in source.find_children("*", "MeshInstance3D", true, false):
		var place := part.transform
		var up := part.get_parent() as Node3D
		while up != source:
			place = up.transform * place
			up = up.get_parent() as Node3D
		for surface in part.mesh.get_surface_count():
			var look := part.mesh.surface_get_material(surface)
			if not tools.has(look):
				tools[look] = SurfaceTool.new()
			tools[look].append_from(part.mesh, surface, place)
	var mesh := ArrayMesh.new()
	for look: Material in tools:
		tools[look].set_material(look)
		tools[look].commit(mesh)
	source.free()
	_merged[model] = mesh
	return mesh

static func instance(model: String, range_end := 260.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = merged(model)
	node.visibility_range_end = range_end
	return node
