extends CharacterBody3D
class_name Civilian
## One townsperson: senses, a short memory, a nature of their own, a day to get
## through, and a choice to make when something happens. Moved along the
## pavements by Crowd; no calls to anything outside the game.

const SIGHT := 28.0
const HALF_FOV := deg_to_rad(70.0)
const HEARING := {"gunshot": 45.0, "crash": 35.0, "horn": 22.0, "shout": 18.0, "footsteps": 6.0, "talk": 5.0}
const MEMORY_SECONDS := 60.0

var who := "Chidi"
var role := "commuter"
var crowd: Crowd
var routine: Array = []
var step := 0
## What they are about: "go", "do", "flee", "hide", "inside", "cower",
## "investigate", "help", "talk", "greet", "wait_bus", "riding", "down".
var state := "do"
var time_left := 0.0
var route := PackedVector3Array()
var route_index := 0
var health := 60
## Newest last: {what, at, when}.
var memory: Array = []
var bravery := 0.5
var calm := 0.5
var friendly := 0.5
var curious := 0.5
var body: CivilianVisual
var walk_speed := 1.4
var follows: Civilian
var partner: Civilian
var shown_clip := "idle"
var bus: Traffic.TrafficCar
## An office worker's desk upstairs; null for everyone else.
var work: OfficeDay
var _greeted := -100.0
var _think := 0.0
var _owed := 0.0
var _shape: CollisionShape3D

func setup(name_of: String, job: String, nature_seed: int) -> void:
	who = name_of
	role = job
	name = "%s_%d" % [name_of, nature_seed]
	var luck := RandomNumberGenerator.new()
	luck.seed = nature_seed
	bravery = luck.randf()
	calm = luck.randf()
	friendly = luck.randf()
	curious = luck.randf()
	walk_speed = luck.randf_range(1.15, 1.55)
	if role == "elder":
		walk_speed = 0.85
	if role in ["police", "security"]:
		bravery = maxf(bravery, 0.85)
		calm = maxf(calm, 0.8)

func _ready() -> void:
	add_to_group("pedestrians")
	add_to_group("civilians")
	collision_layer = Projectile.CAR
	collision_mask = 0
	_shape = CollisionShape3D.new()
	_shape.shape = CapsuleShape3D.new()
	_shape.shape.radius = 0.3
	_shape.shape.height = 1.7
	_shape.position.y = 0.86
	add_child(_shape)

# ------------------------------------------------------------------- senses

## Eyes only: within range, in front, and nothing solid in between.
func sees(point: Vector3) -> bool:
	var offset := point - global_position
	if offset.length() > SIGHT:
		return false
	if offset.length() > 3.0 and (-global_basis.z).angle_to(Vector3(offset.x, 0, offset.z)) > HALF_FOV:
		return false
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.6, point + Vector3.UP * 1.2, Projectile.WORLD)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

## Ears: they learn where the sound was, not where anyone is now.
func hear(what: String, at: Vector3, radius := -1.0) -> void:
	if state in ["down", "riding", "inside"]:
		return
	var reach: float = radius if radius > 0.0 else HEARING.get(what, 10.0)
	if global_position.distance_to(at) > reach:
		return
	if state == "office":
		# Upstairs there is nowhere to run: they get down by the desk.
		if what in ["gunshot", "crash", "shout"]:
			remember("danger" if what == "shout" else what, at)
			work.scare()
		return
	if what in ["gunshot", "crash"]:
		var known := recall(what, at, 12.0)
		remember(what, at)
		# The same trouble again only matters if they are not already dealing with it.
		if known.is_empty() or state not in ["flee", "hide", "cower", "investigate"]:
			_react(what, at)
	elif what == "horn":
		step_aside(at)
	elif what == "shout" and state not in ["flee", "hide", "cower"]:
		remember("danger", at)
		_react("warning", at)
	elif what == "footsteps" and state in ["do", "go"] and curious > 0.5:
		face(at)

func remember(what: String, at: Vector3) -> void:
	memory.append({"what": what, "at": at, "when": crowd.clock})
	if memory.size() > 8:
		memory.remove_at(0)

## The latest memory of a thing, if it is still fresh; {} otherwise.
func recall(what: String, near := Vector3.INF, within := 20.0) -> Dictionary:
	for i in range(memory.size() - 1, -1, -1):
		var item: Dictionary = memory[i]
		if crowd.clock - item.when > MEMORY_SECONDS:
			continue
		if item.what == what and (near == Vector3.INF or item.at.distance_to(near) < within):
			return item
	return {}

func dangerous(at: Vector3) -> bool:
	return not recall("gunshot", at, 25.0).is_empty() or not recall("danger", at, 25.0).is_empty()

# ----------------------------------------------------------------- deciding

## Scores each thing they could do about it and takes the best.
func choose_response(what: String, at: Vector3) -> String:
	var close := clampf(1.0 - global_position.distance_to(at) / 45.0, 0.0, 1.0)
	var official := role in ["police", "security"]
	var scores := {
		"investigate": (1.6 if official else curious * bravery * (0.9 if what == "crash" else 0.5) * (1.0 - close * 0.5)),
		"flee": 0.0 if official else (1.0 - bravery) * (0.5 + close) * (0.4 if what == "crash" else 1.0),
		"hide": 0.0 if official else (1.0 - calm) * (1.0 - bravery * 0.5) * (1.0 if crowd.refuge(global_position).distance_to(global_position) < 20.0 else 0.2),
		"cower": 0.0 if official else close * close * (1.0 - bravery) * 1.3,
		"call": 0.0 if official else calm * friendly * 0.8,
		"carry_on": 0.15 + (0.6 if what == "crash" else 0.0) * calm,
	}
	var best := "carry_on"
	for option: String in scores:
		if scores[option] > scores[best]:
			best = option
	return best

func _react(what: String, at: Vector3) -> void:
	var choice := choose_response("gunshot" if what == "warning" else what, at)
	# Those who care about others call out as they move.
	if what == "gunshot" and friendly > 0.65 and choice in ["flee", "hide"]:
		crowd.sound("shout", global_position, self)
	leave_company()
	match choice:
		"flee":
			state = "flee"
			time_left = randf_range(7.0, 12.0)
			set_route(crowd.away_from(global_position, at))
		"hide":
			state = "hide"
			set_route(crowd.path(global_position, crowd.refuge(global_position)))
		"cower":
			state = "cower"
			time_left = randf_range(6.0, 11.0)
			route = PackedVector3Array()
			face(at)
		"investigate":
			state = "investigate"
			time_left = 12.0
			set_route(crowd.path(global_position, at))
		"call":
			state = "cower"
			shown_clip = "phone"
			time_left = 5.0
			route = PackedVector3Array()
			crowd.report(at)
	show_state()

## Out of the way of something coming from `at`.
func step_aside(at: Vector3) -> void:
	if state in ["down", "riding", "inside", "office", "cower"]:
		return
	var from := Vector3(global_position.x - at.x, 0, global_position.z - at.z)
	var side := from.normalized().cross(Vector3.UP)
	if side.dot(from) < 0.0:
		side = -side
	global_position += (side * 0.8 + from.normalized() * 0.6)
	face(at)

func face(point: Vector3) -> void:
	var offset := point - global_position
	if Vector2(offset.x, offset.z).length() > 0.05:
		rotation.y = atan2(-offset.x, -offset.z)

func leave_company() -> void:
	if partner:
		var other := partner
		partner = null
		if other.partner == self:
			other.partner = null
			if other.state in ["talk", "greet"]:
				other.begin_step()

func talk_with(other: Civilian, seconds: float) -> void:
	for pair: Array in [[self, other], [other, self]]:
		var one: Civilian = pair[0]
		one.partner = pair[1]
		one.state = "talk"
		one.time_left = seconds
		one.route = PackedVector3Array()
		one.face(pair[1].global_position)
		one.shown_clip = "talk"
		one.show_state()

func greet(point: Vector3) -> void:
	_greeted = crowd.clock
	state = "greet"
	time_left = 2.5
	face(point)
	shown_clip = "wave"
	show_state()

func may_greet() -> bool:
	return crowd.clock - _greeted > 40.0

# ------------------------------------------------------------------- the day

func set_route(points: PackedVector3Array) -> void:
	route = points
	route_index = 0

func begin_step() -> void:
	partner = null
	# Knocked down indoors, they get up and carry on where they were.
	if work and work.indoors():
		state = "office"
		show_state()
		return
	if routine.is_empty():
		state = "do"
		shown_clip = "idle"
		time_left = 10.0
		show_state()
		return
	var task: Dictionary = routine[step % routine.size()]
	if task.has("hours"):
		var hours: Vector2 = task.hours
		if crowd.hour < hours.x or crowd.hour >= hours.y:
			step += 1
			if step % routine.size() != 0:
				begin_step()
			else:
				state = "do"
				time_left = 5.0
			return
	state = "go"
	set_route(crowd.path(global_position, task.at))
	show_state()

func _arrived() -> void:
	var task: Dictionary = routine[step % routine.size()] if not routine.is_empty() else {}
	match state:
		"go":
			match task.get("do", "wait"):
				"office":
					work.start()
				"bus":
					state = "wait_bus"
					time_left = 30.0
					shown_clip = "phone" if curious > 0.6 else "idle"
				"inside":
					state = "inside"
					time_left = task.get("secs", 30.0)
				_:
					state = "do"
					time_left = task.get("secs", 10.0)
					shown_clip = task.get("clip", "idle")
					if task.has("look"):
						face(task.look)
		"hide":
			state = "inside"
			time_left = randf_range(20.0, 35.0)
		"flee":
			state = "cower"
			time_left = 5.0
		"investigate":
			shown_clip = "look"
		"help":
			if is_instance_valid(follows_help) and follows_help.state == "down":
				face(follows_help.global_position)
				shown_clip = "talk"
				follows_help.time_left = minf(follows_help.time_left, 3.0)
			state = "do"
			time_left = 4.0
	show_state()

var follows_help: Civilian

func help(other: Civilian) -> void:
	leave_company()
	follows_help = other
	state = "help"
	set_route(PackedVector3Array([other.global_position + Vector3(0.9, 0, 0)]))
	show_state()

func finish_step() -> void:
	step += 1
	begin_step()

## One slice of life, `delta` seconds long.
func advance(delta: float) -> void:
	time_left -= delta
	match state:
		"go", "flee", "hide", "investigate", "help":
			_walk(delta)
			if state == "investigate" and time_left <= 0.0:
				remember("checked", global_position)
				begin_step()
			elif state == "flee" and time_left <= 0.0:
				_arrived()
		"down":
			if time_left <= 0.0:
				if health <= 0:
					crowd.replace(self)
				else:
					_shape.disabled = false
					begin_step()
		"riding":
			crowd.ride(self, delta)
		"office":
			work.tick(delta)
			show_state()
		"wait_bus":
			crowd.wait_for_bus(self)
			if time_left <= 0.0:
				finish_step()
		"inside":
			if time_left <= 0.0:
				finish_step()
		_:
			if time_left <= 0.0:
				if state == "cower" or state == "greet":
					begin_step()
				else:
					finish_step()
	visible = state not in ["inside", "riding"]
	_shape.disabled = not visible or (state == "down" and health <= 0)

func _walk(delta: float) -> void:
	var speed := walk_speed
	if state == "flee" or state == "hide":
		speed = 3.4
	elif state == "investigate" or state == "help":
		speed = 2.6 if role in ["police", "security"] else walk_speed
	var left := speed * delta
	while left > 0.0 and route_index < route.size():
		var to := route[route_index]
		# Wait at the kerb for the lights, unless running for their life.
		if state == "go" and route_index > 0 and crowd.must_wait(global_position, route[route_index - 1], to):
			shown_clip = "idle"
			show_state()
			return
		var offset := to - global_position
		offset.y = 0.0
		var distance := offset.length()
		if distance <= left:
			global_position = to
			left -= distance
			route_index += 1
		else:
			global_position += offset / distance * left
			left = 0.0
		if distance > 0.05:
			rotation.y = atan2(-offset.x, -offset.z)
	var carrying := role == "trader" and state == "go"
	shown_clip = "run" if speed > 2.4 else ("carry_walk" if carrying else "walk")
	show_state()
	if route_index >= route.size() and state != "flee" or (state == "flee" and route_index >= route.size()):
		_arrived()

func show_state() -> void:
	if state == "cower" and shown_clip != "phone":
		shown_clip = "cower"
	elif state == "down":
		shown_clip = "fall"
	if body and (body.clip != shown_clip or shown_clip == "walk"):
		body.play(shown_clip, walk_speed / 1.3 if shown_clip == "walk" else 1.0)

# ------------------------------------------------------------------- harm

func take_damage(amount: int, from: Vector3, _point: Vector3) -> void:
	if health <= 0:
		return
	health -= amount
	knock_down(20.0 if health <= 0 else 7.0)
	crowd.sound("shout", global_position, self)
	crowd.report(from if health <= 0 else global_position)

func knock_down(seconds := 7.0) -> void:
	leave_company()
	state = "down"
	time_left = seconds
	route = PackedVector3Array()
	show_state()
