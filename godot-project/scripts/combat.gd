extends RefCounted
class_name Fighter
## Close combat for one body, shared by the operator and the raiders.
## Attacks are data: add a move to MOVES and name it in a chain.

signal landed(victim: Fighter, move: Dictionary, result: String)

## clip window from..to (seconds) is played over `time`; `hit` is the fraction
## at which the blow lands. guard: how much a block is worn down.
const MOVES := {
	"jab":      {"clip": "Punch_Jab", "from": 0.08, "to": 0.55, "time": 0.36, "hit": 0.36, "reach": 1.9, "damage": 8, "guard": 12, "react": "light", "lunge": 2.0},
	"cross":    {"clip": "Punch_Cross", "from": 0.12, "to": 0.65, "time": 0.44, "hit": 0.43, "reach": 1.95, "damage": 11, "guard": 18, "react": "light", "lunge": 2.2},
	"hook":     {"clip": "Melee_Hook", "from": 0.0, "to": 0.47, "time": 0.46, "hit": 0.58, "reach": 1.9, "damage": 15, "guard": 24, "react": "heavy", "lunge": 2.2},
	"knee":     {"clip": "Melee_Knee", "from": 0.1, "to": 0.8, "time": 0.64, "hit": 0.6, "reach": 1.7, "damage": 18, "guard": 55, "react": "heavy", "lunge": 2.6},
	"uppercut": {"clip": "Melee_Uppercut", "from": 0.1, "to": 0.95, "time": 0.72, "hit": 0.62, "reach": 1.9, "damage": 24, "guard": 40, "react": "down", "lunge": 2.2},
	# stop: how close the lunge carries the body. push: metres of knockback.
	"elbow":       {"clip": "E_Elbow", "from": 0.0, "to": 0.5, "time": 0.5, "hit": 0.5, "reach": 1.75, "damage": 14, "guard": 26, "react": "heavy", "lunge": 2.6, "stop": 0.8},
	"front_kick":  {"clip": "K_Front", "from": 0.0, "to": 0.6, "time": 0.6, "hit": 0.5, "reach": 2.1, "damage": 13, "guard": 22, "react": "light", "lunge": 2.2, "stop": 1.25},
	"side_kick":   {"clip": "K_Side", "from": 0.0, "to": 0.72, "time": 0.72, "hit": 0.52, "reach": 2.2, "damage": 20, "guard": 40, "react": "heavy", "lunge": 2.4, "stop": 1.3, "push": 1.6},
	"round_kick":  {"clip": "K_Round", "from": 0.0, "to": 0.68, "time": 0.68, "hit": 0.52, "reach": 2.15, "damage": 17, "guard": 32, "react": "heavy", "lunge": 2.4, "stop": 1.25},
	"low_kick":    {"clip": "K_Low", "from": 0.0, "to": 0.58, "time": 0.58, "hit": 0.52, "reach": 2.0, "damage": 10, "guard": 20, "react": "light", "lunge": 2.4, "stop": 1.15, "slow": 3.0},
	"teep":        {"clip": "K_Teep", "from": 0.0, "to": 0.6, "time": 0.6, "hit": 0.52, "reach": 2.25, "damage": 12, "guard": 30, "react": "heavy", "lunge": 2.0, "stop": 1.35, "push": 2.2},
	"axe_kick":    {"clip": "K_Axe", "from": 0.0, "to": 0.82, "time": 0.82, "hit": 0.55, "reach": 1.95, "damage": 28, "guard": 60, "react": "down", "lunge": 2.2, "stop": 1.15},
	"spin_kick":   {"clip": "K_Spin", "from": 0.0, "to": 0.9, "time": 0.9, "hit": 0.52, "reach": 2.3, "damage": 30, "guard": 55, "react": "down", "lunge": 2.2, "stop": 1.35, "push": 2.0},
	"flying_kick": {"clip": "K_Fly", "from": 0.0, "to": 0.85, "time": 0.85, "hit": 0.52, "reach": 2.2, "damage": 26, "guard": 50, "react": "down", "lunge": 6.5, "stop": 1.2, "push": 1.5},
	"flying_knee": {"clip": "K_FlyKnee", "from": 0.0, "to": 0.8, "time": 0.8, "hit": 0.5, "reach": 1.8, "damage": 24, "guard": 70, "react": "down", "lunge": 6.5, "stop": 0.9},
}
## light: the MELEE tap chain. heavy: MELEE held, by what came before. kick: the
## KICK tap chain. power: KICK held. flying: KICK while sprinting at someone.
const STYLES := {
	"boxing": {"name": "BOXING", "light": ["jab", "cross", "hook"],
		"heavy": {"": "knee", "jab": "uppercut", "cross": "uppercut", "hook": "uppercut"},
		"kick": ["front_kick"], "power": "knee", "flying": "flying_knee"},
	"karate": {"name": "KARATE", "light": ["jab", "cross", "front_kick"],
		"heavy": {"": "side_kick", "jab": "round_kick", "cross": "round_kick", "front_kick": "side_kick"},
		"kick": ["front_kick", "round_kick"], "power": "side_kick", "flying": "flying_kick"},
	"taekwondo": {"name": "TAEKWONDO", "light": ["jab", "front_kick", "round_kick"],
		"heavy": {"": "axe_kick", "jab": "axe_kick", "front_kick": "spin_kick", "round_kick": "spin_kick"},
		"kick": ["round_kick", "axe_kick"], "power": "spin_kick", "flying": "flying_kick"},
	"muaythai": {"name": "MUAY THAI", "light": ["jab", "cross", "elbow"],
		"heavy": {"": "knee", "jab": "elbow", "cross": "knee", "elbow": "knee"},
		"kick": ["low_kick", "round_kick"], "power": "teep", "flying": "flying_knee"},
}
const CLINCH_SECONDS := 3.2
const MOUNT_SECONDS := 3.6
const GRAPPLES := ["clinch", "clinched", "throw", "mount", "mounted", "disarm"]

const PARRY_WINDOW := 0.24
const DODGE_SAFE := 0.34

var body: CharacterBody3D
var visual: CharacterVisual
var state := ""          # "", attack, block, dodge, hit, down, broken, takedown
var time := 0.0
var length := 0.0
var move: Dictionary = {}
var move_name := ""
var guard := 100.0
## Seconds left in which the next blow is a counter.
var counter_time := 0.0
var power := 1.0
var targets: Array = []  # Fighters this one can hit
var style := "boxing"
## The other body in a clinch or on the ground.
var partner: Fighter
## Fills while held; at 1 the hold is broken. escape_rate fills it unaided.
var struggle := 0.0
var escape_rate := 0.0
## Chance of stuffing a clinch before it takes hold.
var grab_defence := 0.0
## Seconds left of a numbed leg.
var slowed := 0.0
var armed: Callable = func() -> bool: return false
var take_weapon: Callable = func() -> void: pass
var health_left: Callable
var hurt: Callable       # (amount, from_position)
var unaware: Callable = func() -> bool: return false
## Counts attacks, so a defender reacts to each one once.
var serial := 0

var _chain := ""
var _chain_time := 0.0
var _queued := ""
var _struck := false
var _direction := Vector3.FORWARD
var _parry_time := 0.0
var _clip := ""
## Knockdown by physics: lying until still, then rising.
var _limp := false
var _rising := -1.0
## Momentum of the blow that is flooring this fighter, N s.
var _force := 90.0

## A blow struck from inside a hold: time into it, its length and damage.
var _sub := -1.0
var _sub_time := 0.0
var _sub_damage := 0
var _sub_clip := ""
var _shove := 0.0

const RISE_SECONDS := 1.3

func _init(owner: CharacterBody3D, look: CharacterVisual) -> void:
	body = owner
	visual = look

func busy() -> bool:
	return state != ""

## Free to start something new.
func ready() -> bool:
	return state == "" or state == "block"

func vulnerable() -> bool:
	return state == "broken"

func untouchable() -> bool:
	return state == "down" or state == "takedown" or state == "mounted"

func move_speed_scale() -> float:
	return 0.55 if slowed > 0.0 else 1.0

func forward() -> Vector3:
	return -body.global_basis.z

func face(point: Vector3) -> void:
	var to := point - body.global_position
	if Vector2(to.x, to.z).length() > 0.05:
		var was := body.rotation.y
		body.rotation.y = atan2(-to.x, -to.z)
		visual.ik.turned(wrapf(was - body.rotation.y, -PI, PI))

func reset() -> void:
	release()
	slowed = 0.0
	_limp = false
	_rising = -1.0
	state = ""
	move = {}
	_queued = ""
	_chain = ""
	guard = 100.0
	visual.end_pose()

func _enter(next: String, seconds: float, clip: String) -> void:
	state = next
	time = 0.0
	length = seconds
	_clip = clip
	_struck = false

# ------------------------------------------------------------------ actions

## Opponents still in the world. A body is freed a while after death.
func _present() -> Array:
	for i in range(targets.size() - 1, -1, -1):
		if not is_instance_valid(targets[i].body):
			targets.remove_at(i)
	if partner != null and not is_instance_valid(partner.body):
		partner = null
		if state in GRAPPLES:
			_end()
	return targets

## The nearest opponent worth turning towards.
func nearest(reach: float, aim := Vector3.ZERO) -> Fighter:
	var best: Fighter = null
	var score := reach
	for other: Fighter in _present():
		if other.health_left.call() <= 0 or other.untouchable():
			continue
		var offset := other.body.global_position - body.global_position
		if absf(offset.y) > 1.2:
			continue
		offset.y = 0.0
		var value := offset.length()
		if aim != Vector3.ZERO:
			value -= aim.dot(offset.normalized()) * 0.6
		if value < score:
			score = value
			best = other
	return best

func light(aim := Vector3.ZERO) -> bool:
	if state == "attack":
		_queued = "light"
		return true
	var chain: Array = STYLES[style].light
	var index := chain.find(_chain) + 1 if _chain_time > 0.0 else 0
	return _attack(chain[index % chain.size()], aim)

func heavy(aim := Vector3.ZERO, charge := 1.0) -> bool:
	if state == "attack":
		_queued = "heavy"
		return true
	var table: Dictionary = STYLES[style].heavy
	var after := _chain if _chain_time > 0.0 else ""
	return _attack(table.get(after, table[""]), aim, charge)

## power: the style's big kick. running: leap in from farther off.
func kick(aim := Vector3.ZERO, power_kick := false, running := false) -> bool:
	if state == "attack":
		_queued = "kick"
		return true
	var set_: Dictionary = STYLES[style]
	if running:
		var far := nearest(5.5, aim)
		if far != null and body.global_position.distance_to(far.body.global_position) > 2.0:
			return _attack(set_.flying, aim)
	if power_kick:
		return _attack(set_.power, aim, 1.2)
	var chain: Array = set_.kick
	var index := chain.find(_chain) + 1 if _chain_time > 0.0 else 0
	return _attack(chain[index % chain.size()], aim)

func cycle_style() -> String:
	var names := STYLES.keys()
	style = names[(names.find(style) + 1) % names.size()]
	_chain = ""
	_chain_time = 0.0
	return STYLES[style].name

func _attack(name: String, aim: Vector3, charge := 1.0, slow := 1.0) -> bool:
	if not ready():
		return false
	move_name = name
	move = MOVES[name]
	power = charge
	if counter_time > 0.0:
		power *= 1.6
	var other := nearest(6.0 if name.begins_with("flying") else 3.2, aim)
	if other != null:
		face(other.body.global_position)
	elif aim != Vector3.ZERO:
		face(body.global_position + aim)
	_direction = forward()
	serial += 1
	_queued = ""
	_chain = name if STYLES[style].light.has(name) or STYLES[style].kick.has(name) else ""
	_enter("attack", float(move.time) * slow, move.clip)
	return true

## An attack with a slower wind up, so that it can be read and answered.
func telegraphed(name: String, slow := 1.35) -> bool:
	return _attack(name, Vector3.ZERO, 1.0, slow)

func block(on: bool, can_parry := true) -> void:
	if on and state == "":
		_parry_time = PARRY_WINDOW if can_parry else 0.0
		_enter("block", 0.0, "Punch_Enter")
		var other := nearest(3.5)
		if other != null:
			face(other.body.global_position)
	elif not on and state == "block":
		_end()

func dodge(direction: Vector3) -> bool:
	if not (ready() or state == "attack" and not _struck):   # a feint
		return false
	_direction = direction if direction != Vector3.ZERO else -forward()
	_queued = ""
	# Sideways is a side step; forwards rolls, backwards rolls in reverse.
	var side := _direction.dot(body.global_basis.x)
	var clip := "Roll"
	if absf(side) > 0.6:
		clip = "Dodge_R" if side > 0.0 else "Dodge_L"
	elif _direction.dot(forward()) < 0.0:
		clip = "Roll_Back"
	_enter("dodge", 0.46, clip)
	return true

## Finishing move on someone off balance or unaware.
func takedown(victim: Fighter, damage: int) -> void:
	face(victim.body.global_position)
	_direction = forward()
	move = MOVES["knee"]
	move_name = "takedown"
	_enter("takedown", 0.85, "Melee_Knee")
	victim._down(_direction, 2.2)
	victim.hurt.call(damage, body.global_position)
	landed.emit(victim, move, "takedown")

# --------------------------------------------------------------- grappling

## The nearest floored opponent who can be mounted.
func floored(reach := 1.9) -> Fighter:
	for other: Fighter in _present():
		if other.health_left.call() > 0 and other.state == "down" and other.time > 0.3 and other._rising < 0.3 \
				and body.global_position.distance_to(other.body.global_position) < reach:
			return other
	return null

## Takes hold: astride someone on the ground, or by the neck of someone standing.
## Returns "clinch", "mount", "stuffed" or "".
func grapple(aim := Vector3.ZERO) -> String:
	if not ready():
		return ""
	var down := floored()
	if down != null:
		_mount(down)
		landed.emit(down, MOVES["jab"], "mount")
		return "mount"
	var other := nearest(1.7, aim)
	if other == null or other.state == "dodge" or other.state in GRAPPLES:
		return ""
	face(other.body.global_position)
	if other.ready() and other.state != "block" and randf() < other.grab_defence:
		# Read and shoved off.
		_direction = -forward()
		_shove = 1.5
		_enter("hit", 0.4, "Stagger")
		landed.emit(other, MOVES["jab"], "stuffed")
		return "stuffed"
	_hold(other)
	_enter("clinch", CLINCH_SECONDS, "G_Clinch")
	other._enter("clinched", CLINCH_SECONDS + 0.5, "G_Clinched")
	landed.emit(other, MOVES["jab"], "clinch")
	return "clinch"

func _hold(other: Fighter) -> void:
	if other.state == "block":
		other.visual.end_pose()
	partner = other
	other.partner = self
	other.struggle = 0.0
	other._queued = ""
	_sub = -1.0
	body.add_collision_exception_with(other.body)
	other.body.add_collision_exception_with(body)

func _mount(other: Fighter) -> void:
	_hold(other)
	other._limp = false
	other._rising = -1.0
	var head := other.visual.lie_down()
	other._enter("mounted", MOUNT_SECONDS + 0.5, "Hit_Knockback")
	var hips := other.visual.lying_hips()
	body.global_position = Vector3(hips.x, other.body.global_position.y, hips.z)
	face(body.global_position + head)
	_enter("mount", MOUNT_SECONDS, "G_Mount")

## Lets go of whoever is held, standing both up again.
func release() -> void:
	var other := partner
	if other == null:
		return
	partner = null
	other.partner = null
	body.remove_collision_exception_with(other.body)
	other.body.remove_collision_exception_with(body)
	if other.state == "mounted":
		# Kip up from the floor.
		other._enter("down", 0.85, "KipUp")
	elif other.state == "clinched":
		other._end()
	if state == "mounted":
		_enter("down", 0.85, "KipUp")
	elif state in GRAPPLES:
		_end()

## A knee in the clinch, a fist from the mount.
func grapple_strike(heavy_blow := false) -> bool:
	if not (state == "clinch" or state == "mount") or _sub >= 0.0:
		return false
	_sub = 0.0
	var on_ground := state == "mount"
	_sub_clip = "G_Mount_Punch" if on_ground else "G_Clinch_Knee"
	_sub_time = (0.62 if heavy_blow else 0.46) if on_ground else 0.52
	_sub_damage = (19 if heavy_blow else 11) if on_ground else 14
	serial += 1
	return true

## Hip throw out of a clinch, towards direction.
func throw(direction := Vector3.ZERO) -> bool:
	if state != "clinch":
		return false
	_direction = direction if direction != Vector3.ZERO else forward().rotated(Vector3.UP, deg_to_rad(140.0))
	_direction.y = 0.0
	_direction = _direction.normalized()
	_sub = -1.0
	_struck = false
	_enter("throw", 0.85, "G_Throw")
	return true

## Tear the rifle out of someone's hands.
func disarm(aim := Vector3.ZERO) -> bool:
	if not ready():
		return false
	var other := nearest(1.9, aim)
	if other == null or not other.armed.call():
		return false
	face(other.body.global_position)
	_direction = forward()
	_enter("disarm", 0.6, "G_Disarm")
	return true

func _update_hold(delta: float, u: float) -> void:
	var other := partner
	match state:
		"disarm":
			_show(u * 0.6)
			if not _struck and u >= 0.45:
				_struck = true
				var victim := nearest(2.3, _direction)
				if victim != null and victim.armed.call():
					victim.take_weapon.call()
					victim._direction = forward()
					victim._enter("hit", 0.55, "Stagger")
					landed.emit(victim, MOVES["jab"], "disarm")
			if u >= 1.0:
				_end()
			return
		"clinched", "mounted":
			# The holder drives both bodies; this one only fights to get out.
			_show(visual.clip_length(_clip) if state == "mounted" else 0.2)
			struggle += escape_rate * delta
			if other == null or other.partner != self or other.health_left.call() <= 0:
				partner = null
				_end()
			elif struggle >= 1.0:
				other.release()
				other._direction = -other.forward()
				other._shove = 2.0
				other._enter("hit", 0.5, "Stagger")
				landed.emit(other, MOVES["jab"], "escape")
			return
	if state == "throw":
		_show(u * 0.85)
		if other != null:
			# The victim is carried round on the hip until the tip over.
			var carry := body.global_position + forward().rotated(Vector3.UP, u * 2.6) * 0.55
			other.body.move_and_collide(Vector3(carry.x - other.body.global_position.x, 0.0, carry.z - other.body.global_position.z))
			if u >= 0.45:
				partner = null
				other.partner = null
				body.remove_collision_exception_with(other.body)
				other.body.remove_collision_exception_with(body)
				other.state = ""
				other._force = 150.0
				other.hurt.call(int(round(22 * power)), body.global_position)
				if other.health_left.call() > 0:
					other._down(_direction, 2.4)
					_slam(other, _direction)
				landed.emit(other, MOVES["uppercut"], "throw")
		if u >= 1.0:
			_end()
		return
	if other == null or other.partner != self or other.health_left.call() <= 0 or time >= length and _sub < 0.0:
		release()
		if state in GRAPPLES:
			_end()
		return
	if state == "clinch":
		var want := body.global_position + forward() * 0.78
		var gap := (want - other.body.global_position) * minf(1.0, delta * 14.0)
		other.body.move_and_collide(Vector3(gap.x, 0.0, gap.z))
		other.face(body.global_position)
	if _sub < 0.0:
		_show(0.1)
		return
	var before := _sub / _sub_time
	_sub += delta
	var after := _sub / _sub_time
	visual.pose(_sub_clip, minf(after, 1.0) * visual.clip_length(_sub_clip))
	if before < 0.5 and after >= 0.5:
		landed.emit(other, MOVES["knee" if state == "clinch" else "hook"], "hit")
		other.hurt.call(_sub_damage, body.global_position)
	if after >= 1.0:
		_sub = -1.0

# ------------------------------------------------------------- surroundings

## Being sent into something: a wall or car does extra harm, so does furniture.
func _slam(victim: Fighter, direction: Vector3) -> void:
	var chest := victim.body.global_position + Vector3.UP * 1.0
	var query := PhysicsRayQueryParameters3D.create(chest, chest + direction * 1.7, Projectile.WORLD | Projectile.CAR)
	if not body.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		victim.hurt.call(12, body.global_position)
		landed.emit(victim, MOVES["uppercut"], "slam")
		return
	for node in body.get_tree().get_nodes_in_group("combat_props"):
		var prop := node as RigidBody3D
		var offset := prop.global_position - (victim.body.global_position + direction * 0.8)
		if Vector2(offset.x, offset.z).length() < 1.2 and absf(offset.y) < 1.4 and prop.mass >= 2.0:
			victim.hurt.call(10, body.global_position)
			prop.sleeping = false
			prop.apply_central_impulse((direction + Vector3.UP * 0.5) * prop.mass * 4.0)
			landed.emit(victim, MOVES["uppercut"], "slam")
			return

## A kick sends a loose object flying at whoever stands beyond it.
func _punt() -> void:
	for node in body.get_tree().get_nodes_in_group("combat_props"):
		var prop := node as RigidBody3D
		var offset := prop.global_position - body.global_position
		var up := offset.y
		offset.y = 0.0
		if offset.length() > 1.7 or up > 1.4 or prop.mass > 14.0 or forward().dot(offset.normalized()) < 0.6:
			continue
		var aim := forward()
		var other := nearest(14.0, forward())
		if other != null and forward().dot((other.body.global_position - body.global_position).normalized()) > 0.8:
			aim = (other.body.global_position + Vector3.UP * 1.1 - prop.global_position).normalized()
		prop.freeze = false
		prop.sleeping = false
		prop.linear_velocity = aim * 15.0 + Vector3.UP * 1.5
		return

# ---------------------------------------------------------------- receiving

## Returns what happened: hit, down, blocked, parried, broken or dodged.
func receive(attacker: Fighter, strike: Dictionary, amount: int) -> String:
	if untouchable():
		return "dodged"
	var from := attacker.body.global_position
	if state == "dodge" and time < DODGE_SAFE:
		if time < 0.2:
			counter_time = 1.1   # a perfect dodge
		return "dodged"
	var front := forward().dot((from - body.global_position).normalized()) > 0.2
	if state == "block" and front:
		if _parry_time > 0.0:
			counter_time = 1.2
			attacker._broken(0.9)
			visual.parry()
			return "parried"
		guard -= float(strike.guard)
		if guard > 0.0:
			return "blocked"
		_broken(1.3)
		hurt.call(int(amount * 0.5), from)
		return "broken"
	var away := body.global_position - from
	away.y = 0.0
	_direction = away.normalized()
	_queued = ""
	# A blow from outside breaks a hold.
	if partner != null and attacker != partner:
		release()
	slowed = maxf(slowed, float(strike.get("slow", 0.0)))
	_shove = float(strike.get("push", 0.0)) * 2.0
	hurt.call(amount, from)
	if health_left.call() <= 0:
		return "down"
	if strike.react == "down":
		_force = (130.0 if strike.clip == "Melee_Uppercut" else 100.0) + float(strike.get("push", 0.0)) * 20.0
		_down(_direction)
		return "down"
	if strike.react == "heavy":
		_enter("hit", 0.55, "Stagger")
		visual.jolt(_direction * 45.0 + Vector3.UP * 8.0)
	else:
		_enter("hit", 0.3, "Hit_Chest")
	return "hit"

func _down(direction: Vector3, seconds := 2.0) -> void:
	_direction = direction
	_queued = ""
	_enter("down", seconds, "Hit_Knockback")
	_rising = -1.0
	_limp = visual.can_ragdoll()
	if _limp:
		visual.end_pose()
		visual.fall(direction * _force + Vector3.UP * _force * 0.45, Vector3(body.velocity.x, 0.0, body.velocity.z))
	_force = 90.0

## Floored by something other than a fist: a car, a thrown crate.
func knockdown(from: Vector3, force := 150.0) -> void:
	if health_left.call() <= 0 or untouchable():
		return
	var away := body.global_position - from
	away.y = 0.0
	_force = force
	_down(away.normalized())

func _broken(seconds: float) -> void:
	_queued = ""
	guard = 60.0
	_enter("broken", seconds, "Stagger")

# ----------------------------------------------------------------- updating

func _end() -> void:
	state = ""
	visual.end_pose()

func _show(at: float) -> void:
	visual.pose(_clip, at)

## Regeneration and timers; call every frame, busy or not.
func tick(delta: float) -> void:
	counter_time = maxf(0.0, counter_time - delta)
	_chain_time = maxf(0.0, _chain_time - delta)
	_parry_time = maxf(0.0, _parry_time - delta)
	slowed = maxf(0.0, slowed - delta)
	if state != "block":
		guard = minf(100.0, guard + 22.0 * delta)

## Drives the body while an action is under way.
func update(delta: float) -> void:
	time += delta
	var u := clampf(time / maxf(length, 0.01), 0.0, 1.0)
	var speed := 0.0
	match state:
		"attack":
			_show(lerpf(move.from, move.to, u))
			var other := nearest(6.0 if move_name.begins_with("flying") else 3.2, _direction)
			# Step in until the blow is in range, not through the opponent.
			var room := 9.0 if other == null else Vector2(other.body.global_position.x - body.global_position.x, other.body.global_position.z - body.global_position.z).length()
			# A knee carries the body in by itself, so it starts from farther off.
			if u < float(move.hit) and room > float(move.get("stop", 1.1 if move_name == "knee" else 0.9)):
				speed = float(move.lunge)
			# The fist finds the opponent's head, and stops on it.
			if other != null and move_name in ["jab", "cross", "hook", "uppercut"] and room <= float(move.reach):
				var at := float(move.hit)
				var weight := smoothstep(at - 0.3, at - 0.02, u) * (1.0 - smoothstep(at + 0.05, at + 0.3, u))
				if weight > 0.0:
					var point := other.visual.ik.bone_point("Head")
					visual.ik.strike(point + Vector3.DOWN * (0.1 if move_name == "uppercut" else 0.0), weight)
			if not _struck and u >= float(move.hit):
				_strike()
			# The recovery can be cut short by the next move of a combo.
			var done := u >= 1.0 or (_queued != "" and u >= minf(0.92, float(move.hit) + 0.18))
			if done:
				var next := _queued
				_chain_time = 0.6
				state = ""
				if next == "kick":
					kick(_direction)
				elif next == "light":
					light(_direction)
				elif next == "heavy":
					heavy(_direction)
				else:
					visual.end_pose()
		"block":
			_show(0.62)
		"dodge":
			match _clip:
				"Roll":
					_show(lerpf(0.12, 1.25, u))
				"Roll_Back":
					_show(lerpf(1.25, 0.12, u))
				_:
					_show(u * visual.clip_length(_clip))
			speed = 5.6 * (1.0 - u * 0.7)
		"hit":
			_show(minf(time, visual.clip_length(_clip)))
			speed = (2.4 + _shove) * (1.0 - u)
		"broken":
			_show(minf(time * 0.8, visual.clip_length(_clip)))
			speed = 1.0 * (1.0 - u)
		"down" when _limp:
			if _rising < 0.0:
				# The character follows the loose body, so that hits, cameras
				# and AI stay with it.
				var to := visual.ragdoll.hips_position() - body.global_position
				to.y = 0.0
				_direction = to.normalized()
				speed = minf(to.length() * 8.0, 6.0)
				var still := visual.ragdoll.settled() and visual.ragdoll.grounded()
				if (still and time >= 0.9) or time > 3.5:
					_clip = visual.begin_get_up()
					_rising = 0.0
					_direction = Vector3.ZERO
					speed = 0.0
					_show(0.0)
			else:
				_rising += delta
				_show(minf(_rising / RISE_SECONDS, 1.0) * visual.clip_length(_clip))
				if _rising >= RISE_SECONDS:
					_limp = false
					_end()
		"down":
			# Fall, lie a moment, then spring back up.
			var up := length - 0.85
			if time < up:
				_show(minf(time, visual.clip_length("Hit_Knockback")))
				speed = 3.2 * maxf(0.0, 1.0 - time / 0.6)
			else:
				_clip = "KipUp"
				_show((time - up) / 0.85 * visual.clip_length("KipUp"))
		"takedown":
			_show(lerpf(0.1, 0.85, u))
		"clinch", "clinched", "throw", "mount", "mounted", "disarm":
			_update_hold(delta, u)
	if state != "" and state != "block" and state != "attack" and state not in GRAPPLES and not (state == "down" and _limp) and u >= 1.0:
		_end()
	var planar := _direction * speed
	body.velocity = Vector3(planar.x, -4.0 if body.is_on_floor() else body.velocity.y - 18.0 * delta, planar.z)
	body.move_and_slide()
	# Being driven into a wall hurts.
	if (state == "hit" or state == "down") and speed > 1.8 and body.is_on_wall() and not _struck:
		_struck = true
		hurt.call(6, body.global_position - _direction)

func _strike() -> void:
	_struck = true
	if String(move.clip).begins_with("K_"):
		_punt()
	for other: Fighter in _present():
		if other.health_left.call() <= 0:
			continue
		var offset := other.body.global_position - body.global_position
		if absf(offset.y) > 1.2:
			continue
		offset.y = 0.0
		if offset.length() > float(move.reach) or forward().dot(offset.normalized()) < 0.45:
			continue
		var was_counter := counter_time > 0.0
		var strike := move.duplicate()
		if was_counter or power >= 1.5:
			strike.react = "down" if strike.react == "heavy" else "heavy"
			counter_time = 0.0
		var result := other.receive(self, strike, int(round(float(move.damage) * power)))
		landed.emit(other, strike, result)
		if result in ["hit", "down"] and (strike.has("push") or strike.react != "light") and other.health_left.call() > 0:
			_slam(other, offset.normalized())
		return
