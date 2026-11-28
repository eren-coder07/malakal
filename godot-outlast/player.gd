extends CharacterBody3D
## First-person player: movement, stamina, camcorder (night vision), flashlight,
## animated arms/hands view-model, footsteps and heartbeat audio.

const WALK := 3.2
const SPRINT := 5.4
const CROUCH_SPD := 1.6
const GRAV := 18.0

var main: Node
var yaw := 0.0
var pitch := 0.0
var health := 100.0
var stamina := 100.0
var battery := 100.0
var crouching := false
var sprinting := false
var exhausted := false
var nv_on := false
var flash_on := true
var dead := false
var frozen := false
var since_hurt := 99.0
var bob_t := 0.0
var kb := Vector3.ZERO
var speed_now := 0.0
var sim_input = null          # Vector2 override used by the self-test bot
var sim_sprint := false
var shake := 0.0
var step_dist := 0.0
var step_i := 0
var reach_t := 1.0
var cam_lift := 0.0
var mouse_vel := Vector2.ZERO
var heart: AudioStreamPlayer
var breath: AudioStreamPlayer
var base_cam_pos := Vector3.ZERO
var base_cam_rot := Vector3.ZERO

@onready var head: Node3D = $Head
@onready var cam: Camera3D = $Head/Camera3D
@onready var flash: SpotLight3D = $Head/Camera3D/Flashlight
@onready var col: CollisionShape3D = $CollisionShape3D
@onready var viewmodel: Node3D = $Head/Camera3D/ViewModel
@onready var cam_model: Node3D = $Head/Camera3D/ViewModel/Camcorder
@onready var arms: Node3D = $Head/Camera3D/ViewModel/Arms

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 4
	cam.make_current()
	cam.add_to_group("game_camera")
	flash.add_to_group("shadow_light")
	Util.no_shadow(cam_model)
	Util.no_shadow(arms)
	base_cam_pos = cam_model.position
	base_cam_rot = cam_model.rotation
	heart = Sfx.loop("heartbeat", -80.0, "SFX")
	breath = Sfx.loop("breath_heavy", -80.0, "SFX")
	Settings.apply_to_tree()
	cam.fov = Settings.v["fov"]

func _exit_tree() -> void:
	if heart:
		heart.queue_free()
	if breath:
		breath.queue_free()

func noise_radius() -> float:
	if speed_now < 0.2:
		return 0.5
	if crouching:
		return 2.5
	if sprinting:
		return 13.0
	return 6.0

func toggle_nv() -> void:
	if dead:
		return
	if not nv_on and battery <= 0.0:
		return
	nv_on = not nv_on
	Sfx.play("nv_on" if nv_on else "nv_off", -4.0)

func reach() -> void:
	reach_t = 0.0

func add_shake(a: float) -> void:
	shake = maxf(shake, a)

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not frozen and not TouchInput.active:
		var s: float = 0.0022 * float(Settings.v["sens"])
		yaw -= e.relative.x * s
		var inv: float = -1.0 if Settings.v["invert_y"] else 1.0
		pitch = clampf(pitch - e.relative.y * s * inv, -1.45, 1.45)
		mouse_vel += e.relative
	elif e is InputEventKey and e.pressed and not e.echo and not dead and not frozen:
		match e.physical_keycode:
			KEY_N:
				toggle_nv()
			KEY_F:
				flash_on = not flash_on
				Sfx.play("flash_click", -6.0)

func _k(c: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(c) else 0.0

func _physics_process(delta: float) -> void:
	since_hurt += delta
	rotation.y = yaw
	head.rotation.x = pitch
	flash.visible = flash_on and not dead
	var want_dir := Vector2.ZERO
	var want_sprint := false
	var want_crouch := false
	if not dead and not frozen:
		if sim_input != null:
			want_dir = sim_input
			want_sprint = sim_sprint
		else:
			want_dir = Vector2(_k(KEY_D) - _k(KEY_A), _k(KEY_S) - _k(KEY_W))
			want_sprint = Input.is_physical_key_pressed(KEY_SHIFT)
			want_crouch = Input.is_physical_key_pressed(KEY_CTRL) or Input.is_physical_key_pressed(KEY_C)
	if TouchInput.active and sim_input == null and not dead and not frozen:
		want_dir += TouchInput.move
		want_sprint = want_sprint or TouchInput.sprint
		want_crouch = want_crouch or TouchInput.crouch
	crouching = want_crouch
	want_dir = want_dir.limit_length(1.0)
	var moving := want_dir.length() > 0.1
	sprinting = want_sprint and moving and not crouching and not exhausted and stamina > 0.0
	var spd := CROUCH_SPD if crouching else (SPRINT if sprinting else WALK)
	var wish := (global_transform.basis * Vector3(want_dir.x, 0, want_dir.y)) * spd
	velocity.x = move_toward(velocity.x, wish.x + kb.x, 30.0 * delta)
	velocity.z = move_toward(velocity.z, wish.z + kb.z, 30.0 * delta)
	kb = kb.move_toward(Vector3.ZERO, 12.0 * delta)
	velocity.y -= GRAV * delta
	move_and_slide()
	speed_now = Vector2(velocity.x, velocity.z).length()
	# stamina
	if sprinting:
		stamina = maxf(0.0, stamina - 22.0 * delta)
		if stamina <= 0.0:
			exhausted = true
	else:
		stamina = minf(100.0, stamina + 14.0 * delta)
		if exhausted and stamina > 30.0:
			exhausted = false
	# footsteps
	if is_on_floor() and speed_now > 0.4 and not dead:
		step_dist += speed_now * delta
		var stride := 1.1 if crouching else (2.4 if sprinting else 1.9)
		if step_dist >= stride:
			step_dist = 0.0
			step_i = (step_i + 1) % 4
			var vol := -16.0 if crouching else (-2.0 if sprinting else -8.0)
			Sfx.play("step_%d" % (step_i + 1), vol, randf_range(0.9, 1.1))
	# posture + bob
	var base := 1.05 if crouching else 1.55
	var capsule := col.shape as CapsuleShape3D
	capsule.height = lerpf(capsule.height, 1.15 if crouching else 1.7, 10.0 * delta)
	col.position.y = capsule.height * 0.5
	if speed_now > 0.3:
		bob_t += delta * (speed_now * 2.2)
	var bob_on: bool = Settings.v["head_bob"]
	var bob: float = sin(bob_t) * 0.035 * clampf(speed_now / WALK, 0.0, 1.5) if bob_on else 0.0
	head.position.y = lerpf(head.position.y, base + bob, 14.0 * delta)
	cam.rotation.z = sin(bob_t * 0.5) * 0.006 * clampf(speed_now / WALK, 0.0, 1.5) if bob_on else 0.0
	# battery
	if nv_on:
		battery = maxf(0.0, battery - 0.9 * delta)
		if battery <= 0.0:
			nv_on = false
			Sfx.play("nv_off", -4.0)
	if not dead and since_hurt > 6.0 and health < 100.0:
		health = minf(100.0, health + 5.0 * delta)
	_audio_state(delta)

func _audio_state(delta: float) -> void:
	var intensity := 0.0
	if main and main.has_method("chase_intensity"):
		intensity = main.chase_intensity()
	intensity = maxf(intensity, (1.0 - health / 100.0) * 0.6)
	if dead:
		intensity = 0.0
	var target_db := -80.0 if intensity < 0.02 else lerpf(-18.0, 0.0, intensity)
	heart.volume_db = lerpf(heart.volume_db, target_db, 4.0 * delta)
	heart.pitch_scale = lerpf(0.85, 1.6, intensity)
	var tb := -6.0 if exhausted else -80.0
	breath.volume_db = lerpf(breath.volume_db, tb, 5.0 * delta)

func _process(delta: float) -> void:
	rotation.y = yaw          # look is applied at render rate so it stays smooth when physics lags
	head.rotation.x = pitch
	if TouchInput.active and not frozen and not dead:
		var tl := TouchInput.consume_look()
		if tl != Vector2.ZERO:
			var inv2: float = -1.0 if Settings.v["invert_y"] else 1.0
			yaw -= tl.x * float(Settings.v["sens"])
			pitch = clampf(pitch - tl.y * float(Settings.v["sens"]) * inv2, -1.45, 1.45)
			mouse_vel += tl * 90.0
	cam.fov = lerpf(cam.fov, float(Settings.v["fov"]) + (4.0 if sprinting else 0.0), 6.0 * delta)
	# camera shake
	shake = maxf(0.0, shake - delta * 1.8)
	if shake > 0.0:
		cam.h_offset = randf_range(-1, 1) * shake * 0.06
		cam.v_offset = randf_range(-1, 1) * shake * 0.06
	else:
		cam.h_offset = 0.0
		cam.v_offset = 0.0
	_animate_viewmodel(delta)

func _animate_viewmodel(delta: float) -> void:
	cam_lift = lerpf(cam_lift, 1.0 if nv_on else 0.0, 7.0 * delta)
	reach_t = minf(reach_t + delta * 2.6, 1.0)
	mouse_vel = mouse_vel.lerp(Vector2.ZERO, 10.0 * delta)
	var sf := clampf(speed_now / WALK, 0.0, 1.6)
	var t := Time.get_ticks_msec() / 1000.0
	var breathe := sin(t * 1.7) * 0.004
	var vm := Vector3(sin(bob_t * 0.5) * 0.012 * sf, -absf(sin(bob_t)) * 0.016 * sf + breathe, 0.0)
	if sprinting:
		vm += Vector3(0.02, -0.04, 0.03)
	vm += Vector3(-mouse_vel.x * 0.0006, mouse_vel.y * 0.0006, 0.0).limit_length(0.05)
	if not Settings.v["head_bob"]:
		vm = Vector3(0, breathe, 0)
	viewmodel.position = viewmodel.position.lerp(vm, 12.0 * delta)
	viewmodel.rotation.z = lerpf(viewmodel.rotation.z, -mouse_vel.x * 0.002 - (0.12 if sprinting else 0.0), 8.0 * delta)
	# camcorder: lifted toward the eye while night vision is on
	var lift := Vector3(-0.045, 0.05, 0.0) * cam_lift
	cam_model.position = base_cam_pos + lift
	cam_model.rotation = base_cam_rot + Vector3(deg_to_rad(6.0) * cam_lift, 0.0, 0.0)
	# hands follow the camcorder (viewmodel space)
	var c := Vector3(0.2, -0.17, -0.42) + lift
	var rwrist := c + Vector3(0.075, -0.075, 0.15)
	var lwrist := c + Vector3(-0.05, -0.13, 0.15)
	if reach_t < 1.0:
		var k := sin(reach_t * PI)
		rwrist += Vector3(-0.12, 0.08, -0.38) * k
	arms.set_hand("R", rwrist, 8.0, 0.55 if reach_t >= 1.0 else 0.1)
	arms.set_hand("L", lwrist, -8.0, 0.55)
	var show_vm := not dead
	viewmodel.visible = show_vm

func hurt(amount: float, from: Vector3) -> void:
	if dead:
		return
	health -= amount
	since_hurt = 0.0
	var d := global_position - from
	d.y = 0
	kb = d.normalized() * 6.0
	add_shake(1.0)
	Sfx.play("hit", -2.0)
	Sfx.play("hurt", -3.0, randf_range(0.9, 1.1))
	if health <= 0.0:
		health = 0.0
		dead = true
		nv_on = false
		Sfx.play("death", 0.0)
		if main:
			main.on_player_dead()
