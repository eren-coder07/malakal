extends Node3D
## First-person arms built from the REAL Outlast player model (Miles): the sleeves and hands are
## the original mesh, deformed at the elbow by arms.gdshader. This script solves 2-bone IK so each
## wrist reaches its target, then feeds the resulting rotations to the shader.

const MODEL_SCALE := 0.012            # model is in cm; ~0.3 m upper arm, ~0.27 m forearm
# rest-pose joints of the +X arm in model space (cm); the -X arm is the mirror image
const S_R := Vector3(24.0, 139.6, -7.6)
const E_R := Vector3(44.0, 124.0, -3.0)
const W_R := Vector3(54.0, 114.0, 14.0)

@export var shoulder_l := Vector3(-0.19, -0.27, 0.12)
@export var shoulder_r := Vector3(0.19, -0.27, 0.12)

var target := {"L": Vector3(-0.1, -0.3, -0.35), "R": Vector3(0.2, -0.25, -0.35)}
var roll := {"L": 0.0, "R": 0.0}
var arm := {}

func _ready() -> void:
	for s in ["L", "R"]:
		var sg := -1.0 if s == "R" else 1.0     # +X mesh = the rip's left arm
		var mi: MeshInstance3D = get_node("ArmMesh_" + s)
		mi.scale = Vector3.ONE * MODEL_SCALE
		var E := Vector3(E_R.x * sg - S_R.x * sg, E_R.y - S_R.y, E_R.z - S_R.z)
		var W := Vector3(W_R.x * sg - S_R.x * sg, W_R.y - S_R.y, W_R.z - S_R.z)
		var mats: Array = []
		for i in mi.mesh.get_surface_count():
			var m := mi.get_surface_override_material(i)
			if m is ShaderMaterial:
				(m as ShaderMaterial).set_shader_parameter("E_rest", E)
				mats.append(m)
		arm[s] = {"mi": mi, "E": E, "W": W, "mats": mats}

## roll_deg twists the forearm+hand about its axis; curl_amt is unused (the hand mesh is fixed).
func set_hand(side: String, pos: Vector3, roll_deg := 0.0, _curl := 0.0) -> void:
	target[side] = pos
	roll[side] = roll_deg

func _process(_d: float) -> void:
	if arm.is_empty():
		return
	_solve("L", shoulder_l, -1.0)
	_solve("R", shoulder_r, 1.0)

func _frame(a: Vector3, ref: Vector3) -> Basis:
	var x := a.normalized()
	var y := (ref - x * ref.dot(x)).normalized()
	return Basis(x, y, x.cross(y))

func _solve(side: String, sh: Vector3, sgn: float) -> void:
	var d: Dictionary = arm[side]
	var E_rest: Vector3 = d["E"]
	var W_rest: Vector3 = d["W"]
	var upper_len := E_rest.length() * MODEL_SCALE
	var fore_len := (W_rest - E_rest).length() * MODEL_SCALE
	var to: Vector3 = target[side] - sh
	var dist := clampf(to.length(), absf(upper_len - fore_len) + 0.01, upper_len + fore_len - 0.005)
	var dir := to.normalized()
	var a := (upper_len * upper_len - fore_len * fore_len + dist * dist) / (2.0 * dist)
	var h := sqrt(maxf(upper_len * upper_len - a * a, 0.0))
	var pole := Vector3(sgn * 0.55, -1.0, 0.25)
	pole = (pole - dir * pole.dot(dir)).normalized()
	var elbow := sh + dir * a + pole * h
	var wrist := sh + dir * dist
	# --- rest frames (bend plane of the original mesh) ---
	var a0 := E_rest.normalized()
	var f0 := (W_rest - E_rest).normalized()
	var bend0 := (f0 - a0 * f0.dot(a0))
	if bend0.length() < 0.01:
		bend0 = Vector3(0, -1, 0)
	var n0 := a0.cross(bend0.normalized())
	var rest_u := _frame(a0, bend0)
	# --- posed frames ---
	var a1 := (elbow - sh).normalized()
	var f1 := (wrist - elbow).normalized()
	var bend1 := f1 - a1 * f1.dot(a1)
	if bend1.length() < 0.01:
		bend1 = pole
	var R_u := _frame(a1, bend1) * rest_u.inverse()
	var n_ref := R_u * n0
	var rest_f := _frame(f0, n0 - f0 * n0.dot(f0))
	var ref1 := n_ref - f1 * n_ref.dot(f1)
	if ref1.length() < 0.01:
		ref1 = pole
	var R_f := _frame(f1, ref1) * rest_f.inverse()
	R_f = Basis(f1, deg_to_rad(roll[side] * sgn)) * R_f
	var mi: MeshInstance3D = d["mi"]
	mi.position = sh
	for m in d["mats"]:
		(m as ShaderMaterial).set_shader_parameter("R_u", R_u)
		(m as ShaderMaterial).set_shader_parameter("R_f", R_f)
