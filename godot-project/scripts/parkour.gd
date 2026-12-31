extends RefCounted
class_name Parkour
## Grounded free running: reads the geometry ahead and picks a move that a
## trained person could make. While a move is active it places the body itself,
## following the root motion the clips were authored with.

## Root paths of the clips at u = 0, 1/8 ... 1, as (height, distance).
const CURVES := {
	"ClimbUp_1m": [Vector2(0, 0), Vector2(0.13, 0.21), Vector2(0.25, 0.42), Vector2(0.38, 0.63), Vector2(0.5, 0.84), Vector2(0.63, 1.05), Vector2(0.75, 1.26), Vector2(0.88, 1.47), Vector2(1.0, 1.68)],
	"ClimbUp_2m": [Vector2(0, 0), Vector2(0, 0), Vector2(0.15, 0.13), Vector2(0.43, 0.36), Vector2(0.64, 0.54), Vector2(0.85, 0.71), Vector2(1.22, 1.02), Vector2(1.61, 1.35), Vector2(2.0, 1.68)],
}
## Where in ClimbUp_2m the arms are at full stretch, used as the hanging pose.
const HANG_U := 0.3
const HANG_DROP := 1.65   # feet below the ledge
const HANG_REACH := 0.43  # feet behind the wall face
const MAX_CATCH := 3.25   # highest ledge a standing jump reaches

## Vaults JUMP can pick from. run: least speed (m/s) needed. left, right: when
## that hand is on top of the obstacle, as it is in the clip.
const VAULTS := {
	"Safety vault": {"clip": "SafetyVault", "run": 0.0, "right": [0.14, 0.44]},
	"Speed vault": {"clip": "PK_Speed_Vault", "run": 2.5, "left": [0.2, 0.52]},
	"Lazy vault": {"clip": "PK_Lazy_Vault", "run": 0.0, "right": [0.24, 0.58]},
	"Kong vault": {"clip": "PK_Kong_Vault", "run": 2.5, "left": [0.2, 0.52], "right": [0.2, 0.52]},
	"Thief vault": {"clip": "PK_Thief_Vault", "run": 0.0, "right": [0.22, 0.47]},
	"Dash vault": {"clip": "PK_Dash_Vault", "run": 3.0, "left": [0.4, 0.62], "right": [0.4, 0.62]},
	"Reverse vault": {"clip": "PK_Reverse_Vault", "run": 0.0, "left": [0.2, 0.48], "right": [0.2, 0.48]},
	"Turn vault": {"clip": "PK_Turn_Vault", "run": 0.0, "left": [0.2, 0.5], "right": [0.2, 0.5], "turns": true},
	"Wall-spin vault": {"clip": "PK_Wall_Spin", "run": 0.0, "left": [0.2, 0.56], "right": [0.2, 0.48]},
}
## Ways up a wall between chest and fingertip height.
const CLIMBS := {
	"Ledge climb-up": {"clip": "", "run": 0.0, "time": 1.15},
	"Running wall climb": {"clip": "PK_Wall_Climb_Run", "run": 2.5, "time": 1.15},
	"Wall pop-up": {"clip": "PK_Wall_Pop_Up", "run": 0.0, "time": 1.0},
}
## Tricks in the open. go: metres travelled (negative: backwards).
const AERIALS := {
	"Front flip": {"clip": "PK_Front_Flip", "run": 2.5, "go": 2.8},
	"Side flip": {"clip": "PK_Side_Flip", "run": 0.0, "go": 1.6},
	"Aerial cartwheel": {"clip": "PK_Aerial_Cartwheel", "run": 2.5, "go": 2.6},
	"Backflip": {"clip": "PK_Backflip", "run": 0.0, "go": -0.9, "most": 2.5},
	"Corkscrew flip": {"clip": "PK_Corkscrew", "run": 2.5, "go": 2.6},
	"Dive roll": {"clip": "PK_Dive_Roll", "run": 2.5, "go": 3.0},
	"Cartwheel": {"clip": "PK_Cartwheel", "run": 0.0, "go": 1.9, "time": 1.2},
	"Front handspring": {"clip": "PK_Front_Handspring", "run": 2.5, "go": 2.6, "time": 1.2},
}

var player: UrbanPlayer
var move := ""
## The name of the move under way or last done.
var trick := ""
## When each move was last used, so that JUMP keeps changing.
var _used := {}
var _uses := 0
var _to := Vector3.ZERO
var _arc := 0.0
var _side_step := Vector3.ZERO
var _data := {}
var time := 0.0
var duration := 0.0

var _from := Vector3.ZERO
var _origin := Vector3.ZERO
var _into := Vector3.FORWARD
var _height := 0.0
var _face_point := Vector3.ZERO
## How far the top of the obstacle runs, and where each hand has been set down.
var _depth := 0.0
var _hands := [Vector3.INF, Vector3.INF]
var _length := 0.0
var _top := 0.0
var _clip := ""
var _blend := 0.0
var _velocity := Vector3.ZERO
var _side := 1.0
var _zip_a := Vector3.ZERO
var _zip_b := Vector3.ZERO
var _zip_t := 0.0
var _shimmy_phase := 0.0
var cooldown := 0.0
var wall_run_used := false
## How the body is travelling under the move, for when a hit breaks it.
var motion := Vector3.ZERO

func _init(owner: UrbanPlayer) -> void:
	player = owner

func active() -> bool:
	return move != ""

func hanging() -> bool:
	return move == "hang"

## Puts the hands on the lip of the ledge being climbed.
func _grip_ledge(weight: float) -> void:
	var face := _origin + _into * (HANG_REACH + 0.03)
	face.y = _top + 0.02
	player.visual.ik.hold_ledge(face, _into, weight)

## The lip of the obstacle being climbed or vaulted, as probed when starting.
func found_face(height: float) -> Vector3:
	return Vector3(_face_point.x, _from.y + height, _face_point.z)

func _grip_top(point: Vector3, weight: float) -> void:
	player.visual.ik.hold_ledge(point, _into, weight)

## One hand down on top of the obstacle for its part of a vault. The spot is
## chosen once, where the shoulder will be half way through, and then held, so
## that the body travels over a hand that stays put.
func _hand_on_top(side: int, window: Array, u: float) -> void:
	var weight := smoothstep(window[0], window[0] + 0.08, u) * (1.0 - smoothstep(window[1], window[1] + 0.1, u))
	if weight <= 0.0:
		return
	if _hands[side] == Vector3.INF:
		var shoulder := player.visual.ik.bone_point(["LeftArm", "RightArm"][side])
		var across := _into.cross(Vector3.UP)
		var middle: float = (window[0] + window[1]) * 0.5
		var along := (shoulder - _face_point).dot(_into) + _length * (middle - u)
		var aside := clampf((shoulder - _face_point).dot(across), -0.4, 0.4)
		var margin := minf(0.05, _depth * 0.5)
		var spot := _face_point + _into * clampf(along, margin, maxf(margin, _depth - margin)) + across * aside
		spot.y = _from.y + _height
		# The top under the spot, should it not be quite level.
		var top := _ray(spot + Vector3.UP * 0.3, spot + Vector3.DOWN * 0.3)
		if not top.is_empty():
			spot.y = top.position.y
		_hands[side] = spot
	player.visual.ik.plant_hand(side, _hands[side], _into, weight)

# ------------------------------------------------------------------ sensing

func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, Projectile.WORLD)
	query.exclude = [player.get_rid()]
	return player.get_world_3d().direct_space_state.intersect_ray(query)

## True when the player's own body fits with its feet at this point.
func fits(at: Vector3, height := 1.82) -> bool:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.34
	shape.height = height
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis(), at + Vector3.UP * (height * 0.5 + 0.06))
	query.collision_mask = Projectile.WORLD
	query.exclude = [player.get_rid()]
	return player.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

## The obstacle ahead, or {} when there is nothing to use.
## height: top above the feet. depth: how far the top extends.
func probe(direction: Vector3, reach: float) -> Dictionary:
	var feet := player.global_position
	var best: Dictionary = {}
	var distance := reach + 1.0
	var low := false
	for level in [0.35, 0.55, 0.9, 1.3, 1.8, 2.3, 2.8]:
		var start: Vector3 = feet + Vector3.UP * level
		var hit := _ray(start, start + direction * reach)
		if hit.is_empty() or absf(hit.normal.y) > 0.35:
			continue
		if level < 1.0:
			low = true
		var d := Vector2(hit.position.x - feet.x, hit.position.z - feet.z).length()
		if d < distance - 0.05:
			distance = d
			best = hit
	if best.is_empty():
		return {}
	var into := -Vector3(best.normal.x, 0.0, best.normal.z).normalized()
	if into.dot(direction) < 0.55:
		return {}
	var face := Vector3(best.position.x, feet.y, best.position.z)
	var above := face + into * 0.08 + Vector3.UP * 3.7
	var top := _ray(above, above + Vector3.DOWN * 3.75)
	if top.is_empty() or top.normal.y < 0.7:
		return {}
	var height: float = top.position.y - feet.y
	# Something with a gap underneath is a bar to slide under, not a wall.
	if height < 0.2 or (height < 2.0 and not low):
		return {}
	var depth := 0.1
	while depth < 1.6:
		var p := face + into * (depth + 0.2)
		p.y = top.position.y + 0.4
		var under := _ray(p, p + Vector3.DOWN * 0.7)
		if under.is_empty() or under.position.y < top.position.y - 0.25:
			break
		depth += 0.2
	return {"distance": distance, "into": into, "face": face, "top": top.position.y, "height": height, "depth": depth}

func _ground_below(at: Vector3) -> float:
	var hit := _ray(at + Vector3.UP * 0.6, at + Vector3.DOWN * 30.0)
	return hit.position.y if not hit.is_empty() else -INF

# ----------------------------------------------------------------- starting

## Moves that happen by themselves while running at something.
func try_auto(direction: Vector3, sprinting: bool) -> bool:
	var found := probe(direction, 0.75 if not sprinting else 1.25)
	if found.is_empty():
		return false
	if found.height <= 0.62:
		return _start_step(found)
	if not sprinting:
		return false
	if found.height <= 1.3 and found.depth <= 0.9 and _start_vault(found):
		return true
	return found.height <= 1.5 and _start_climb(found)

## The JUMP button: a move that suits whatever is in front, or beside, taking
## turns among those that do. False leaves it to an ordinary jump.
func try_jump(direction: Vector3, sprinting: bool) -> bool:
	var run := _run_speed()
	var found := probe(direction, 1.8 if sprinting else 1.5)
	if not found.is_empty():
		if found.height <= 1.3 and found.depth <= 0.9 and _start_vault(found):
			return true
		if found.height <= 1.5 and run > 2.5 and found.depth > 0.9 and _start_precision(found):
			return true
		if found.height <= 0.62:
			return _start_step(found)
		if found.height <= 1.5:
			return _start_climb(found)
		if found.height <= 2.45:
			return _start_climb(found)
		if found.height <= MAX_CATCH:
			return _start_catch(found)
	if _start_underbar(direction):
		return true
	if run > 3.0 and _start_gap_jump(direction):
		return true
	if sprinting and try_wall_run():
		return true
	if _start_wall_flip(direction):
		return true
	if _start_dismount(direction):
		return true
	return _start_aerial(direction, run)

func _run_speed() -> float:
	return Vector2(player.velocity.x, player.velocity.z).length()

## The eligible move used longest ago; earlier in the list wins a tie.
func _pick(eligible: Array) -> String:
	var best: String = eligible[0]
	for name: String in eligible:
		if int(_used.get(name, 0)) < int(_used.get(best, 0)):
			best = name
	return best

func _called(name: String) -> void:
	trick = name
	_uses += 1
	_used[name] = _uses
	player.trick_started.emit(name)

func _begin(name: String, seconds: float) -> void:
	move = name
	time = 0.0
	duration = seconds
	_from = player.global_position
	motion = Vector3.ZERO
	player.velocity = Vector3.ZERO
	player.cancel_weapon()

func _face(direction: Vector3) -> void:
	player.rotation.y = atan2(-direction.x, -direction.z)

func _start_step(found: Dictionary) -> bool:
	var length := clampf(found.distance + 0.65, 0.8, 2.0)
	var end: Vector3 = player.global_position + found.into * length
	end.y = found.top
	if not fits(end):
		return false
	_into = found.into
	_height = found.height
	_length = length
	_begin("step", clampf(length / 3.4, 0.28, 0.6))
	_face(_into)
	trick = "Step up"
	return true

func _start_vault(found: Dictionary) -> bool:
	var centre: float = found.distance + found.depth * 0.5
	_into = found.into
	_face_point = found.face
	_origin = player.global_position + _into * clampf(centre - 1.35, -0.7, 0.6)
	_length = maxf(2.9, centre + found.depth * 0.5 + 0.75 - (_origin - player.global_position).dot(_into))
	var landing := _origin + _into * _length
	var ground := _ground_below(Vector3(landing.x, found.top, landing.z))
	if ground > found.top - 0.4 or not fits(Vector3(landing.x, maxf(ground, player.global_position.y - 3.0), landing.z)):
		return false
	_height = found.height
	_depth = found.depth
	_hands = [Vector3.INF, Vector3.INF]
	var run := _run_speed()
	var name := _pick(VAULTS.keys().filter(func(n): return run >= float(VAULTS[n].run)))
	_data = VAULTS[name]
	_begin("vault", maxf(_length / clampf(run, 3.6, 5.8), player.visual.clip_length(_data.clip) * 0.85))
	_face(_into)
	_called(name)
	return true

func _start_climb(found: Dictionary) -> bool:
	var tall: bool = found.height > 1.5
	_into = found.into
	_height = found.height
	_clip = "ClimbUp_2m" if tall else "ClimbUp_1m"
	_face_point = found.face
	_origin = player.global_position + _into * (found.distance - (0.75 if tall else 0.7))
	var end := _origin + _into * 1.68
	end.y = found.top
	if not fits(end):
		return false
	var run := _run_speed()
	var name := "Climb-up"
	_data = {"clip": ""}
	if tall:
		name = _pick(CLIMBS.keys().filter(func(n): return run >= float(CLIMBS[n].run)))
		_data = CLIMBS[name]
	_begin("climb", 1.15 if tall else 0.72)
	_face(_into)
	_called(name)
	return true

## A running leap up on to a wide, low surface.
func _start_precision(found: Dictionary) -> bool:
	var land: Vector3 = player.global_position + found.into * (found.distance + 0.55)
	land.y = found.top
	if not fits(land):
		return false
	_into = found.into
	_fly("Precision leap", "PK_Precision_Leap", land, 0.35, 0.8)
	return true

## Through under a bar with the hands on it.
func _start_underbar(direction: Vector3) -> bool:
	var feet := player.global_position
	for low: float in [0.3, 0.6, 0.85]:
		if not _ray(feet + Vector3.UP * low, feet + Vector3.UP * low + direction * 2.2).is_empty():
			return false
	for level: float in [1.2, 1.4, 1.6]:
		var hit := _ray(feet + Vector3.UP * level, feet + Vector3.UP * level + direction * 1.8)
		if hit.is_empty() or absf(hit.normal.y) > 0.35:
			continue
		var into := -Vector3(hit.normal.x, 0.0, hit.normal.z).normalized()
		if into.dot(direction) < 0.6:
			return false
		var distance := Vector2(hit.position.x - feet.x, hit.position.z - feet.z).length()
		var end := feet + into * (distance + 1.5)
		if not fits(end) or not fits(feet + into * (distance + 0.3), 0.8):
			return false
		_into = into
		_face_point = hit.position
		var bar := _ray(hit.position + into * 0.05 + Vector3.UP * 0.5, hit.position + into * 0.05)
		if not bar.is_empty():
			_face_point.y = bar.position.y
		_length = distance + 1.5
		_data = {"clip": "PK_Underbar"}
		_begin("underbar", 0.85)
		player.set_body_height(0.85)
		_face(into)
		_called("Underbar swing-through")
		return true
	return false

## Across a drop to ground at about this height.
func _start_gap_jump(direction: Vector3) -> bool:
	var feet := player.global_position
	var gap := false
	for i in range(2, 13):
		var at := feet + direction * (i * 0.5)
		var ground := _ground_below(at)
		if ground < feet.y - 1.2:
			gap = true
		elif gap and absf(ground - feet.y) < 0.5:
			var land := feet + direction * (i * 0.5 + 0.6)
			land.y = _ground_below(land)
			if absf(land.y - ground) > 0.3 or not fits(land):
				return false
			_into = direction
			_fly("Long-distance gap jump", "PK_Gap_Jump", land, 0.7, clampf(feet.distance_to(land) / 5.5, 0.8, 1.2))
			return true
	return false

## Up a wall too tall to climb, and over backwards.
func _start_wall_flip(direction: Vector3) -> bool:
	if _run_speed() < 2.5:
		return false
	var start := player.global_position + Vector3.UP * 1.3
	var hit := _ray(start, start + direction * 1.7)
	if hit.is_empty() or absf(hit.normal.y) > 0.2:
		return false
	var into := -Vector3(hit.normal.x, 0.0, hit.normal.z).normalized()
	if into.dot(direction) < 0.85:
		return false
	# It has to be taller than anything that could be climbed instead.
	var high := player.global_position + Vector3.UP * 3.4
	if _ray(high, high + into * 2.0).is_empty():
		return false
	var distance := Vector2(hit.position.x - start.x, hit.position.z - start.z).length()
	var land := player.global_position + into * (distance - 1.9)
	if not fits(land) or absf(_ground_below(land) - player.global_position.y) > 0.3:
		return false
	_into = into
	_side_step = into * (distance - 0.55)
	_fly("Wall flip", "PK_Wall_Flip", land, 0.15, 1.15)
	return true

## Off the edge of a height, down to the ground.
func _start_dismount(direction: Vector3) -> bool:
	var feet := player.global_position
	if _ground_below(feet + direction * 1.0) > feet.y - 1.2:
		return false
	var land := feet + direction * 2.2
	land.y = _ground_below(land)
	if land.y < feet.y - 4.5 or land.y > feet.y - 1.2 or not fits(land):
		return false
	_into = direction
	_fly("Wall dismount", "PK_Dismount", land, 0.3, 1.0)
	return true

## Room enough to leave the ground, travel and land on the same level.
func _clear_for(direction: Vector3, go: float) -> bool:
	var feet := player.global_position
	var way := direction * signf(go)
	var reach := absf(go)
	for level: float in [0.4, 1.1, 1.9, 2.5]:
		if not _ray(feet + Vector3.UP * level, feet + Vector3.UP * level + way * (reach + 0.45)).is_empty():
			return false
	for part: float in [0.5, 1.0]:
		var at := feet + way * reach * part
		if absf(_ground_below(at) - feet.y) > 0.25 or not fits(at):
			return false
	return true

func _start_aerial(direction: Vector3, run: float) -> bool:
	var eligible := AERIALS.keys().filter(func(n):
		var a: Dictionary = AERIALS[n]
		return run >= float(a.run) and run <= float(a.get("most", 99.0)) and _clear_for(direction, a.go))
	if eligible.is_empty():
		return false
	var name := _pick(eligible)
	var data: Dictionary = AERIALS[name]
	_into = direction
	_fly(name, data.clip, player.global_position + direction * float(data.go), 0.0,
		float(data.get("time", player.visual.clip_length(data.clip))))
	return true

## A move that carries the body to a landing place by itself.
func _fly(name: String, clip: String, land: Vector3, arc: float, seconds: float) -> void:
	_data = {"clip": clip}
	_to = land
	_arc = arc
	_begin("aerial", seconds)
	_face(_into)
	_called(name)

func _hang_point(found: Dictionary) -> Vector3:
	var at: Vector3 = found.face - found.into * HANG_REACH
	at.y = found.top - HANG_DROP
	return at

func _start_catch(found: Dictionary) -> bool:
	var end: Vector3 = found.face + found.into * 0.6
	end.y = found.top
	_into = found.into
	_top = found.top
	_origin = _hang_point(found)
	_begin("catch", 0.45)
	_face(_into)
	_called("Cat leap and wall catch")
	return true

## Catching a ledge in mid air (a cat leap, or saving a short jump).
func try_catch(direction: Vector3) -> bool:
	if cooldown > 0.0 or player.velocity.y > 2.5:
		return false
	var found := probe(direction, 0.75)
	if found.is_empty() or found.height < 1.25 or found.height > 2.35:
		return false
	return _start_catch(found)

func try_wall_run() -> bool:
	if wall_run_used:
		return false
	var flat := Vector3(player.velocity.x, 0.0, player.velocity.z)
	if flat.length() < 4.0:
		return false
	var forward := flat.normalized()
	for side in [-1.0, 1.0]:
		var across: Vector3 = forward.cross(Vector3.UP) * side
		var start := player.global_position + Vector3.UP * 1.6
		var hit := _ray(start, start + across * 1.0)
		if hit.is_empty() or absf(hit.normal.y) > 0.2 or absf(forward.dot(hit.normal)) > 0.6:
			continue
		var along := forward.slide(hit.normal).normalized()
		_into = -Vector3(hit.normal.x, 0.0, hit.normal.z).normalized()
		if _pick(["Wall run", "Tic-tac wall rebound"]) == "Tic-tac wall rebound" and player.is_on_floor():
			var land: Vector3 = player.global_position + along * 2.8 - _into * 0.7
			if fits(land) and absf(_ground_below(land) - player.global_position.y) < 0.3:
				_side_step = player.global_position + along * 1.1 + _into * maxf(0.0, start.distance_to(hit.position) - 0.45) - player.global_position
				_into = along
				_fly("Tic-tac wall rebound", "PK_Tic_Tac", land, 0.55, 0.95)
				return true
		_side = side
		_velocity = along * clampf(flat.length(), 5.0, 6.8)
		_velocity.y = 3.2
		wall_run_used = true
		_begin("wall_run", 0.95)
		_face(along)
		_called("Wall run")
		return true
	return false

func start_slide(direction: Vector3) -> bool:
	_into = direction
	_velocity = direction * 7.4
	_begin("slide", 0.85)
	player.set_body_height(0.85)
	_face(direction)
	return true

func start_roll(direction: Vector3) -> void:
	_into = direction
	_begin("roll", 0.85)
	_face(direction)
	_called("Shoulder roll")

## Turning round at an edge and lowering into a hang instead of jumping off.
func try_climb_down(direction: Vector3) -> bool:
	var feet := player.global_position
	for reach in [0.35, 0.6, 0.85, 1.1]:
		var out: Vector3 = feet + direction * reach
		if _ground_below(out) > feet.y - 1.9:
			continue
		var back := out + Vector3.DOWN * 0.15
		var wall := _ray(back, back - direction * (reach + 0.4))
		if wall.is_empty():
			return false
		_into = -Vector3(wall.normal.x, 0.0, wall.normal.z).normalized()
		_top = feet.y
		var face := Vector3(wall.position.x, feet.y, wall.position.z)
		_origin = _hang_point({"face": face, "into": _into, "top": _top})
		_begin("lower", 0.8)
		return true
	return false

func start_zip(a: Vector3, b: Vector3) -> void:
	_zip_a = a
	_zip_b = b
	_zip_t = 0.0
	_begin("zip", a.distance_to(b) / 7.0)
	_face(Vector3(b.x - a.x, 0.0, b.z - a.z).normalized())

# ---------------------------------------------------------------- updating

func cancel() -> void:
	if move == "":
		return
	move = ""
	_side_step = Vector3.ZERO
	player.set_body_height(1.82)
	player.visual.end_pose()
	cooldown = 0.35

## A blow or a bullet breaks the move. Returns how fast the body was going and
## whether it is enough to take him off his feet.
func knock_out(heavy: bool) -> Dictionary:
	if move == "":
		return {}
	var broken := move
	var feet := player.global_position
	var ground := _ground_below(feet)
	var high := maxf(0.0, feet.y - ground) if ground > -INF else 10.0
	var going := motion.limit_length(7.0)
	going.y = clampf(going.y, -6.0, 2.0)
	# A jump that has not been carried by the parkour keeps its own speed.
	if broken in ["leap", "slide", "roll"]:
		going = player.velocity
	var landing := _from + _into * _length if broken != "vault" else _origin + _into * _length
	var start := _from
	cancel()
	_stand_clear(start, landing)
	var off_feet := heavy or high > 0.3 or broken not in ["step", "climb", "pull_up"]
	return {"fall": off_feet, "velocity": going, "high": high}

## Cut off half way over something, a standing body may be inside it. Moves to
## the nearest place it fits: up on top, on towards the landing, or back.
func _stand_clear(start: Vector3, landing: Vector3) -> void:
	var at := player.global_position
	if fits(at):
		return
	var options: Array[Vector3] = []
	for up: float in [0.15, 0.3, 0.5, 0.7, 0.95, 1.2, 1.5]:
		options.append(at + Vector3.UP * up)
	for share: float in [0.2, 0.4, 0.6, 0.8, 1.0]:
		options.append(at.lerp(start, share))
		options.append(at.lerp(Vector3(landing.x, at.y, landing.z), share))
	options.sort_custom(func(a, b): return at.distance_squared_to(a) < at.distance_squared_to(b))
	for option in options:
		if fits(option):
			player.global_position = option
			return
	player.global_position = start

## Leaving a move: stand on the floor again, keeping some momentum.
func _finish(momentum := 0.0) -> void:
	var direction := _into
	cancel()
	cooldown = 0.12
	player.velocity = direction * momentum
	player.reset_fall()

func _curve(clip: String, u: float) -> Vector2:
	var points: Array = CURVES[clip]
	var x := clampf(u, 0.0, 1.0) * 8.0
	var i := mini(int(x), 7)
	return points[i].lerp(points[i + 1], x - i)

func _show(clip: String, u: float) -> void:
	player.visual.pose(clip, u * player.visual.clip_length(clip))

## input: the stick relative to the camera, in world space.
func update(delta: float, input: Vector3, jump: bool, drop: bool) -> void:
	var was := player.global_position
	_advance(delta, input, jump, drop)
	motion = (player.global_position - was) / maxf(delta, 0.001)

func _advance(delta: float, input: Vector3, jump: bool, drop: bool) -> void:
	time += delta
	var u := clampf(time / maxf(duration, 0.01), 0.0, 1.0)
	var settle := smoothstep(0.0, 0.25, u)
	match move:
		"step":
			var at := _from + _into * _length * u
			at.y = _from.y + _height * smoothstep(0.0, 0.6, u)
			player.global_position = at
			_show("StepUp", u)
			if u >= 1.0:
				_finish(3.4)
		"vault":
			var at := _from.lerp(_origin, smoothstep(0.0, 0.3, u)) + _into * _length * u
			at.y = _from.y + sin(PI * u) * maxf(0.0, _height - 0.8)
			player.global_position = at
			_show(_data.clip, u)
			for side in 2:
				var key: String = ["left", "right"][side]
				if _data.has(key):
					_hand_on_top(side, _data[key], u)
			if u >= 1.0:
				if _data.has("turns"):
					# He comes down facing the way he came.
					player.rotation.y += PI
					_finish(0.0)
				else:
					_finish(4.4)
		"climb":
			var authored := 2.0 if _clip == "ClimbUp_2m" else 1.0
			var path := _curve(_clip, u)
			var at := _from.lerp(_origin, settle) + _into * path.y
			at.y = _from.y + path.x / authored * _height
			player.global_position = at
			_show(_clip if _data.clip == "" else _data.clip, u)
			_grip_top(found_face(_height), smoothstep(0.1, 0.3, u) * (1.0 - smoothstep(0.55, 0.75, u)))
			if u >= 1.0:
				_finish(1.0)
		"catch":
			player.global_position = _from.lerp(_origin, smoothstep(0.0, 1.0, u)) + Vector3.UP * sin(PI * u) * 0.15
			_show("Ledge_Grab", u)
			_grip_ledge(smoothstep(0.35, 0.9, u))
			if u >= 1.0:
				move = "hang"
				time = 0.0
		"lower":
			var out := -_into * sin(PI * u) * 0.25
			var at := _from.lerp(_origin, smoothstep(0.15, 1.0, u)) + out
			player.global_position = at
			player.rotation.y = lerp_angle(player.rotation.y, atan2(-_into.x, -_into.z), minf(1.0, delta * 9.0))
			_show("Lower", u)
			_grip_ledge(smoothstep(0.3, 0.9, u))
			if u >= 1.0:
				move = "hang"
				time = 0.0
		"hang":
			_hang(delta, input, jump, drop)
		"pull_up":
			var progress := lerpf(HANG_U, 1.0, u)
			var path := _curve("ClimbUp_2m", progress)
			var base := _curve("ClimbUp_2m", HANG_U)
			var at := _from + _into * (path.y - base.y)
			at.y = lerpf(_from.y, _top + 0.02, (path.x - base.x) / (2.0 - base.x))
			player.global_position = at
			_show(_data.clip, u)
			# The hands let go once the chest is over the lip.
			_grip_ledge(1.0 - smoothstep(0.25, 0.55, u))
			if u >= 1.0:
				_finish(0.5)
		"wall_run":
			_velocity.y -= 8.0 * delta
			var at := player.global_position + _velocity * delta
			var chest := at + Vector3.UP * 1.3
			var wall := _ray(chest, chest + _into * 1.0)
			var clip := "WallRun_L_Loop" if _side < 0.0 else "WallRun_R_Loop"
			player.visual.pose(clip, fmod(time, player.visual.clip_length(clip)))
			player.visual.ik.run_wall(_into)
			if jump:
				var away := (-_into * 0.75 + _velocity.normalized()).normalized()
				_velocity = away * 6.0 + Vector3.UP * 5.2
				_data = {"clip": "PK_Wall_Jump"}
				_begin("leap", 0.7)
				_velocity = away * 6.0 + Vector3.UP * 5.2
				_face(Vector3(away.x, 0.0, away.z).normalized())
				_into = Vector3(away.x, 0.0, away.z).normalized()
				_called("Wall run into a jump")
			elif u >= 1.0 or wall.is_empty() or not fits(at):
				_leap(Vector3(_velocity.x, 0.0, _velocity.z) - _into * 1.5)
			else:
				# Stay a shoulder's width off the wall.
				at += _into * ((Vector2(wall.position.x - at.x, wall.position.z - at.z).length()) - 0.42)
				player.global_position = at
		"aerial":
			var w := smoothstep(0.0, 1.0, u) if _arc > 0.0 else u
			var at := _from.lerp(_to, w)
			if _side_step != Vector3.ZERO:
				# Out to the wall first, then on to the landing.
				var mid := _from + _side_step
				at = _from.lerp(mid, w / 0.4) if w < 0.4 else mid.lerp(_to, (w - 0.4) / 0.6)
			at.y = lerpf(_from.y, _to.y, w) + sin(PI * u) * _arc
			player.global_position = at
			_show(_data.clip, u)
			if u >= 1.0:
				player.global_position = _to
				_finish(minf(4.0, _from.distance_to(_to) / duration))
		"leap":
			_velocity.y -= 18.0 * delta
			player.velocity = _velocity
			player.move_and_slide()
			_show(_data.clip, u)
			if u >= 1.0 or (time > 0.15 and player.is_on_floor()):
				var carried := Vector3(player.velocity.x, player.velocity.y, player.velocity.z)
				cancel()
				player.velocity = carried
				player.reset_fall()
		"underbar":
			var at := _from + _into * _length * u
			player.global_position = at
			_show(_data.clip, u)
			var held := smoothstep(0.08, 0.2, u) * (1.0 - smoothstep(0.58, 0.7, u))
			if held > 0.0:
				for side in 2:
					var across := _into.cross(Vector3.UP) * (-0.2 if side == 0 else 0.2)
					player.visual.ik.plant_hand(side, _face_point + _into * 0.05 + across, _into, held)
			if u >= 1.0:
				_finish(4.0)
		"slide":
			var headroom := fits(player.global_position)
			var speed := maxf(2.6, _velocity.length() - 5.0 * delta)
			_velocity = _into * speed
			player.velocity = Vector3(_velocity.x, -4.0, _velocity.z)
			player.move_and_slide()
			if time < 0.6:
				_show("Slide_Start", time / 0.83)
			elif not headroom or time < duration:
				player.visual.pose("Slide_Loop", fmod(time, 2.0))
			else:
				_show("Slide_Exit", clampf((time - duration) / 0.35, 0.0, 1.0))
			if headroom and time >= duration + 0.3:
				_finish(3.0)
			elif time > 4.0:
				_finish(0.0)
		"roll":
			player.velocity = _into * lerpf(5.0, 3.2, u)
			player.velocity.y = -4.0
			player.move_and_slide()
			_show("PK_Shoulder_Roll", u)
			if u >= 1.0:
				# Up and straight back into the run.
				_finish(4.4)
		"zip":
			_zip_t = minf(1.0, _zip_t + delta / duration * smoothstep(0.0, 0.5, time) * 1.1)
			var at := _zip_a.lerp(_zip_b, _zip_t) - Vector3.UP * 2.0
			player.global_position = _from.lerp(at, smoothstep(0.0, 0.3, time))
			player.visual.pose("Zip_Hang", fmod(time, 1.2))
			# The trolley sits on the cable straight above the rider.
			var cable := _zip_b - _zip_a
			var above := player.global_position + Vector3.UP * 2.0
			player.visual.ride_cable(_zip_a + cable * clampf((above - _zip_a).dot(cable) / cable.length_squared(), 0.0, 1.0))
			if jump or drop or _zip_t >= 1.0:
				var carried := (_zip_b - _zip_a).normalized() * 3.0
				_leap(Vector3(carried.x, 0.0, carried.z))

func _leap(velocity: Vector3) -> void:
	cancel()
	cooldown = 0.45
	player.velocity = velocity
	player.reset_fall()
	if Vector2(velocity.x, velocity.z).length() > 0.5:
		_face(Vector3(velocity.x, 0.0, velocity.z).normalized())

func _hang(delta: float, input: Vector3, jump: bool, drop: bool) -> void:
	var tangent := _into.cross(Vector3.UP)
	var sideways := input.dot(tangent)
	var toward := input.dot(_into)
	if drop:
		_leap(-_into * 0.8)
		return
	if jump:
		if toward < -0.5:
			# Back eject: push off the wall with the legs.
			_leap(-_into * 4.6 + Vector3.UP * 4.6)
			return
		var end := player.global_position + _into * 1.45
		end.y = _top
		if fits(end):
			_pull_up()
			return
		# Nothing to stand on: a narrow wall gets climbed over.
		var over := player.global_position + _into * 1.1
		over.y = _top + 0.3
		if fits(over):
			_pull_up()
			return
	var shimmy := 0.0
	if absf(sideways) > 0.35 and absf(sideways) > absf(toward):
		shimmy = signf(sideways)
		var next := player.global_position + tangent * shimmy * 0.9 * delta
		# Only move while both the wall and its lip carry on.
		var reach := next + tangent * shimmy * 0.25 + Vector3.UP * (HANG_DROP - 0.15)
		var wall := _ray(reach, reach + _into * (HANG_REACH + 0.25))
		var lip := reach + _into * (HANG_REACH + 0.08) + Vector3.UP * 0.6
		var ledge := _ray(lip, lip + Vector3.DOWN * 0.9)
		if not wall.is_empty() and not ledge.is_empty() and absf(ledge.position.y - _top) < 0.12:
			player.global_position = next
			if _shimmy_phase == 0.0:
				_called("Ledge shimmy")
		else:
			shimmy = 0.0
	if shimmy == 0.0:
		_shimmy_phase = 0.0
		player.visual.pose("Hang", fmod(time, 2.0))
	else:
		_shimmy_phase = fmod(_shimmy_phase + delta, 0.8)
		player.visual.pose("Shimmy_R" if shimmy > 0.0 else "Shimmy_L", _shimmy_phase)
	_grip_ledge(1.0)

func _pull_up() -> void:
	var name := _pick(["Ledge grab and climb-up", "Muscle-up"])
	var muscle := name == "Muscle-up"
	_data = {"clip": "PK_Muscle_Up" if muscle else "Pull_Up"}
	_begin("pull_up", 1.15 if muscle else 0.85)
	_called(name)
