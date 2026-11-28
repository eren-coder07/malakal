extends Node3D
## Drivable REAL Outlast Jeep. Arcade driving model (road-following assist) with a fully animated
## vehicle: four separate wheels that spin and steer, suspension pitch/roll/bumps, the Jeep's own
## steering-wheel bone (the hands follow the rim), speedometer + RPM needle bones and an opening door.
## Steer A/D, gas W, brake S. The mouse looks around the cabin.

signal stalled
signal stopped_dead

const WHEEL_LOCK := 1.9          # steering wheel rotation at full lock (rad)
const WHEEL_STEER := 0.5         # road wheel yaw at full lock (rad)

var outdoor: Node
var speed := 0.0
var steer := 0.0
var yaw := 0.0
var look_yaw := 0.0
var look_pitch := -0.1
var max_speed := 17.0
var engine_on := true
var controls := true
var stall_t := -1.0
var lateral := 0.0
var scrape_amt := 0.0
var odometer := 0.0
var shake := 0.0
var lights_on := true
var use_sim := false
var sim_gas := 0.0
var sim_steer := 0.0
var hand_roll := -62.0
var door_open := 0.0
var door_target := 0.0
var spin := 0.0
var prev_speed := 0.0
var pitch := 0.0
var roll := 0.0
var key_t := -1.0

@export var steer_center := Vector3.ZERO
@export var steer_axis := Vector3(0, 0, 1)
@export var steer_radius := 0.0215
@export var body_xf := Transform3D.IDENTITY
@export var skin_map: Dictionary = {}

var eng: AudioStreamPlayer
var scr: AudioStreamPlayer
var road: AudioStreamPlayer
var roof: AudioStreamPlayer
var skel: Skeleton3D
var bone := {}
var wheels := {}

@onready var chassis: Node3D = $Chassis
@onready var body: Node3D = $Chassis/Body
@onready var seat: Node3D = $Chassis/Seat
@onready var cam: Camera3D = $Chassis/Seat/Camera3D
@onready var arms: Node3D = $Chassis/Arms
@onready var head_l: SpotLight3D = $Chassis/HeadlightL
@onready var head_r: SpotLight3D = $Chassis/HeadlightR
@onready var dash_light: OmniLight3D = $Chassis/DashLight

func _ready() -> void:
	yaw = rotation.y
	cam.add_to_group("game_camera")
	for k in ["FL", "FR", "RL", "RR"]:
		wheels[k] = body.get_node("Wheel_" + k)
	_setup_materials()
	eng = Sfx.loop("car_engine", -6.0, "SFX")
	scr = Sfx.loop("car_scrape", -80.0, "SFX")
	road = Sfx.loop("tire_road", -80.0, "SFX")
	roof = Sfx.loop("rain_roof", -16.0, "Ambience")

func _exit_tree() -> void:
	for p in [eng, scr, road, roof]:
		if p:
			p.queue_free()

## The FBX keeps broken texture paths, so rebuild each surface material from skin_map by name
## and hide the baked-in wheel surface (the four wheels are separate nodes now).
func _setup_materials() -> void:
	var jeep: Node = body.get_node("Jeep")
	skel = jeep.find_child("Skeleton3D", true, false) as Skeleton3D
	for i in skel.get_bone_count():
		var n := skel.get_bone_name(i)
		if n.ends_with("steeringwheel"):
			bone["steer"] = i
		elif n.ends_with("_door"):
			bone["door"] = i
		elif n.begins_with("Speed"):
			bone["speed"] = i
		elif n.begins_with("RPM"):
			bone["rpm"] = i
	var hide := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode unshaded;\nvoid fragment() { discard; }\n"
	hide.shader = sh
	for mi in Util._meshes(jeep):
		var m := mi as MeshInstance3D
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in m.mesh.get_surface_count():
			var src := m.mesh.surface_get_material(i)
			var nm := src.resource_name if src else ""
			if nm.begins_with("JeepWheel"):
				m.set_surface_override_material(i, hide)
			elif skin_map.has(nm):
				m.set_surface_override_material(i, _make_mat(skin_map[nm]))
	var tire := StandardMaterial3D.new()
	tire.roughness = 0.9
	for k in wheels:
		(wheels[k] as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _make_mat(d: Dictionary) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.roughness = 0.75
	if d.has("albedo"):
		m.albedo_texture = load(d["albedo"])
	if d.has("normal"):
		m.normal_enabled = true
		m.normal_texture = load(d["normal"])
	if d.has("metal"):
		m.metallic = 0.5
		m.metallic_texture = load(d["metal"])
		m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	if d.has("emit"):
		m.emission_enabled = true
		m.emission_texture = load(d["emit"])
		m.emission_energy_multiplier = 1.3
	if d.has("color"):
		m.albedo_color = d["color"]
	if d.has("emit_color"):
		m.emission_enabled = true
		m.emission = d["emit_color"]
		m.emission_energy_multiplier = d.get("emit_energy", 1.0)
	if d.get("glass", false):
		m.albedo_color = Color(0.05, 0.07, 0.09, 0.22)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.05
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _k(c: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(c) else 0.0

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and cam.current and not TouchInput.active:
		var s: float = 0.0022 * float(Settings.v["sens"])
		look_yaw = clampf(look_yaw - e.relative.x * s, -1.5, 1.5)
		var inv: float = -1.0 if Settings.v["invert_y"] else 1.0
		look_pitch = clampf(look_pitch - e.relative.y * s * inv, -0.8, 0.5)

func stall() -> void:
	if stall_t >= 0.0:
		return
	stall_t = 0.0
	controls = false
	key_t = 0.0                       # the driver frantically turns the key
	Sfx.play("car_stall", 0.0)
	Sfx.play("key_turn", -4.0)
	get_tree().create_timer(0.8).timeout.connect(func(): Sfx.play("key_turn", -4.0))
	get_tree().create_timer(1.7).timeout.connect(func(): Sfx.play("key_turn", -2.0))
	stalled.emit()

func open_door(on := true) -> void:
	door_target = 1.0 if on else 0.0
	Sfx.play("car_door", -2.0)

func _physics_process(dt: float) -> void:
	var steer_in := 0.0
	if TouchInput.active and cam.current:
		var tl := TouchInput.consume_look()
		look_yaw = clampf(look_yaw - tl.x * float(Settings.v["sens"]), -1.5, 1.5)
		look_pitch = clampf(look_pitch - tl.y * float(Settings.v["sens"]), -0.8, 0.5)
	if controls and engine_on:
		var gas := sim_gas if use_sim else maxf(_k(KEY_W), TouchInput.gas if TouchInput.active else 0.0)
		var brake := 0.0 if use_sim else maxf(_k(KEY_S) + _k(KEY_SPACE), TouchInput.brake if TouchInput.active else 0.0)
		if gas > 0.0:
			speed += 5.2 * dt
		if brake > 0.0:
			speed -= 15.0 * dt
		if gas == 0.0 and brake == 0.0:
			speed -= 1.6 * dt
		steer_in = sim_steer if use_sim else clampf(_k(KEY_A) - _k(KEY_D) + (TouchInput.steer if TouchInput.active else 0.0), -1.0, 1.0)
	else:
		speed -= 4.0 * dt
	speed = clampf(speed, 0.0, max_speed)
	if stall_t >= 0.0:
		stall_t += dt
		if stall_t > 1.6:
			engine_on = false
		lights_on = (int(stall_t * 14.0) % 3 != 0) if stall_t < 2.4 else false
		if speed <= 0.05 and engine_on == false and stall_t > 2.5:
			stopped_dead.emit()
			stall_t = -2.0
	head_l.visible = lights_on
	head_r.visible = lights_on
	dash_light.light_energy = 0.15 if engine_on else 0.03
	steer = lerpf(steer, steer_in, 6.0 * dt)
	yaw += steer * 0.9 * clampf(speed / 5.0, 0.0, 1.0) * dt
	var info: Dictionary = outdoor.road_info(global_position)
	lateral = info["lateral"]
	if speed > 1.5:
		yaw = lerp_angle(yaw, info["yaw"], 0.6 * dt * clampf(speed / 8.0, 0.0, 1.0))
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	global_position += fwd * speed * dt
	rotation.y = yaw
	var lim := 4.6
	scrape_amt = 0.0
	if absf(lateral) > lim:
		var push: Vector3 = -info["side"] * signf(lateral)
		global_position += push * (absf(lateral) - lim) * 0.6
		speed *= (1.0 - 1.4 * dt)
		scrape_amt = clampf((absf(lateral) - lim) * 2.0 + 0.4, 0.0, 1.0)
		shake = maxf(shake, 0.35)
		yaw = lerp_angle(yaw, info["yaw"], 1.4 * dt)
	scr.volume_db = lerpf(scr.volume_db, -80.0 if scrape_amt <= 0.0 else -6.0, 12.0 * dt)
	var sp := clampf(speed / max_speed, 0.0, 1.0)
	road.volume_db = lerpf(road.volume_db, -80.0 if speed < 0.3 else lerpf(-26.0, -8.0, sp), 6.0 * dt)
	road.pitch_scale = 0.7 + sp * 0.9
	roof.volume_db = lerpf(roof.volume_db, -10.0 if cam.current else -80.0, 4.0 * dt)
	if engine_on:
		eng.volume_db = lerpf(eng.volume_db, -5.0, 4.0 * dt)
		eng.pitch_scale = 0.55 + speed / max_speed * 1.5 + (0.12 if (_k(KEY_W) > 0.0 or sim_gas > 0.0) else 0.0)
	else:
		eng.volume_db = lerpf(eng.volume_db, -80.0, 6.0 * dt)
	odometer += speed * dt
	_animate(dt)
	prev_speed = speed

func _animate(dt: float) -> void:
	# --- chassis: pitch with accel/brake, roll in corners, road bumps ---------------------
	var accel := (speed - prev_speed) / maxf(dt, 0.0001)
	var want_pitch := clampf(accel * 0.006, -0.05, 0.035)
	var want_roll := clampf(steer * speed * 0.0032, -0.06, 0.06)
	pitch = lerpf(pitch, want_pitch, 4.0 * dt)
	roll = lerpf(roll, want_roll, 4.0 * dt)
	var sp := clampf(speed / max_speed, 0.0, 1.0)
	var bump := (sin(odometer * 5.3) * 0.5 + sin(odometer * 11.7) * 0.5) * 0.006 * sp
	var rough := sin(odometer * 23.0) * 0.0012 * sp
	shake = maxf(0.0, shake - dt * 1.2)
	chassis.rotation = Vector3(pitch + rough, 0.0, roll + bump * 0.6)
	chassis.position.y = bump + randf_range(-1, 1) * 0.008 * shake
	# --- wheels: spin from speed, front pair steers ----------------------------------------
	spin += speed / 0.40 * dt
	for k in wheels:
		var yaw_w := steer * WHEEL_STEER if k.begins_with("F") else 0.0
		(wheels[k] as Node3D).basis = Basis(Vector3.UP, yaw_w) * Basis(Vector3.RIGHT, spin)
	# --- steering wheel bone follows the driver's input -------------------------------------
	var wheel_ang := steer * WHEEL_LOCK
	var R := Basis(steer_axis, -wheel_ang)
	if bone.has("steer"):
		_rot_bone(bone["steer"], steer_center, R)
	if bone.has("door"):
		door_open = lerpf(door_open, door_target, 2.2 * dt)
		_rot_bone(bone["door"], skel.get_bone_global_rest(bone["door"]).origin, Basis(Vector3.UP, -1.15 * door_open))
	if bone.has("speed"):
		var f := clampf(speed * 3.6 / 100.0, 0.0, 1.0)
		_rot_bone(bone["speed"], skel.get_bone_global_rest(bone["speed"]).origin, Basis(Vector3.BACK, -f * 4.0))
	if bone.has("rpm"):
		var rp := 0.12 + sp * 0.5 + (0.06 * sin(odometer * 9.0) if engine_on else 0.0)
		if not engine_on:
			rp = 0.0
		_rot_bone(bone["rpm"], skel.get_bone_global_rest(bone["rpm"]).origin, Basis(Vector3.BACK, -rp * 4.2))
	# --- cabin camera + hands ----------------------------------------------------------------
	cam.rotation.y = lerpf(cam.rotation.y, look_yaw, 14.0 * dt)
	cam.rotation.x = lerpf(cam.rotation.x, look_pitch, 14.0 * dt)
	_hands(R, dt)

func _rot_bone(i: int, pivot: Vector3, R: Basis) -> void:
	var rest := skel.get_bone_global_rest(i)
	skel.set_bone_global_pose_override(i, Transform3D(R * rest.basis, pivot + R * (rest.origin - pivot)), 1.0, true)

## Hands grip the wheel at 10 and 2 o'clock and rotate with it; when the engine dies the right hand
## reaches for the ignition key and twists it.
func _hands(R: Basis, dt: float) -> void:
	var a := steer_axis
	var e1 := (Vector3.RIGHT - a * a.x).normalized()
	var e2 := a.cross(e1)
	var r := steer_radius * 0.9
	var p_left := steer_center + R * (e1 * 0.866 * r + e2 * 0.5 * r)    # driver's left = +X in Jeep space
	var p_right := steer_center + R * (-e1 * 0.866 * r + e2 * 0.5 * r)
	var gl: Vector3 = body_xf * p_left
	var gr: Vector3 = body_xf * p_right
	var roll_l := hand_roll
	var roll_r := hand_roll
	if key_t >= 0.0:
		key_t += dt
		var k := sin(clampf(key_t / 1.8, 0.0, 1.0) * PI)
		var key_pos: Vector3 = body_xf * (steer_center + Vector3(-0.02, -0.024, 0.013))
		gr = gr.lerp(key_pos, k)
		roll_r = hand_roll + 28.0 * k * sin(key_t * 14.0)
		if key_t > 1.8:
			key_t = -1.0
	var sl: Vector3 = arms.shoulder_l
	var sr: Vector3 = arms.shoulder_r
	arms.set_hand("L", gl - (gl - sl).normalized() * 0.16, roll_l)
	arms.set_hand("R", gr - (gr - sr).normalized() * 0.16, roll_r)
