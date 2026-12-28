extends RefCounted
## Parkour moves with no capture to take them from: vaults, wall tricks and the
## twisting flips. Each is a few key poses of the limbs, joined by a smooth
## curve and solved with authored_ara.gd's limb IK, then the whole body is
## tumbled about the hips. Body space: metres, x right, y up, z forwards.
## flip: degrees somersaulting forwards. spin: degrees turning to the right.
## tilt: degrees cartwheeling to the right.

const STAND := {
	"hip": Vector3.ZERO, "flip": 0.0, "spin": 0.0, "tilt": 0.0, "pitch": 4.0,
	"rf": Vector3(0.12, 0.09, 0.0), "lf": Vector3(-0.12, 0.09, 0.0),
	"rk": Vector3(0.2, 0, 1), "lk": Vector3(-0.2, 0, 1),
	"rh": Vector3(0.30, 0.88, 0.08), "lh": Vector3(-0.30, 0.88, 0.08),
	"rp": Vector3(0.8, -0.3, -0.6), "lp": Vector3(-0.8, -0.3, -0.6),
}

var author: RefCounted
var base: Array[Transform3D]

func _init(owner: RefCounted) -> void:
	author = owner

func _k(at: float, changes := {}) -> Array:
	var pose := STAND.duplicate()
	pose.merge(changes, true)
	return [at, pose]

## Catmull-Rom through the keys, so the body does not stop at each one.
func _values(keys: Array, u: float) -> Dictionary:
	var i := 0
	while i < keys.size() - 2 and u > keys[i + 1][0]:
		i += 1
	var t := clampf((u - keys[i][0]) / maxf(keys[i + 1][0] - keys[i][0], 0.001), 0.0, 1.0)
	var out := {}
	for name: String in STAND:
		var a: Variant = keys[maxi(i - 1, 0)][1][name]
		var b: Variant = keys[i][1][name]
		var c: Variant = keys[i + 1][1][name]
		var d: Variant = keys[mini(i + 2, keys.size() - 1)][1][name]
		var m0: Variant = (c - a) * 0.5
		var m1: Variant = (d - b) * 0.5
		var t2 := t * t
		var t3 := t2 * t
		out[name] = b * (2.0 * t3 - 3.0 * t2 + 1.0) + m0 * (t3 - 2.0 * t2 + t) + c * (-2.0 * t3 + 3.0 * t2) + m1 * (t3 - t2)
	return out

func _turn(pose: Array[Transform3D], bone_name: String, turn: Basis) -> void:
	var bone: int = author._bone(bone_name)
	var parent: int = author.skeleton.get_bone_parent(bone)
	var above: Basis = Basis() if parent < 0 else author._global(pose, parent).basis.orthonormalized()
	pose[bone].basis = (above.inverse() * turn * author._global(pose, bone).basis.orthonormalized()).orthonormalized()

func _frame(u: float, keys: Array) -> Array[Transform3D]:
	var v := _values(keys, u)
	var pose := base.duplicate()
	author._shift_hips(pose, v.hip)
	# The models face +Z with their own right on -X.
	_turn(pose, "Spine", Basis(Vector3.RIGHT, deg_to_rad(float(v.pitch))))
	for leg: Array in [["Right", v.rf, v.rk], ["Left", v.lf, v.lk]]:
		var s: String = leg[0]
		author._reach(pose, [s + "UpLeg", s + "Leg", s + "Foot"], leg[1], leg[2])
	for arm: Array in [["Right", v.rh, v.rp], ["Left", v.lh, v.lp]]:
		var s: String = arm[0]
		author._reach(pose, [s + "Arm", s + "ForeArm", s + "Hand"], arm[1], arm[2])
	var tumble := Basis(Vector3.UP, deg_to_rad(-float(v.spin))) \
		* Basis(Vector3.BACK, deg_to_rad(float(v.tilt))) \
		* Basis(Vector3.RIGHT, deg_to_rad(float(v.flip)))
	_turn(pose, "Hips", tumble)
	return pose

func _clip(name: String, seconds: float, keys: Array) -> void:
	author._bake("PK_" + name, seconds, false, _frame.bind(keys))

# Parts shared by several moves.
func _run_in(at := 0.0) -> Array:
	return _k(at, {"pitch": 14.0, "rf": Vector3(0.11, 0.16, 0.38), "lf": Vector3(-0.11, 0.30, -0.36),
		"rh": Vector3(0.28, 1.05, -0.20), "lh": Vector3(-0.26, 1.18, 0.34)})

func _land(at: float, extra := {}) -> Array:
	var pose := {"hip": Vector3(0, -0.24, 0), "pitch": 26.0, "rf": Vector3(0.15, 0.09, 0.18), "lf": Vector3(-0.15, 0.09, -0.12),
		"rh": Vector3(0.36, 0.80, 0.32), "lh": Vector3(-0.36, 0.80, 0.32)}
	pose.merge(extra, true)
	return _k(at, pose)

func _tuck(at: float, hip_y: float, extra := {}) -> Array:
	var pose := {"hip": Vector3(0, hip_y, 0), "pitch": 38.0, "rf": Vector3(0.14, 0.72, 0.30), "lf": Vector3(-0.14, 0.72, 0.30),
		"rk": Vector3(0.1, 0.6, 1), "lk": Vector3(-0.1, 0.6, 1), "rh": Vector3(0.20, 0.92, 0.46), "lh": Vector3(-0.20, 0.92, 0.46)}
	pose.merge(extra, true)
	# The knees and hands travel up with the hips.
	for limb: String in ["rf", "lf", "rh", "lh"]:
		pose[limb] += pose.hip
	return _k(at, pose)

func build() -> void:
	base = author._base("Idle")

	# One hand down, both legs swung past it to the side.
	_clip("Speed_Vault", 0.75, [_run_in(),
		_k(0.22, {"hip": Vector3(0, -0.02, 0), "tilt": -12.0, "pitch": 24.0, "lh": Vector3(-0.22, 0.90, 0.42), "rh": Vector3(0.42, 1.2, 0.05), "lf": Vector3(-0.10, 0.45, -0.25)}),
		_k(0.50, {"hip": Vector3(0.14, 0.12, 0), "tilt": -48.0, "spin": -20.0, "lh": Vector3(-0.30, 0.88, 0.20), "rh": Vector3(0.55, 1.35, 0.0),
			"rf": Vector3(0.62, 0.86, 0.34), "lf": Vector3(0.46, 0.74, 0.02), "rk": Vector3(0.4, 0.6, 1), "lk": Vector3(0.3, 0.6, 1)}),
		_k(0.78, {"tilt": -14.0, "rf": Vector3(0.20, 0.30, 0.46), "lf": Vector3(-0.02, 0.45, -0.10), "rh": Vector3(0.40, 1.1, 0.2), "lh": Vector3(-0.40, 1.0, -0.2)}),
		_land(1.0)])

	# Dive onto both hands, knees pulled through between the arms.
	_clip("Kong_Vault", 0.85, [_run_in(),
		_k(0.20, {"hip": Vector3(0, 0.05, 0.05), "flip": 38.0, "rf": Vector3(0.12, 0.12, -0.30), "lf": Vector3(-0.12, 0.20, -0.42),
			"rh": Vector3(0.20, 1.45, 0.62), "lh": Vector3(-0.20, 1.45, 0.62)}),
		_k(0.40, {"hip": Vector3(0, 0.14, 0), "flip": 72.0, "pitch": -6.0, "rf": Vector3(0.16, 0.22, -0.30), "lf": Vector3(-0.16, 0.30, -0.34),
			"rh": Vector3(0.20, 1.52, 0.40), "lh": Vector3(-0.20, 1.52, 0.40)}),
		_tuck(0.62, 0.12, {"flip": 34.0, "rh": Vector3(0.24, 0.72, 0.06), "lh": Vector3(-0.24, 0.72, 0.06), "rf": Vector3(0.14, 0.66, 0.36), "lf": Vector3(-0.14, 0.66, 0.36)}),
		_k(0.82, {"rf": Vector3(0.12, 0.28, 0.44), "lf": Vector3(-0.12, 0.34, 0.30), "rh": Vector3(0.34, 1.1, -0.3), "lh": Vector3(-0.34, 1.1, -0.3)}),
		_land(1.0)])

	# Feet first, hands catching the obstacle behind.
	_clip("Dash_Vault", 0.85, [_run_in(),
		_k(0.24, {"flip": -14.0, "rf": Vector3(0.12, 0.55, 0.55), "lf": Vector3(-0.12, 0.14, -0.10), "rh": Vector3(0.34, 1.3, 0.3), "lh": Vector3(-0.34, 1.3, 0.3)}),
		_k(0.50, {"hip": Vector3(0, 0.08, 0), "flip": -52.0, "pitch": 14.0, "rf": Vector3(0.11, 0.98, 0.84), "lf": Vector3(-0.11, 0.98, 0.84),
			"rh": Vector3(0.28, 0.80, -0.14), "lh": Vector3(-0.28, 0.80, -0.14), "rp": Vector3(0.5, 0, -1), "lp": Vector3(-0.5, 0, -1)}),
		_k(0.74, {"flip": -22.0, "rf": Vector3(0.11, 0.48, 0.66), "lf": Vector3(-0.11, 0.40, 0.50), "rh": Vector3(0.36, 1.2, -0.35), "lh": Vector3(-0.36, 1.2, -0.35)}),
		_land(1.0)])

	# Side on to the obstacle, the legs going over one after the other.
	_clip("Lazy_Vault", 0.9, [_run_in(),
		_k(0.24, {"spin": -35.0, "tilt": 12.0, "rh": Vector3(0.30, 0.90, -0.10), "lh": Vector3(-0.45, 1.3, 0.2), "lf": Vector3(-0.30, 0.55, 0.40)}),
		_k(0.48, {"hip": Vector3(-0.10, 0.08, 0), "spin": -55.0, "tilt": 30.0, "flip": -26.0, "rh": Vector3(0.26, 0.82, -0.26), "lh": Vector3(-0.55, 1.35, 0.1),
			"lf": Vector3(-0.34, 1.10, 0.72), "rf": Vector3(0.05, 0.62, 0.45)}),
		_k(0.72, {"spin": -30.0, "tilt": 14.0, "flip": -12.0, "rf": Vector3(0.0, 0.92, 0.66), "lf": Vector3(-0.20, 0.30, 0.34), "rh": Vector3(0.34, 0.9, -0.3), "lh": Vector3(-0.4, 1.1, 0.2)}),
		_land(1.0)])

	# A foot and a hand on top, the other leg threading through.
	_clip("Thief_Vault", 0.9, [_run_in(),
		_k(0.26, {"hip": Vector3(0, 0.06, 0), "lf": Vector3(-0.24, 0.86, 0.46), "lk": Vector3(-0.7, 0.5, 1), "rf": Vector3(0.12, 0.18, -0.22), "rh": Vector3(0.30, 0.92, 0.36), "lh": Vector3(-0.45, 1.25, 0.1)}),
		_k(0.52, {"hip": Vector3(0, 0.16, 0), "pitch": 30.0, "tilt": -20.0, "lf": Vector3(-0.30, 0.84, 0.14), "lk": Vector3(-0.8, 0.6, 0.6),
			"rf": Vector3(0.08, 0.90, 0.70), "rh": Vector3(0.34, 0.80, 0.06), "lh": Vector3(-0.55, 1.3, -0.1)}),
		_k(0.76, {"rf": Vector3(0.12, 0.26, 0.48), "lf": Vector3(-0.20, 0.55, -0.20), "rh": Vector3(0.36, 0.9, -0.2), "lh": Vector3(-0.36, 1.2, 0.25)}),
		_land(1.0)])

	# A full turn across the top, back first.
	_clip("Reverse_Vault", 0.95, [_run_in(),
		_k(0.20, {"spin": 45.0, "rh": Vector3(0.22, 0.94, 0.38), "lh": Vector3(-0.22, 0.96, 0.38)}),
		_tuck(0.46, 0.20, {"spin": 170.0, "tilt": 16.0, "rh": Vector3(0.26, 0.76, -0.20), "lh": Vector3(-0.26, 0.76, -0.20)}),
		_tuck(0.68, 0.12, {"spin": 285.0, "rh": Vector3(0.34, 0.86, -0.12), "lh": Vector3(-0.42, 1.2, 0.1)}),
		_k(0.84, {"spin": 345.0, "rf": Vector3(0.14, 0.24, 0.24), "lf": Vector3(-0.14, 0.34, -0.10)}),
		_land(1.0, {"spin": 360.0})])

	# Over with a half turn, ending facing the way he came.
	_clip("Turn_Vault", 0.95, [_run_in(),
		_k(0.24, {"hip": Vector3(0, -0.04, 0), "rh": Vector3(0.24, 0.90, 0.40), "lh": Vector3(-0.24, 0.90, 0.40), "pitch": 30.0}),
		_tuck(0.48, 0.18, {"spin": 60.0, "tilt": -34.0, "rh": Vector3(0.22, 0.74, 0.30), "lh": Vector3(-0.22, 0.74, 0.30), "rf": Vector3(0.45, 0.80, 0.20), "lf": Vector3(0.20, 0.70, -0.05)}),
		_k(0.74, {"spin": 140.0, "tilt": -10.0, "pitch": 20.0, "rf": Vector3(0.14, 0.34, -0.24), "lf": Vector3(-0.14, 0.44, -0.30), "rh": Vector3(0.22, 1.05, 0.40), "lh": Vector3(-0.22, 1.05, 0.40)}),
		_land(1.0, {"spin": 180.0})])

	# Hands on a bar, hips and legs thrown through under it.
	_clip("Underbar", 0.85, [_run_in(),
		_k(0.20, {"hip": Vector3(0, -0.05, 0), "pitch": -4.0, "rh": Vector3(0.20, 1.36, 0.42), "lh": Vector3(-0.20, 1.36, 0.42), "rf": Vector3(0.12, 0.30, 0.34)}),
		_k(0.46, {"hip": Vector3(0, -0.26, 0), "flip": -68.0, "pitch": -18.0, "rf": Vector3(0.12, 0.92, 0.88), "lf": Vector3(-0.12, 0.88, 0.86),
			"rh": Vector3(0.20, 1.72, 0.14), "lh": Vector3(-0.20, 1.72, 0.14)}),
		_k(0.70, {"hip": Vector3(0, -0.10, 0.08), "flip": -34.0, "pitch": -22.0, "rf": Vector3(0.12, 0.44, 0.60), "lf": Vector3(-0.12, 0.36, 0.48),
			"rh": Vector3(0.30, 1.55, -0.36), "lh": Vector3(-0.30, 1.55, -0.36)}),
		_land(1.0)])

	# Hands planted, the legs circling the whole way round.
	_clip("Wall_Spin", 1.05, [_run_in(),
		_k(0.20, {"pitch": 30.0, "rh": Vector3(0.20, 0.96, 0.40), "lh": Vector3(-0.20, 0.96, 0.40)}),
		_tuck(0.40, 0.14, {"spin": -90.0, "tilt": 58.0, "rh": Vector3(0.18, 0.62, 0.24), "lh": Vector3(-0.18, 0.62, 0.24), "rf": Vector3(0.50, 0.80, 0.10), "lf": Vector3(0.16, 0.70, 0.02)}),
		_tuck(0.60, 0.20, {"spin": -200.0, "tilt": 66.0, "rh": Vector3(0.40, 1.3, 0.1), "lh": Vector3(-0.18, 0.62, 0.22), "rf": Vector3(0.62, 0.90, 0.20), "lf": Vector3(0.34, 0.66, -0.10)}),
		_k(0.82, {"spin": -320.0, "tilt": 20.0, "rf": Vector3(0.20, 0.28, 0.24), "lf": Vector3(-0.12, 0.38, -0.14), "rh": Vector3(0.45, 1.2, 0.0), "lh": Vector3(-0.45, 1.2, 0.0)}),
		_land(1.0, {"spin": -360.0})])

	# Off the side wall with one foot, and away.
	_clip("Tic_Tac", 0.95, [_run_in(),
		_k(0.24, {"hip": Vector3(0.06, 0.05, 0), "tilt": 14.0, "rf": Vector3(0.52, 0.56, 0.26), "rk": Vector3(0.2, 0.5, 1), "lf": Vector3(-0.14, 0.16, -0.20),
			"rh": Vector3(0.36, 1.0, -0.3), "lh": Vector3(-0.30, 1.35, 0.36)}),
		_k(0.45, {"hip": Vector3(-0.06, 0.42, 0), "tilt": -16.0, "spin": -20.0, "rf": Vector3(0.50, 0.62, -0.06), "lf": Vector3(-0.16, 0.78, 0.42),
			"rh": Vector3(0.30, 1.80, 0.20), "lh": Vector3(-0.42, 1.75, 0.16)}),
		_tuck(0.70, 0.30, {"tilt": -8.0, "rh": Vector3(0.40, 1.4, 0.3), "lh": Vector3(-0.40, 1.4, 0.3)}),
		_land(1.0)])

	# Two strides up the face, then both hands over the lip.
	_clip("Wall_Climb_Run", 1.15, [_run_in(),
		_k(0.18, {"flip": -16.0, "rf": Vector3(0.12, 0.52, 0.46), "rk": Vector3(0.2, 0.3, 1), "lf": Vector3(-0.12, 0.12, -0.12), "rh": Vector3(0.34, 1.2, -0.2), "lh": Vector3(-0.3, 1.4, 0.3)}),
		_k(0.34, {"flip": -22.0, "lf": Vector3(-0.12, 0.78, 0.50), "lk": Vector3(-0.2, 0.3, 1), "rf": Vector3(0.12, 0.16, 0.10), "rh": Vector3(0.24, 1.80, 0.40), "lh": Vector3(-0.24, 1.70, 0.34)}),
		_k(0.56, {"flip": 0.0, "pitch": 2.0, "rh": Vector3(0.24, 1.72, 0.44), "lh": Vector3(-0.24, 1.72, 0.44), "rf": Vector3(0.13, 0.42, 0.32), "lf": Vector3(-0.13, 0.22, 0.28)}),
		_k(0.78, {"pitch": 36.0, "rh": Vector3(0.26, 1.05, 0.42), "lh": Vector3(-0.26, 1.05, 0.42), "rf": Vector3(0.18, 0.60, 0.34), "rk": Vector3(0.6, 0.6, 1), "lf": Vector3(-0.12, 0.18, 0.0)}),
		_land(1.0)])

	# One kick off the face, straight up to the lip and over.
	_clip("Wall_Pop_Up", 1.0, [_run_in(),
		_k(0.20, {"hip": Vector3(0, -0.20, 0), "pitch": 16.0, "rf": Vector3(0.11, 0.36, 0.44), "lf": Vector3(-0.14, 0.09, -0.10), "rh": Vector3(0.30, 0.78, -0.30), "lh": Vector3(-0.30, 0.78, -0.30)}),
		_k(0.42, {"hip": Vector3(0, 0.10, 0), "pitch": -8.0, "rf": Vector3(0.11, 0.50, 0.34), "lf": Vector3(-0.11, 0.14, 0.02), "rh": Vector3(0.16, 1.92, 0.30), "lh": Vector3(-0.16, 1.92, 0.30)}),
		_tuck(0.70, -0.02, {"pitch": 44.0, "rh": Vector3(0.26, 0.90, 0.40), "lh": Vector3(-0.26, 0.90, 0.40), "rf": Vector3(0.20, 0.55, 0.20), "lf": Vector3(-0.14, 0.30, -0.06)}),
		_land(1.0)])

	# From a hang: a hard pull, elbows over, then press up and step on.
	_clip("Muscle_Up", 1.15, [
		_k(0.0, {"pitch": -4.0, "rh": Vector3(0.21, 1.62, 0.38), "lh": Vector3(-0.21, 1.62, 0.38), "rf": Vector3(0.12, 0.10, 0.26), "lf": Vector3(-0.12, 0.20, 0.26)}),
		_k(0.25, {"hip": Vector3(0, -0.06, -0.06), "flip": -10.0, "rh": Vector3(0.24, 1.40, 0.34), "lh": Vector3(-0.24, 1.40, 0.34), "rf": Vector3(0.12, 0.34, 0.44), "lf": Vector3(-0.12, 0.34, 0.44)}),
		_k(0.45, {"flip": 14.0, "pitch": 30.0, "rh": Vector3(0.34, 1.22, 0.30), "lh": Vector3(-0.34, 1.22, 0.30), "rp": Vector3(0.6, 1, -0.5), "lp": Vector3(-0.6, 1, -0.5),
			"rf": Vector3(0.11, 0.14, -0.12), "lf": Vector3(-0.11, 0.14, -0.12)}),
		_k(0.68, {"pitch": 20.0, "rh": Vector3(0.28, 0.84, 0.24), "lh": Vector3(-0.28, 0.84, 0.24), "rf": Vector3(0.10, 0.14, -0.08), "lf": Vector3(-0.10, 0.20, -0.14)}),
		_tuck(0.84, -0.05, {"rh": Vector3(0.32, 0.72, 0.30), "lh": Vector3(-0.32, 0.72, 0.30), "rf": Vector3(0.22, 0.52, 0.34), "lf": Vector3(-0.12, 0.20, -0.10)}),
		_land(1.0)])

	# Kicking off a wall he has just run along.
	_clip("Wall_Jump", 0.7, [
		_k(0.0, {"hip": Vector3(0, -0.12, 0), "tilt": 18.0, "rf": Vector3(0.44, 0.40, 0.16), "lf": Vector3(-0.08, 0.24, -0.20), "rh": Vector3(0.40, 1.0, -0.2), "lh": Vector3(-0.3, 1.2, 0.3)}),
		_k(0.28, {"hip": Vector3(0, 0.08, 0), "tilt": -20.0, "spin": -22.0, "pitch": -10.0, "rf": Vector3(0.48, 0.30, -0.14), "lf": Vector3(-0.16, 0.72, 0.40),
			"rh": Vector3(0.36, 1.86, 0.10), "lh": Vector3(-0.50, 1.66, 0.20)}),
		_tuck(0.66, 0.04, {"tilt": -6.0, "rh": Vector3(0.45, 1.35, 0.3), "lh": Vector3(-0.45, 1.35, 0.3)}),
		_land(1.0)])

	# A tucked somersault forwards, off both feet.
	_clip("Front_Flip", 1.05, [_run_in(),
		_k(0.14, {"hip": Vector3(0, -0.30, 0), "pitch": 24.0, "rh": Vector3(0.28, 1.0, -0.36), "lh": Vector3(-0.28, 1.0, -0.36)}),
		_k(0.28, {"hip": Vector3(0, 0.30, 0), "flip": 25.0, "rh": Vector3(0.24, 1.9, 0.2), "lh": Vector3(-0.24, 1.9, 0.2), "rf": Vector3(0.12, 0.25, -0.15), "lf": Vector3(-0.12, 0.25, -0.15)}),
		_tuck(0.48, 0.72, {"flip": 150.0}),
		_tuck(0.66, 0.62, {"flip": 285.0}),
		_k(0.82, {"hip": Vector3(0, 0.12, 0), "flip": 345.0, "rf": Vector3(0.14, 0.12, 0.22), "lf": Vector3(-0.14, 0.12, 0.18), "rh": Vector3(0.45, 1.2, 0.4), "lh": Vector3(-0.45, 1.2, 0.4)}),
		_land(1.0, {"flip": 360.0})])

	# No hands: the legs wheel over while the arms stay in.
	_clip("Aerial_Cartwheel", 1.05, [_run_in(),
		_k(0.18, {"hip": Vector3(0, -0.22, 0), "spin": 75.0, "tilt": -14.0, "pitch": 30.0, "lf": Vector3(-0.34, 0.09, 0.0), "rf": Vector3(0.30, 0.09, 0.0),
			"rh": Vector3(0.50, 1.3, 0.2), "lh": Vector3(-0.50, 1.3, 0.2)}),
		_k(0.36, {"hip": Vector3(0, 0.12, 0), "spin": 80.0, "tilt": 80.0, "rf": Vector3(0.66, 0.42, 0.0), "lf": Vector3(-0.30, 0.20, 0.0), "rh": Vector3(0.45, 1.05, 0.3), "lh": Vector3(-0.45, 1.05, 0.3)}),
		_k(0.54, {"hip": Vector3(0, 0.34, 0), "spin": 90.0, "tilt": 180.0, "rf": Vector3(0.68, 0.42, 0.0), "lf": Vector3(-0.68, 0.42, 0.0), "rh": Vector3(0.34, 1.0, 0.34), "lh": Vector3(-0.34, 1.0, 0.34)}),
		_k(0.72, {"hip": Vector3(0, 0.14, 0), "spin": 80.0, "tilt": 280.0, "rf": Vector3(0.30, 0.20, 0.0), "lf": Vector3(-0.66, 0.42, 0.0), "rh": Vector3(0.50, 1.3, 0.2), "lh": Vector3(-0.50, 1.3, 0.2)}),
		_land(1.0, {"tilt": 360.0, "spin": 0.0})])

	# A flip taken off one leg, turning a full twist on the way round.
	_clip("Corkscrew", 1.1, [_run_in(),
		_k(0.16, {"hip": Vector3(0, -0.22, 0), "spin": -30.0, "pitch": 28.0, "rh": Vector3(0.55, 1.0, -0.25), "lh": Vector3(0.0, 1.0, 0.3)}),
		_k(0.32, {"hip": Vector3(0, 0.28, 0), "spin": 60.0, "flip": -55.0, "tilt": 30.0, "rf": Vector3(0.22, 0.75, 0.55), "lf": Vector3(-0.12, 0.20, -0.20),
			"rh": Vector3(0.10, 1.75, 0.2), "lh": Vector3(-0.55, 1.5, 0.0)}),
		_k(0.52, {"hip": Vector3(0, 0.62, 0), "spin": 180.0, "flip": -175.0, "tilt": 45.0, "rf": Vector3(0.20, 0.30, 0.20), "lf": Vector3(-0.20, 0.45, -0.25),
			"rh": Vector3(0.12, 1.25, 0.24), "lh": Vector3(-0.12, 1.30, 0.24)}),
		_k(0.72, {"hip": Vector3(0, 0.36, 0), "spin": 300.0, "flip": -300.0, "tilt": 25.0, "rf": Vector3(0.16, 0.22, 0.10), "lf": Vector3(-0.14, 0.30, 0.0),
			"rh": Vector3(0.45, 1.35, 0.2), "lh": Vector3(-0.45, 1.35, 0.2)}),
		_land(1.0, {"spin": 360.0, "flip": -360.0})])

	# Up the wall two steps and over backwards off it.
	_clip("Wall_Flip", 1.15, [_run_in(),
		_k(0.18, {"flip": -10.0, "rf": Vector3(0.12, 0.55, 0.52), "lf": Vector3(-0.12, 0.12, -0.10), "rh": Vector3(0.3, 1.1, -0.25), "lh": Vector3(-0.3, 1.3, 0.3)}),
		_k(0.32, {"hip": Vector3(0, 0.22, 0), "flip": -42.0, "lf": Vector3(-0.12, 0.92, 0.56), "rf": Vector3(0.12, 0.20, 0.06), "rh": Vector3(0.28, 1.85, 0.2), "lh": Vector3(-0.28, 1.85, 0.2)}),
		_tuck(0.52, 0.55, {"flip": -165.0}),
		_tuck(0.70, 0.40, {"flip": -285.0}),
		_k(0.84, {"hip": Vector3(0, 0.08, 0), "flip": -345.0, "rf": Vector3(0.14, 0.12, 0.12), "lf": Vector3(-0.14, 0.14, -0.14), "rh": Vector3(0.45, 1.2, 0.4), "lh": Vector3(-0.45, 1.2, 0.4)}),
		_land(1.0, {"flip": -360.0})])
