extends CharacterBody3D
## Stalker enemy built from a real Outlast model. Patrols, hears/sees the player, chases via navmesh.

enum S { PATROL, CHASE }

var main: Node
@export var kind := "guard"
@export var patrol_speed := 1.6
@export var chase_speed := 3.8
@export var damage := 34.0
@export var sight_range := 16.0

var state: int = S.PATROL
var active := false
var target := Vector3.ZERO
var last_known := Vector3.ZERO
var lost_timer := 0.0
var path_timer := 0.0
var path: PackedVector3Array = PackedVector3Array()
var attack_cd := 0.0
var stuck_t := 0.0
var patrol_t := 0.0
var sway_t := 0.0
var look_dir := Vector3(0, 0, -1)
var chase_started := false

@onready var body: Node3D = $Body

func _ready() -> void:
	collision_layer = 4
	collision_mask = 1
	var mi: MeshInstance3D = $Body/Model
	for i in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(i)
		if m is StandardMaterial3D:
			var sm := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
			sm.cull_mode = BaseMaterial3D.CULL_DISABLED
			sm.roughness = 0.85
			sm.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			mi.set_surface_override_material(i, sm)

func activate(m: Node) -> void:
	main = m
	pick_patrol()
	active = true

func pick_patrol() -> void:
	target = main.random_floor_cell()
	patrol_t = 0.0
	path_timer = 0.0

func can_see(p: Node3D) -> bool:
	var eye := global_position + Vector3(0, 1.6, 0)
	var pe: Vector3 = p.global_position + Vector3(0, 1.2, 0)
	var to := pe - eye
	var d := to.length()
	var range_ := sight_range
	if not p.flash_on and not p.nv_on:
		range_ = 6.0          # in the dark they only notice you up close
	if p.crouching:
		range_ *= 0.6
	if d > range_:
		return false
	if look_dir.dot(to.normalized()) < cos(deg_to_rad(65.0)):
		return false
	var q := PhysicsRayQueryParameters3D.create(eye, pe, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _physics_process(delta: float) -> void:
	if not active or main == null or main.player == null:
		return
	var p = main.player
	attack_cd = maxf(0.0, attack_cd - delta)
	var to_p: Vector3 = p.global_position - global_position
	var dist: float = to_p.length()
	var sees: bool = (not p.dead) and can_see(p)
	var hears: bool = (not p.dead) and dist < p.noise_radius()
	match state:
		S.PATROL:
			patrol_t += delta
			if sees or hears:
				state = S.CHASE
				lost_timer = 0.0
				last_known = p.global_position
				if not chase_started:
					chase_started = true
				main.on_enemy_alert(self)
			elif global_position.distance_to(target) < 1.2 or patrol_t > 18.0 or stuck_t > 2.0:
				pick_patrol()
				stuck_t = 0.0
		S.CHASE:
			if sees or hears:
				lost_timer = 0.0
				last_known = p.global_position
			else:
				lost_timer += delta
			target = last_known
			if p.dead or lost_timer > 6.0:
				state = S.PATROL
				pick_patrol()
			if dist < 1.35 and attack_cd <= 0.0 and not p.dead:
				attack_cd = 1.3
				p.hurt(damage, global_position)
				main.on_player_hit(self)
	# path following
	path_timer -= delta
	if path_timer <= 0.0:
		path_timer = 0.3
		path = NavigationServer3D.map_get_path(main.nav_map(), global_position, target, true)
	var spd := chase_speed if state == S.CHASE else patrol_speed
	var dir := Vector3.ZERO
	var pidx := 0
	while pidx < path.size():
		var wp := path[pidx]
		var flat := Vector3(wp.x - global_position.x, 0, wp.z - global_position.z)
		if flat.length() > 0.6:
			dir = flat.normalized()
			break
		pidx += 1
	if state == S.CHASE and dist < 1.2:
		dir = Vector3.ZERO
	velocity.x = move_toward(velocity.x, dir.x * spd, 20.0 * delta)
	velocity.z = move_toward(velocity.z, dir.z * spd, 20.0 * delta)
	velocity.y = -2.0 if is_on_floor() else velocity.y - 18.0 * delta
	var before := global_position
	move_and_slide()
	if dir != Vector3.ZERO and global_position.distance_to(before) < spd * delta * 0.25:
		stuck_t += delta
	else:
		stuck_t = maxf(0.0, stuck_t - delta)
	# face movement direction (or the player when close)
	var face := dir
	if state == S.CHASE and dist < 3.0:
		face = Vector3(to_p.x, 0, to_p.z).normalized()
	if face != Vector3.ZERO:
		look_dir = look_dir.lerp(face, clampf(8.0 * delta, 0.0, 1.0)).normalized()
		rotation.y = atan2(-look_dir.x, -look_dir.z)
	# procedural lurch since the rips have no animation
	sway_t += delta * (spd * 2.2 if dir != Vector3.ZERO else 1.0)
	var lean := 0.22 if state == S.CHASE else 0.07
	body.rotation.x = lerpf(body.rotation.x, lean, 4.0 * delta)
	body.rotation.z = sin(sway_t) * (0.06 if state == S.CHASE else 0.035)
	body.position.y = absf(sin(sway_t)) * 0.05
