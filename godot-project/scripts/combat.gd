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
}
## Light attacks chain in this order; a heavy can branch off any of them.
const LIGHT_CHAIN := ["jab", "cross", "hook"]
const HEAVY_AFTER := {"": "knee", "jab": "uppercut", "cross": "uppercut", "hook": "uppercut"}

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
	return state == "down" or state == "takedown"

func forward() -> Vector3:
	return -body.global_basis.z

func face(point: Vector3) -> void:
	var to := point - body.global_position
	if Vector2(to.x, to.z).length() > 0.05:
		var was := body.rotation.y
		body.rotation.y = atan2(-to.x, -to.z)
		visual.ik.turned(wrapf(was - body.rotation.y, -PI, PI))

func reset() -> void:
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

## The nearest opponent worth turning towards.
func nearest(reach: float, aim := Vector3.ZERO) -> Fighter:
	var best: Fighter = null
	var score := reach
	for other: Fighter in targets:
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
	var index := LIGHT_CHAIN.find(_chain) + 1 if _chain_time > 0.0 else 0
	return _attack(LIGHT_CHAIN[index % LIGHT_CHAIN.size()], aim)

func heavy(aim := Vector3.ZERO, charge := 1.0) -> bool:
	if state == "attack":
		_queued = "heavy"
		return true
	var after := _chain if _chain_time > 0.0 else ""
	return _attack(HEAVY_AFTER.get(after, "knee"), aim, charge)

func _attack(name: String, aim: Vector3, charge := 1.0, slow := 1.0) -> bool:
	if not ready():
		return false
	move_name = name
	move = MOVES[name]
	power = charge
	if counter_time > 0.0:
		power *= 1.6
	var other := nearest(3.2, aim)
	if other != null:
		face(other.body.global_position)
	elif aim != Vector3.ZERO:
		face(body.global_position + aim)
	_direction = forward()
	serial += 1
	_queued = ""
	_chain = name if LIGHT_CHAIN.has(name) else ""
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
	hurt.call(amount, from)
	if health_left.call() <= 0:
		return "down"
	if strike.react == "down":
		_force = 130.0 if strike.clip == "Melee_Uppercut" else 100.0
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
			var other := nearest(3.2, _direction)
			# Step in until the blow is in range, not through the opponent.
			var room := 9.0 if other == null else Vector2(other.body.global_position.x - body.global_position.x, other.body.global_position.z - body.global_position.z).length()
			# A knee carries the body in by itself, so it starts from farther off.
			if u < float(move.hit) and room > (1.1 if move_name == "knee" else 0.9):
				speed = float(move.lunge)
			# The fist finds the opponent's head, and stops on it.
			if other != null and move_name != "knee" and room <= float(move.reach):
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
				if next == "light":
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
			speed = 2.4 * (1.0 - u)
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
	if state != "" and state != "block" and state != "attack" and not (state == "down" and _limp) and u >= 1.0:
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
	for other: Fighter in targets:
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
		return
