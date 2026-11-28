extends Node3D
## Drivable arcade car. Driver's-seat camera, hands on the wheel, headlights, engine audio.
## Steer with A/D, gas W, brake S. Mouse looks around inside the cabin.

signal stalled
signal stopped_dead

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
var eng: AudioStreamPlayer
var scr: AudioStreamPlayer
var shake := 0.0
var lights_on := true
var use_sim := false
var hand_roll := 62.0
var sim_gas := 0.0
var sim_steer := 0.0

@onready var seat: Node3D = $Seat
@onready var cam: Camera3D = $Seat/Camera3D
@onready var spin: Node3D = $Dash/Wheel/Spin
@onready var needle: Node3D = $Dash/Needle
@onready var arms: Node3D = $Arms
@onready var grip_l: Node3D = $Dash/Wheel/Spin/GripL
@onready var grip_r: Node3D = $Dash/Wheel/Spin/GripR
@onready var head_l: SpotLight3D = $HeadlightL
@onready var head_r: SpotLight3D = $HeadlightR
@onready var dash_light: OmniLight3D = $DashLight

func _ready() -> void:
	yaw = rotation.y
	cam.add_to_group("game_camera")
	eng = Sfx.loop("car_engine", -6.0, "SFX")
	scr = Sfx.loop("car_scrape", -80.0, "SFX")

func _exit_tree() -> void:
	if eng:
		eng.queue_free()
	if scr:
		scr.queue_free()

func _k(c: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(c) else 0.0

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and cam.current:
		var s: float = 0.0022 * float(Settings.v["sens"])
		look_yaw = clampf(look_yaw - e.relative.x * s, -1.5, 1.5)
		var inv: float = -1.0 if Settings.v["invert_y"] else 1.0
		look_pitch = clampf(look_pitch - e.relative.y * s * inv, -0.8, 0.5)

func stall() -> void:
	if stall_t >= 0.0:
		return
	stall_t = 0.0
	controls = false
	Sfx.play("car_stall", 0.0)
	stalled.emit()

func _physics_process(dt: float) -> void:
	var steer_in := 0.0
	if controls and engine_on:
		var gas := sim_gas if use_sim else _k(KEY_W)
		var brake := 0.0 if use_sim else _k(KEY_S) + _k(KEY_SPACE)
		if gas > 0.0:
			speed += 5.2 * dt
		if brake > 0.0:
			speed -= 15.0 * dt
		if gas == 0.0 and brake == 0.0:
			speed -= 1.6 * dt
		steer_in = sim_steer if use_sim else _k(KEY_A) - _k(KEY_D)
	else:
		speed -= 4.0 * dt
	speed = clampf(speed, 0.0, max_speed)
	if stall_t >= 0.0:
		stall_t += dt
		if stall_t > 1.6:
			engine_on = false
		# headlights stutter as the engine dies
		lights_on = (int(stall_t * 14.0) % 3 != 0) if stall_t < 2.4 else false
		if speed <= 0.05 and engine_on == false and stall_t > 2.5:
			stopped_dead.emit()
			stall_t = -2.0
	head_l.visible = lights_on
	head_r.visible = lights_on
	dash_light.light_energy = 0.5 if engine_on else 0.1
	steer = lerpf(steer, steer_in, 6.0 * dt)
	yaw += steer * 0.9 * clampf(speed / 5.0, 0.0, 1.0) * dt
	# gentle lane assist so the road stays drivable with keyboard steering
	var info: Dictionary = outdoor.road_info(global_position)
	lateral = info["lateral"]
	if speed > 1.5:
		yaw = lerp_angle(yaw, info["yaw"], 0.6 * dt * clampf(speed / 8.0, 0.0, 1.0))
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	global_position += fwd * speed * dt
	rotation.y = yaw
	# stay on the road: soft barrier with scraping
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
	# engine audio follows speed
	if engine_on:
		eng.volume_db = lerpf(eng.volume_db, -5.0, 4.0 * dt)
		eng.pitch_scale = 0.55 + speed / max_speed * 1.5 + (0.12 if _k(KEY_W) > 0.0 else 0.0)
	else:
		eng.volume_db = lerpf(eng.volume_db, -80.0, 6.0 * dt)
	odometer += speed * dt
	# visuals
	spin.rotation.y = -steer * 1.4
	needle.rotation.z = deg_to_rad(120.0 - minf(speed * 3.6 / 90.0, 1.0) * 240.0)
	shake = maxf(0.0, shake - dt * 1.2)
	var bump := sin(odometer * 3.1) * 0.004 * clampf(speed / 10.0, 0.0, 1.0)
	seat.position.y = 1.22 + bump + (randf_range(-1, 1) * 0.01 * shake)
	cam.rotation.y = lerpf(cam.rotation.y, look_yaw, 14.0 * dt)
	cam.rotation.x = lerpf(cam.rotation.x, look_pitch, 14.0 * dt)
	cam.rotation.z = -steer * 0.02 * clampf(speed / 10.0, 0.0, 1.0)
	# the hand mesh extends ~11 cm past the wrist, so aim the wrist short of the rim grip point
	var gl: Vector3 = arms.to_local(grip_l.global_position)
	var gr: Vector3 = arms.to_local(grip_r.global_position)
	arms.set_hand("L", gl - (gl - arms.shoulder_l).normalized() * 0.16, hand_roll)
	arms.set_hand("R", gr - (gr - arms.shoulder_r).normalized() * 0.16, hand_roll)
