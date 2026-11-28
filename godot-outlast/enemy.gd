extends CharacterBody3D
## Stalker enemy built from real Outlast models. Patrols, hears/sees the player and chases
## via the navmesh. Rigged models (Monster, Priest) get a procedural walk cycle; static OBJ
## models (Guard, Dr. Rick, Patients) get a lurching sway. Positional audio for voice + steps.

enum S { PATROL, CHASE }

var main: Node
@export var kind := "guard"
@export var patrol_speed := 1.6
@export var chase_speed := 3.8
@export var damage := 34.0
@export var sight_range := 16.0
@export var dormant := false          # waits motionless until wake() (story event)
@export var growl_sound := "growl_guard"
@export var step_sound := ""          # "" = no footstep audio (light enemies)
@export var step_pitch := 1.0
@export var voice_loop := ""          # e.g. priest chant, plays while awake
@export var skin_map: Dictionary = {}  # FBX material name -> {"albedo": path, "normal": path}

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
var idle_voice_t := 8.0
var last_step_phase := 0
var voice: AudioStreamPlayer3D
var steps: AudioStreamPlayer3D
var loop_voice: AudioStreamPlayer3D
var breath: AudioStreamPlayer3D
var skel: Skeleton3D
var bones := {}

@onready var body: Node3D = $Body

func _ready() -> void:
	collision_layer = 4
	collision_mask = 1
	var model: Node = $Body/Model
	for mi in Util._meshes(model):
		var m := mi as MeshInstance3D
		for i in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(i)
			if mat != null and skin_map.has(mat.resource_name):
				var spec: Dictionary = skin_map[mat.resource_name]
				var nm2 := StandardMaterial3D.new()
				nm2.albedo_texture = load(spec["albedo"])
				if spec.has("normal"):
					nm2.normal_enabled = true
					nm2.normal_texture = load(spec["normal"])
				nm2.cull_mode = BaseMaterial3D.CULL_DISABLED
				nm2.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
				nm2.roughness = 0.85
				m.set_surface_override_material(i, nm2)
			elif mat is StandardMaterial3D:
				var sm := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				sm.cull_mode = BaseMaterial3D.CULL_DISABLED
				sm.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
				m.set_surface_override_material(i, sm)
	skel = model.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel:
		_cache_bones()
	voice = _player3d(growl_sound, 12.0, 1.5)
	if step_sound != "" and not Settings.lite:
		steps = _player3d(step_sound, 10.0, 0.0)
	if voice_loop != "":
		loop_voice = _player3d(voice_loop, 14.0, 1.2)
		(loop_voice.stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
		(loop_voice.stream as AudioStreamWAV).loop_end = (loop_voice.stream as AudioStreamWAV).data.size() / 2
	if not Settings.lite:
		breath = _player3d("breath_raspy", 4.0, 1.5, true)
		breath.volume_db = -80.0
		breath.pitch_scale = 0.62 if kind == "monster" else (0.8 if kind == "rick" else randf_range(0.9, 1.1))

func _player3d(snd: String, unit: float, y: float, looped := false) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = Sfx.stream(snd, (snd == voice_loop and snd != "") or looped)
	p.unit_size = unit
	p.max_distance = unit * 12.0
	p.bus = "SFX"
	p.position = Vector3(0, y if y > 0.0 else 0.3, 0)
	add_child(p)
	return p

func _cache_bones() -> void:
	for i in skel.get_bone_count():
		var n := skel.get_bone_name(i)
		for side in ["L", "R"]:
			if n.ends_with("-%sUpArmTwist" % side) or n.ends_with("-%sUpArm" % side):
				bones["arm_" + side] = i
			elif n.ends_with("-%s-ForeTwist" % side):
				bones["fore_" + side] = i
			elif n.ends_with("-%sThighTwist" % side):
				bones["thigh_" + side] = i
			elif n.ends_with("-%sCalfTwist" % side):
				bones["calf_" + side] = i

func activate(m: Node) -> void:
	main = m
	pick_patrol()
	if dormant:
		return
	active = true
	if loop_voice and not loop_voice.playing:
		loop_voice.play()
	if breath and not breath.playing:
		breath.play()

func wake() -> void:
	if not dormant:
		return
	dormant = false
	active = true
	if main == null:
		return
	pick_patrol()
	if voice:
		voice.volume_db = 4.0
		voice.play()
	if loop_voice:
		loop_voice.play()
	if breath and not breath.playing:
		breath.play()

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
		_pose(delta, false, 0.0)       # idle pose (arms down) while dormant/held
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
			idle_voice_t -= delta
			if idle_voice_t <= 0.0:
				idle_voice_t = randf_range(9.0, 18.0)
				voice.volume_db = -8.0
				voice.pitch_scale = randf_range(0.8, 1.1)
				voice.play()
			if sees or hears:
				state = S.CHASE
				lost_timer = 0.0
				last_known = p.global_position
				chase_started = true
				voice.volume_db = 2.0
				voice.pitch_scale = 1.0
				voice.play()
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
	var face := dir
	if state == S.CHASE and dist < 3.0:
		face = Vector3(to_p.x, 0, to_p.z).normalized()
	if face != Vector3.ZERO:
		look_dir = look_dir.lerp(face, clampf(8.0 * delta, 0.0, 1.0)).normalized()
		rotation.y = atan2(-look_dir.x, -look_dir.z)
	if breath:
		var want_db := -2.0 if state == S.CHASE else -13.0
		breath.volume_db = lerpf(breath.volume_db, want_db, 3.0 * delta)
	var moving := dir != Vector3.ZERO
	sway_t += delta * (spd * 2.4 if moving else 1.0)
	# footsteps on every half-cycle of the walk
	var phase := int(floorf(sway_t / PI))
	if moving and phase != last_step_phase and steps:
		steps.pitch_scale = step_pitch * randf_range(0.92, 1.08)
		steps.play()
		if step_sound == "step_heavy" and main.player and global_position.distance_to(main.player.global_position) < 14.0:
			main.player.add_shake(0.25)
	last_step_phase = phase
	_pose(delta, moving, spd)

func _pose(delta: float, moving: bool, spd: float) -> void:
	var chase := state == S.CHASE
	var lean := -0.20 if chase else -0.06
	body.rotation.x = lerpf(body.rotation.x, lean if moving else 0.0, 4.0 * delta)
	body.rotation.z = sin(sway_t) * (0.05 if chase else 0.03) * (1.0 if moving else 0.3)
	body.position.y = absf(sin(sway_t)) * 0.05 * (1.0 if moving else 0.0)
	if skel == null:
		return
	var swing := sin(sway_t) * (0.75 if chase else 0.42) * (1.0 if moving else 0.0)
	var arm_down := deg_to_rad(76.0 if not chase else 62.0)
	var reach := 0.0
	if chase:
		reach = -0.9      # arms thrust forward when hunting
	for side in ["L", "R"]:
		var sg := 1.0 if side == "L" else -1.0
		var s_arm := swing * sg
		# arm: lower from T-pose (about Z), then swing forward/back (about X)
		if bones.has("arm_" + side):
			var rot := Basis(Vector3.RIGHT, -s_arm * 0.8 + reach * 0.7) * Basis(Vector3.BACK, -sg * arm_down)
			_set_global_rot(bones["arm_" + side], rot)
		if bones.has("fore_" + side):
			var rot2 := Basis(Vector3.RIGHT, -s_arm * 0.8 + reach * 0.7 - (0.5 if chase else 0.25)) * Basis(Vector3.BACK, -sg * arm_down)
			_set_global_rot(bones["fore_" + side], rot2)
		if bones.has("thigh_" + side):
			_set_global_rot(bones["thigh_" + side], Basis(Vector3.RIGHT, -swing * -sg * 0.9))
		if bones.has("calf_" + side):
			var back := maxf(0.0, swing * -sg)
			_set_global_rot(bones["calf_" + side], Basis(Vector3.RIGHT, -swing * -sg * 0.9 + back * 0.9))

## Sets a bone's orientation in skeleton space as (delta * rest_global).
func _set_global_rot(i: int, delta_rot: Basis) -> void:
	var rest_g := skel.get_bone_global_rest(i).basis
	var target := delta_rot * rest_g
	var parent := skel.get_bone_parent(i)
	var parent_g := Basis.IDENTITY
	if parent >= 0:
		parent_g = skel.get_bone_global_pose(parent).basis
	var local := parent_g.inverse() * target
	skel.set_bone_pose_rotation(i, local.get_rotation_quaternion())
