extends Node3D
## First-person arms (Far Cry 3 style view-model). Meshes are real nodes in arms.tscn;
## this script only solves 2-bone IK so each hand reaches its target.

@export var shoulder_l := Vector3(-0.19, -0.27, 0.12)
@export var shoulder_r := Vector3(0.19, -0.27, 0.12)
@export var upper_len := 0.30
@export var fore_len := 0.27

var target := {"L": Vector3(-0.1, -0.3, -0.35), "R": Vector3(0.2, -0.25, -0.35)}
var roll := {"L": 0.0, "R": 0.0}
var curl := {"L": 0.0, "R": 0.0}
var n := {}

func _ready() -> void:
	for s in ["L", "R"]:
		n[s] = {
			"upper": get_node("Upper_" + s), "elbow": get_node("Elbow_" + s),
			"fore": get_node("Fore_" + s), "hand": get_node("Hand_" + s),
		}

func set_hand(side: String, pos: Vector3, roll_deg := 0.0, curl_amt := 0.4) -> void:
	target[side] = pos
	roll[side] = roll_deg
	curl[side] = curl_amt

func _basis_y(dir: Vector3) -> Basis:
	var ref := Vector3.BACK if absf(dir.dot(Vector3.BACK)) < 0.9 else Vector3.RIGHT
	var x := dir.cross(ref).normalized()
	var z := x.cross(dir).normalized()
	return Basis(x, dir, z)

func _process(_d: float) -> void:
	if n.is_empty():
		return
	_solve("L", shoulder_l, -1.0)
	_solve("R", shoulder_r, 1.0)

func _solve(side: String, sh: Vector3, sgn: float) -> void:
	var p: Dictionary = n[side]
	var w: Vector3 = target[side]
	var to := w - sh
	var d := clampf(to.length(), absf(upper_len - fore_len) + 0.01, upper_len + fore_len - 0.005)
	var dir := to.normalized()
	var a := (upper_len * upper_len - fore_len * fore_len + d * d) / (2.0 * d)
	var h := sqrt(maxf(upper_len * upper_len - a * a, 0.0))
	var pole := Vector3(sgn * 0.55, -1.0, 0.25)
	pole = (pole - dir * pole.dot(dir)).normalized()
	var elbow := sh + dir * a + pole * h
	var wrist := sh + dir * d
	_seg(p["upper"], sh, elbow)
	(p["elbow"] as Node3D).position = elbow
	_seg(p["fore"], elbow, wrist)
	var hand: Node3D = p["hand"]
	var fdir := (wrist - elbow).normalized()
	hand.position = wrist
	hand.basis = _basis_y(fdir).rotated(fdir, deg_to_rad(roll[side]))
	for f in hand.get_children():
		if f.name.begins_with("Finger"):
			f.rotation.x = deg_to_rad(-20.0 - 55.0 * curl[side])

func _seg(node: Node3D, a: Vector3, b: Vector3) -> void:
	var dir := (b - a).normalized()
	node.position = (a + b) * 0.5
	node.basis = _basis_y(dir)
