extends Node3D
class_name DistrictFleet
## Every vehicle in the waterfront district: the motor park along the south
## road, the jetty, the airfield out on the lagoon, and which of them the
## player's buttons act on.

const GROUND := 3.18
const PARK_Z := 91.5
## The causeway and jetty leave through these gaps in the lagoon wall.
const GAPS: Array[Vector2] = [Vector2(-305, -295), Vector2(38, 48)]
const PONTOON := -1.3
const BOATS := ["speedboat", "fishing_boat", "patrol_boat", "small_cargo_boat", "harbour_tug", "passenger_ferry"]

var player: UrbanPlayer
var hud: UrbanHUD
var vehicle_hud: VehicleHUD
var kora: UrbanCoupe
var vehicles: Array[UrbanCoupe] = []
var _controls: TouchControls
var _listening: Array = []
var _timer := 0.0
var traffic: Traffic

func _ready() -> void:
	_build_jetty()
	_build_airfield()
	_park_land()
	_moor_boats()
	_stand_aircraft()
	vehicles.append(kora)
	_listening.append(kora)
	traffic = Traffic.new()
	traffic.player = player
	traffic.fleet = self
	add_child(traffic)

func add_vehicle(model: String, at: Vector3, yaw: float) -> FleetVehicle:
	var vehicle := FleetVehicle.make(model)
	vehicle.position = at
	vehicle.rotation.y = yaw
	add_child(vehicle)
	vehicle.freeze = true
	vehicles.append(vehicle)
	return vehicle

## Parked nose to tail along the lagoon side of the south road.
func _park_land() -> void:
	var x := -44.0
	for model: String in VehicleCatalog.MODELS:
		if VehicleCatalog.folder(model) != "land":
			continue
		var length := VehicleCatalog.merged(model).get_aabb().size.z
		# Clear of the jetty's way in.
		if x < GAPS[1].y + 1.0 and x + length > GAPS[1].x - 1.0:
			x = GAPS[1].y + 1.5
		add_vehicle(model, Vector3(x + length * 0.5, GROUND + 0.02, PARK_Z), -PI * 0.5)
		x += length + 1.6

func _moor_boats() -> void:
	var x := 60.0
	for model: String in BOATS:
		var box := VehicleCatalog.merged(model).get_aabb()
		add_vehicle(model, Vector3(x + box.size.z * 0.5, FleetBoat.WATER, 104.6 + box.size.x * 0.5), -PI * 0.5)
		x += box.size.z + 2.0
	_scenery("passenger_vessel", Vector3(x + 22.0, FleetBoat.WATER, 116.0), -PI * 0.5)

func _stand_aircraft() -> void:
	add_vehicle("helicopter", Vector3(-284.0, GROUND + 0.05, 186.0), -PI * 0.5)
	add_vehicle("police_helicopter", Vector3(-264.0, GROUND + 0.05, 186.0), -PI * 0.5)
	add_vehicle("training_plane", Vector3(-278.0, GROUND + 0.1, 214.0), -PI * 0.5)
	add_vehicle("propeller_plane", Vector3(-258.0, GROUND + 0.1, 229.0), -PI * 0.5)
	add_vehicle("private_jet", Vector3(-226.0, GROUND + 0.1, 186.0), -PI * 0.5)
	# Too big for this field: they stand on the apron to be looked at.
	_scenery("airliner", Vector3(-30.0, GROUND, 172.0), -PI * 0.5)
	_scenery("cargo_plane", Vector3(20.0, GROUND, 172.0), -PI * 0.5)
	_scenery("military_transport_plane", Vector3(70.0, GROUND, 172.0), -PI * 0.5)

## Drawn and solid, never driven.
func _scenery(model: String, at: Vector3, yaw: float) -> void:
	var body := StaticBody3D.new()
	body.position = at
	body.rotation.y = yaw
	body.add_child(VehicleCatalog.instance(model, 420.0))
	var box := VehicleCatalog.merged(model).get_aabb()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(minf(box.size.x, box.size.z * 0.3), box.size.y * 0.6, box.size.z * 0.9)
	shape.position = Vector3(0, box.size.y * 0.35, 0)
	body.add_child(shape)
	add_child(body)

func _build_jetty() -> void:
	var looks := ParkourRoutes.Looks.new()
	var kit := ParkourRoutes.Kit.new(Vector3.ZERO)
	# A stair ramp down the sea wall, then the pontoon the boats tie up to.
	var top := Vector3(43, GROUND, 96.6)
	var run := 9.0
	var drop := GROUND - PONTOON
	var turn := Basis(Vector3.BACK, -atan2(drop, run))
	var length := Vector2(run, drop).length()
	kit.block(Vector3(43, GROUND - 0.1, 98.5), Vector3(8, 0.2, 4.0), looks.concrete)
	kit.block(Vector3(47 + run * 0.5, (GROUND + PONTOON) * 0.5, 99.0), Vector3(length, 0.2, 3.0), looks.wood, turn)
	for i in 16:
		var share := (i + 0.5) / 16.0
		kit.box(Vector3(47 + run * share, lerpf(GROUND, PONTOON, share) + 0.14, 99.0), Vector3(0.12, 0.06, 2.9), looks.dark)
	kit.block(Vector3(108, PONTOON - 0.25, 101.5), Vector3(104, 0.5, 5.2), looks.wood)
	for x in range(60, 161, 10):
		kit.tube(Vector3(x, -3.5, 103.8), Vector3(x, PONTOON + 0.45, 103.8), looks.rust, 0.14)
	# Rails on the land side only.
	kit.block(Vector3(108, PONTOON + 0.5, 98.95), Vector3(104, 0.08, 0.08), looks.yellow)
	kit.block(Vector3(52, GROUND + 0.55, 97.4), Vector3(9, 1.1, 0.1), looks.steel)
	add_child(kit.done(420.0))

func _build_airfield() -> void:
	var looks := ParkourRoutes.Looks.new()
	var kit := ParkourRoutes.Kit.new(Vector3.ZERO)
	var y := GROUND - 0.3
	kit.block(Vector3(-300, y, 138.0), Vector3(10, 0.6, 82), looks.concrete)
	kit.block(Vector3(-90, y, 208.0), Vector3(430, 0.6, 58), looks.concrete)
	# The apron for the big aircraft.
	kit.block(Vector3(20, y, 170.0), Vector3(150, 0.6, 18), looks.concrete)
	kit.box(Vector3(-90, GROUND + 0.01, 221.0), Vector3(420, 0.01, 17), looks.dark)
	for i in 34:
		kit.box(Vector3(-292 + i * 12.5, GROUND + 0.025, 221.0), Vector3(6, 0.01, 0.35), looks.white)
	for pad: Vector2 in [Vector2(-284, 186), Vector2(-264, 186)]:
		kit.box(Vector3(pad.x, GROUND + 0.015, pad.y), Vector3(11, 0.01, 11), looks.tin)
		for x: float in [-2.0, 2.0]:
			kit.box(Vector3(pad.x + x, GROUND + 0.03, pad.y), Vector3(0.7, 0.01, 5.0), looks.yellow)
		kit.box(Vector3(pad.x, GROUND + 0.03, pad.y), Vector3(4.0, 0.01, 0.7), looks.yellow)
	for x in range(100, 161, 30):
		kit.tube(Vector3(-305, -4, x), Vector3(-305, y, x), looks.steel, 0.4)
		kit.tube(Vector3(-295, -4, x), Vector3(-295, y, x), looks.steel, 0.4)
	add_child(kit.done(0.0))

# ------------------------------------------------------------------- running

func tick(delta: float) -> void:
	if not is_instance_valid(player) or hud == null:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.25
		_look_around()
	_show_buttons()
	if player.is_driving:
		var car := player.vehicle
		# Into the lagoon or off the edge of things.
		var floats := car is FleetBoat
		if car.global_position.y < (-4.0 if floats else -1.0):
			car.apply_vehicle_damage(car.condition)
			player.exit_vehicle()
			player.global_position = player._spawn_position
			player.velocity = Vector3.ZERO
			hud.show_toast("THE VEHICLE IS IN THE LAGOON", 2.5)
	elif player.global_position.y < -3.0:
		player.global_position = player._spawn_position
		player.velocity = Vector3.ZERO
		player.reset_fall()

## Picks the vehicle the buttons act on, and wakes only what is near.
func _look_around() -> void:
	var from := player.global_position
	var nearest: UrbanCoupe = null
	var best := INF
	for vehicle in vehicles:
		if not is_instance_valid(vehicle):
			continue
		var away := vehicle.global_position.distance_to(from)
		var fleet := vehicle as FleetVehicle
		if fleet:
			if away < 30.0:
				fleet.detail()
			var idle := fleet.driver == null and fleet.linear_velocity.length() < 0.4
			if fleet.freeze and away < 25.0:
				fleet.freeze = false
			elif not fleet.freeze and idle and away > 40.0:
				fleet.freeze = true
		if away <= vehicle.reach() and away - vehicle.reach() < best and vehicle.condition > 0.0:
			best = away - vehicle.reach()
			nearest = vehicle
	# Nothing of his own to hand: a car stopped in the traffic will do.
	if nearest == null and not player.is_driving and traffic:
		var passing := traffic.stopped_near(from)
		if passing:
			nearest = traffic.take(passing)
			nearest.detail()
	if nearest != null and not player.is_driving and nearest != player.vehicle:
		use_vehicle(nearest)

func use_vehicle(vehicle: UrbanCoupe) -> void:
	player.vehicle = vehicle
	hud.vehicle = vehicle
	vehicle_hud.vehicle = vehicle
	if vehicle not in _listening:
		_listening.append(vehicle)
		vehicle.impact_registered.connect(vehicle_hud.show_impact)
		vehicle.vehicle_disabled.connect(func(): hud.show_toast("VEHICLE DISABLED", 2.0))

## The KORA's thrusters belong to the KORA; things that fly need up and down.
func _show_buttons() -> void:
	if _controls == null:
		if hud.controls == null:
			return
		_controls = hud.controls
		_controls._add("rise", "UP", Vector2.ZERO, 52, Color(0.1, 0.55, 0.3), "flight")
		_controls._add("sink", "DOWN", Vector2.ZERO, 52, Color(0.55, 0.3, 0.1), "flight")
	var fleet := player.vehicle as FleetVehicle
	var special := fleet != null and player.is_driving
	for id: String in ["thrust", "boost", "nitro", "autopilot", "drift"]:
		if _controls.buttons.has(id):
			_controls.buttons[id].group = "off" if special else "driving"
	var flies := special and fleet.kind in ["heli", "plane"]
	var spots := {"rise": Vector2(_controls.size.x * 0.81, _controls.size.y * 0.56), "sink": Vector2(_controls.size.x * 0.81, _controls.size.y * 0.78)}
	for id: String in spots:
		_controls.buttons[id].from = spots[id] - _controls.size
	_controls.extra = ["flight"] if flies else []
	if not flies:
		_controls.groups.erase("flight")
	if fleet:
		var keys := float(Input.is_physical_key_pressed(KEY_SPACE)) - float(Input.is_physical_key_pressed(KEY_C))
		var held := float(_controls.buttons.rise.down > 0) - float(_controls.buttons.sink.down > 0)
		fleet.lift_input = clampf(held + keys, -1.0, 1.0) if special else 0.0
	_controls.queue_redraw()
