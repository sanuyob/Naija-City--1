extends RefCounted
## Kicks, elbow and grappling clips. Neither Ara nor the Quaternius library has
## them, so each is a short list of key poses solved with authored_ara.gd's limb
## IK. Body space: metres, x right, y up, z forwards. Kicks use the right leg.
## combat.gd lands every blow half way through its clip.

const STANCE := {
	"hip": Vector3(0, -0.07, 0), "turn": 0.0, "pitch": 4.0, "roll": 0.0,
	"rf": Vector3(0.17, 0.09, -0.20), "lf": Vector3(-0.15, 0.09, 0.20),
	"rk": Vector3(0.3, 0, 1), "lk": Vector3(-0.3, 0, 1), "rt": Vector3(0.25, -0.2, 1),
	"rh": Vector3(0.14, 1.42, 0.24), "lh": Vector3(-0.12, 1.45, 0.34),
	"rp": Vector3(0.6, -1, -0.2), "lp": Vector3(-0.6, -1, -0.2),
}

var author: RefCounted
var base: Array[Transform3D]

func _init(owner: RefCounted) -> void:
	author = owner

func _key(at: float, changes: Dictionary) -> Array:
	var pose := STANCE.duplicate()
	pose.merge(changes, true)
	return [at, pose]

func _values(keys: Array, u: float) -> Dictionary:
	var i := 0
	while i < keys.size() - 2 and u > keys[i + 1][0]:
		i += 1
	var w := smoothstep(0.0, 1.0, clampf((u - keys[i][0]) / maxf(keys[i + 1][0] - keys[i][0], 0.001), 0.0, 1.0))
	var out := {}
	for name: String in STANCE:
		out[name] = lerp(keys[i][1][name], keys[i + 1][1][name], w)
	return out

## Rotates a bone about an axis given in body space.
func _rotate(pose: Array[Transform3D], bone_name: String, axis: Vector3, degrees: float) -> void:
	var bone: int = author._bone(bone_name)
	var parent: int = author.skeleton.get_bone_parent(bone)
	var above: Basis = Basis() if parent < 0 else author._global(pose, parent).basis.orthonormalized()
	var model := Vector3(-axis.x, axis.y, axis.z).normalized()
	var here: Basis = author._global(pose, bone).basis.orthonormalized()
	pose[bone].basis = (above.inverse() * Basis(model, deg_to_rad(degrees)) * here).orthonormalized()

func _frame(u: float, keys: Array) -> Array[Transform3D]:
	var v := _values(keys, u)
	var pose := base.duplicate()
	author._shift_hips(pose, v.hip)
	# Positive turn is to the left, as the right hip drives through.
	var turn: float = v.turn
	var yaw := Basis(Vector3.UP, deg_to_rad(turn))
	# In the model's mirrored space a left turn is a positive rotation.
	var hips: int = author._bone("Hips")
	var parent: int = author.skeleton.get_bone_parent(hips)
	var above: Basis = Basis() if parent < 0 else author._global(pose, parent).basis.orthonormalized()
	pose[hips].basis = (above.inverse() * yaw * author._global(pose, hips).basis.orthonormalized()).orthonormalized()
	# Lean is about the hips' own axes, so it follows the turn.
	var side := Basis(Vector3.UP, deg_to_rad(-turn)) * Vector3.RIGHT
	var ahead := Basis(Vector3.UP, deg_to_rad(-turn)) * Vector3.BACK
	_rotate(pose, "Spine", side, -float(v.pitch))
	_rotate(pose, "Spine1", ahead, float(v.roll))
	# The eyes stay on the opponent while the hips turn.
	_rotate(pose, "Neck", Vector3.UP, clampf(turn, -70.0, 70.0))
	for leg: Array in [["Right", v.rf, v.rk], ["Left", v.lf, v.lk]]:
		var s: String = leg[0]
		author._reach(pose, [s + "UpLeg", s + "Leg", s + "Foot"], leg[1], leg[2])
	var foot: int = author._bone("RightFoot")
	author._point(pose, foot, author._bone("RightToeBase"), author._to_model(v.rt).normalized())
	for arm: Array in [["Right", v.rh, v.rp], ["Left", v.lh, v.lp]]:
		var s: String = arm[0]
		author._reach(pose, [s + "Arm", s + "ForeArm", s + "Hand"], arm[1], arm[2])
	return pose

func _clip(name: String, seconds: float, keys: Array) -> void:
	author._bake(name, seconds, false, _frame.bind(keys))

func _strike_clip(name: String, seconds: float, chamber: Dictionary, contact: Dictionary, recover := {}) -> void:
	_clip(name, seconds, [_key(0.0, {}), _key(0.28, chamber), _key(0.48, contact), _key(0.60, contact),
		_key(0.78, chamber if recover.is_empty() else recover), _key(1.0, {})])

func build() -> void:
	base = author._base("Fighting stance")
	# Karate mae geri: knee up, snap straight out to the body.
	_strike_clip("K_Front", 0.6,
		{"rf": Vector3(0.12, 0.62, 0.10), "rk": Vector3(0.05, 0.6, 1), "hip": Vector3(0, -0.02, 0.06), "pitch": -4.0},
		{"rf": Vector3(0.10, 1.10, 0.98), "rk": Vector3(0, 1, 0.3), "rt": Vector3(0, 0.9, 0.5), "hip": Vector3(0, -0.02, 0.18), "pitch": -16.0})
	# Karate yoko geri: turn side on and drive the heel through.
	_strike_clip("K_Side", 0.72,
		{"turn": 70.0, "rf": Vector3(0.05, 0.75, 0.10), "rk": Vector3(0.2, 1, 0.3), "hip": Vector3(0, -0.04, 0.05), "roll": -10.0},
		{"turn": 95.0, "rf": Vector3(0.05, 1.15, 1.02), "rk": Vector3(-0.2, 1, 0), "rt": Vector3(-1, -0.3, 0.2), "hip": Vector3(0, 0.0, 0.18), "roll": -38.0, "pitch": 0.0,
		"rh": Vector3(0.05, 1.30, 0.30), "lh": Vector3(-0.20, 1.40, 0.05)})
	# Mawashi geri / Thai round: hip turns over, shin travels level.
	_strike_clip("K_Round", 0.68,
		{"turn": 45.0, "rf": Vector3(0.55, 0.80, 0.0), "rk": Vector3(1, 0.3, 0.5), "hip": Vector3(0, -0.02, 0.06), "pitch": -6.0},
		{"turn": 85.0, "rf": Vector3(0.0, 1.22, 0.96), "rk": Vector3(1, 0.1, 0.2), "rt": Vector3(-0.8, -0.2, 0.6), "hip": Vector3(-0.04, 0.02, 0.18), "pitch": -8.0, "roll": -28.0,
		"rh": Vector3(0.45, 1.05, -0.10), "lh": Vector3(-0.05, 1.55, 0.22)},
		{"turn": 45.0, "rf": Vector3(0.45, 0.60, 0.15), "rk": Vector3(1, 0.3, 0.5)})
	# Muay Thai low kick: chop down into the thigh.
	_strike_clip("K_Low", 0.58,
		{"turn": 35.0, "rf": Vector3(0.52, 0.55, -0.05), "rk": Vector3(1, 0.4, 0.5)},
		{"turn": 80.0, "rf": Vector3(-0.08, 0.52, 0.90), "rk": Vector3(1, 0.3, 0.2), "rt": Vector3(-0.8, -0.3, 0.6), "hip": Vector3(-0.03, -0.12, 0.20), "roll": -18.0,
		"rh": Vector3(0.45, 1.0, -0.10), "lh": Vector3(-0.05, 1.52, 0.22)})
	# Muay Thai teep: a long push with the ball of the foot.
	_strike_clip("K_Teep", 0.6,
		{"rf": Vector3(0.10, 0.78, 0.12), "rk": Vector3(0.05, 0.7, 1), "pitch": -6.0},
		{"rf": Vector3(0.06, 0.96, 1.06), "rk": Vector3(0, 1, 0.3), "rt": Vector3(0, 1, 0.25), "hip": Vector3(0, -0.04, 0.24), "pitch": -24.0,
		"rh": Vector3(0.24, 1.25, -0.05)})
	# Taekwondo naeryo chagi: swing the straight leg overhead and drop the heel.
	_clip("K_Axe", 0.82, [_key(0.0, {}),
		_key(0.22, {"rf": Vector3(0.14, 0.80, 0.55), "rk": Vector3(0, 0.5, 1), "pitch": -8.0}),
		_key(0.38, {"rf": Vector3(0.10, 1.95, 0.55), "rk": Vector3(0, 0.2, 1), "rt": Vector3(0, 1, -0.3), "hip": Vector3(0, 0.03, 0.12), "pitch": -20.0}),
		_key(0.52, {"rf": Vector3(0.08, 1.42, 0.92), "rk": Vector3(0, 1, 0.4), "rt": Vector3(0, 0.6, 0.8), "hip": Vector3(0, -0.02, 0.22), "pitch": -10.0}),
		_key(0.70, {"rf": Vector3(0.14, 0.40, 0.55), "pitch": 6.0}),
		_key(1.0, {})])
	# Taekwondo dwi chagi: spin away and thrust the heel straight back.
	_clip("K_Spin", 0.9, [_key(0.0, {}),
		_key(0.22, {"turn": -100.0, "hip": Vector3(0, -0.08, 0.05)}),
		_key(0.38, {"turn": -165.0, "rf": Vector3(0.05, 0.70, 0.05), "rk": Vector3(0, 1, 0.4), "pitch": 24.0}),
		_key(0.50, {"turn": -180.0, "rf": Vector3(0.0, 1.18, 1.05), "rk": Vector3(0, -1, 0.1), "rt": Vector3(0, -1, -0.1), "hip": Vector3(0, -0.02, 0.16), "pitch": 46.0}),
		_key(0.60, {"turn": -185.0, "rf": Vector3(0.0, 1.18, 1.05), "rk": Vector3(0, -1, 0.1), "rt": Vector3(0, -1, -0.1), "hip": Vector3(0, -0.02, 0.16), "pitch": 46.0}),
		_key(0.80, {"turn": -290.0, "rf": Vector3(0.20, 0.50, 0.10)}),
		_key(1.0, {"turn": -360.0})])
	# Flying side kick (twimyo yop chagi).
	_clip("K_Fly", 0.85, [_key(0.0, {}),
		_key(0.20, {"hip": Vector3(0, -0.22, 0.0), "pitch": 14.0}),
		_key(0.45, {"turn": 80.0, "hip": Vector3(0, 0.38, 0.12), "rf": Vector3(0.05, 1.30, 1.02), "rk": Vector3(-0.2, 1, 0), "rt": Vector3(-1, -0.3, 0.2),
			"lf": Vector3(-0.05, 0.85, 0.05), "lk": Vector3(-0.3, 0.2, 1), "roll": -28.0, "rh": Vector3(0.05, 1.70, 0.30), "lh": Vector3(-0.25, 1.75, 0.0)}),
		_key(0.62, {"turn": 80.0, "hip": Vector3(0, 0.30, 0.12), "rf": Vector3(0.05, 1.20, 1.0), "rk": Vector3(-0.2, 1, 0), "rt": Vector3(-1, -0.3, 0.2),
			"lf": Vector3(-0.05, 0.75, 0.05), "roll": -24.0}),
		_key(0.85, {"hip": Vector3(0, -0.18, 0.0), "pitch": 10.0}),
		_key(1.0, {})])
	# Muay Thai flying knee.
	_clip("K_FlyKnee", 0.8, [_key(0.0, {}),
		_key(0.20, {"hip": Vector3(0, -0.22, 0.0), "pitch": 14.0}),
		_key(0.50, {"hip": Vector3(0, 0.36, 0.22), "rf": Vector3(0.12, 0.98, 0.40), "rk": Vector3(0, 0.7, 1), "lf": Vector3(-0.15, 0.50, -0.30), "pitch": -10.0,
			"rh": Vector3(0.16, 1.85, 0.45), "lh": Vector3(-0.16, 1.85, 0.45)}),
		_key(0.85, {"hip": Vector3(0, -0.18, 0.0), "pitch": 10.0}),
		_key(1.0, {})])
	# Muay Thai sok tat: elbow swung level across the face.
	_clip("E_Elbow", 0.5, [_key(0.0, {}),
		_key(0.28, {"turn": -25.0, "rh": Vector3(0.22, 1.52, 0.10), "rp": Vector3(1, 0.1, -0.2)}),
		_key(0.50, {"turn": 45.0, "rh": Vector3(-0.14, 1.56, 0.20), "rp": Vector3(0.25, 0.05, 1), "hip": Vector3(0, -0.08, 0.18)}),
		_key(0.64, {"turn": 55.0, "rh": Vector3(-0.22, 1.52, 0.14), "rp": Vector3(-0.1, 0.05, 1), "hip": Vector3(0, -0.08, 0.18)}),
		_key(1.0, {})])
	_grapples()

func _grapples() -> void:
	# Both hands clasped behind the other's neck, elbows in.
	var hold := {"rh": Vector3(0.10, 1.58, 0.56), "lh": Vector3(-0.10, 1.58, 0.56), "rp": Vector3(0.3, -1, 0), "lp": Vector3(-0.3, -1, 0),
		"hip": Vector3(0, -0.07, 0.04), "lf": Vector3(-0.20, 0.09, 0.12), "rf": Vector3(0.20, 0.09, -0.20)}
	var held := {"pitch": 30.0, "hip": Vector3(0, -0.14, -0.06), "rh": Vector3(0.20, 1.24, 0.42), "lh": Vector3(-0.20, 1.24, 0.42),
		"rp": Vector3(1, -0.3, 0), "lp": Vector3(-1, -0.3, 0), "lf": Vector3(-0.24, 0.09, 0.12), "rf": Vector3(0.24, 0.09, -0.18)}
	_clip("G_Clinch", 0.5, [_key(0.0, hold), _key(1.0, hold)])
	_clip("G_Clinched", 0.5, [_key(0.0, held), _key(1.0, held)])
	var load := hold.duplicate()
	load.merge({"rf": Vector3(0.20, 0.09, -0.40), "hip": Vector3(0, -0.04, -0.04)}, true)
	var knee := hold.duplicate()
	knee.merge({"rf": Vector3(0.12, 0.66, 0.30), "rk": Vector3(0, 0.55, 1), "hip": Vector3(0, 0.02, 0.18), "pitch": -10.0,
		"rh": Vector3(0.10, 1.40, 0.44), "lh": Vector3(-0.10, 1.40, 0.44)}, true)
	_clip("G_Clinch_Knee", 0.52, [_key(0.0, hold), _key(0.28, load), _key(0.50, knee), _key(0.62, knee), _key(1.0, hold)])
	# Hip throw: step in, turn the back to them, load and tip them over.
	_clip("G_Throw", 0.85, [_key(0.0, hold),
		_key(0.30, {"turn": 110.0, "hip": Vector3(0, -0.30, 0.05), "rf": Vector3(-0.05, 0.09, 0.15), "lf": Vector3(-0.25, 0.09, -0.15),
			"pitch": 10.0, "rh": Vector3(-0.10, 1.35, 0.15), "lh": Vector3(-0.45, 1.20, 0.05)}),
		_key(0.50, {"turn": 140.0, "hip": Vector3(0, -0.20, 0.10), "rf": Vector3(-0.08, 0.09, 0.20), "lf": Vector3(-0.28, 0.09, -0.12),
			"pitch": 52.0, "rh": Vector3(-0.35, 0.95, 0.35), "lh": Vector3(-0.55, 0.85, -0.05)}),
		_key(0.70, {"turn": 110.0, "hip": Vector3(0, -0.16, 0.05), "pitch": 34.0, "rh": Vector3(-0.30, 0.80, 0.30), "lh": Vector3(-0.45, 0.80, 0.0)}),
		_key(1.0, {})])
	# Sitting astride a floored opponent, knees either side.
	var mount := {"hip": Vector3(0, -0.56, 0.0), "rf": Vector3(0.34, 0.10, -0.42), "lf": Vector3(-0.34, 0.10, -0.42),
		"rk": Vector3(0.6, -0.6, 1), "lk": Vector3(-0.6, -0.6, 1), "rt": Vector3(0.2, -0.3, -1), "pitch": 24.0,
		"rh": Vector3(0.18, 0.98, 0.34), "lh": Vector3(-0.18, 0.98, 0.36)}
	var cocked := mount.duplicate()
	cocked.merge({"rh": Vector3(0.30, 1.22, 0.02), "turn": -18.0, "pitch": 14.0}, true)
	var down := mount.duplicate()
	down.merge({"rh": Vector3(0.04, 0.42, 0.52), "turn": 22.0, "pitch": 46.0}, true)
	_clip("G_Mount", 0.5, [_key(0.0, mount), _key(1.0, mount)])
	_clip("G_Mount_Punch", 0.46, [_key(0.0, mount), _key(0.28, cocked), _key(0.50, down), _key(0.66, down), _key(1.0, mount)])
	# Seize the rifle and rip it away.
	_clip("G_Disarm", 0.6, [_key(0.0, {}),
		_key(0.40, {"rh": Vector3(0.08, 1.26, 0.62), "lh": Vector3(-0.14, 1.30, 0.60), "hip": Vector3(0, -0.10, 0.20), "pitch": 12.0}),
		_key(0.66, {"rh": Vector3(0.34, 1.02, 0.05), "lh": Vector3(0.08, 1.10, 0.20), "turn": -40.0, "hip": Vector3(0, -0.10, 0.0)}),
		_key(1.0, {})])
