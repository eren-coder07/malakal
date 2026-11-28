extends CharacterBody3D
## First-person player: movement, stamina, camcorder (night vision), flashlight.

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

@onready var head: Node3D = $Head
@onready var cam: Camera3D = $Head/Camera3D
@onready var flash: SpotLight3D = $Head/Camera3D/Flashlight
@onready var col: CollisionShape3D = $CollisionShape3D
@onready var cam_model: Node3D = $Head/Camera3D/Camcorder

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 4
	cam.make_current()
	Util.no_shadow(cam_model)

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

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not frozen:
		yaw -= e.relative.x * 0.0022
		pitch = clampf(pitch - e.relative.y * 0.0022, -1.45, 1.45)
	elif e is InputEventKey and e.pressed and not e.echo and not dead:
		match e.physical_keycode:
			KEY_N:
				toggle_nv()
			KEY_F:
				flash_on = not flash_on

func _k(c: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(c) else 0.0

func _physics_process(delta: float) -> void:
	since_hurt += delta
	rotation.y = yaw
	head.rotation.x = pitch
	flash.visible = flash_on and not dead
	if cam_model:
		cam_model.visible = true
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
	# posture + bob
	var base := 1.05 if crouching else 1.55
	var capsule := col.shape as CapsuleShape3D
	capsule.height = lerpf(capsule.height, 1.15 if crouching else 1.7, 10.0 * delta)
	col.position.y = capsule.height * 0.5
	if speed_now > 0.3:
		bob_t += delta * (speed_now * 2.2)
	var bob := sin(bob_t) * 0.035 * clampf(speed_now / WALK, 0.0, 1.5)
	head.position.y = lerpf(head.position.y, base + bob, 14.0 * delta)
	cam.rotation.z = sin(bob_t * 0.5) * 0.006 * clampf(speed_now / WALK, 0.0, 1.5)
	# battery
	if nv_on:
		battery = maxf(0.0, battery - 0.9 * delta)
		if battery <= 0.0:
			nv_on = false
	# regen health
	if not dead and since_hurt > 6.0 and health < 100.0:
		health = minf(100.0, health + 5.0 * delta)

func hurt(amount: float, from: Vector3) -> void:
	if dead:
		return
	health -= amount
	since_hurt = 0.0
	var d := global_position - from
	d.y = 0
	kb = d.normalized() * 6.0
	if health <= 0.0:
		health = 0.0
		dead = true
		nv_on = false
		if main:
			main.on_player_dead()
