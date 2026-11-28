extends Node3D
## Chapter 1: the drive up to Hollowbrook, then the walk to the front door.
## Driving beats are triggered by distance along the Road path.

enum Mode { DRIVE, EXITING, FOOT, ENTERING }

@onready var road: Path3D = $View/World/Road
@onready var car = $View/World/Car
@onready var player = $View/World/Player
@onready var hud = $HUD
@onready var pause = $PauseMenu
@onready var env: Environment = $View/World/WorldEnvironment.environment
@onready var moon: DirectionalLight3D = $View/World/Moon
@onready var rain: CPUParticles3D = $View/World/Rain
@onready var door_spot: Node3D = $View/World/Estate/House/DoorSpot
@onready var priest_window: Node3D = $View/World/Estate/House/PriestWindow

var mode: int = Mode.DRIVE
var road_len := 1.0
var beat_i := 0
var radio_song: AudioStreamPlayer
var radio_static: AudioStreamPlayer
var flash := 0.0
var next_thunder := 7.0
var base_ambient := 0.0
var stall_done := false
var scare_done := false
var t := 0.0
var finished_drive := false
var crow_t := 9.0
var howl_i := 0

var beats: Array = []

func _ready() -> void:
	road_len = road.curve.get_baked_length()
	base_ambient = env.ambient_light_energy
	car.outdoor = self
	player.main = self
	hud.main = self
	hud.set_mode("drive")
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.visible = false
	car.cam.make_current()
	car.stalled.connect(func(): Game.say("No… no no no. Not now. Come on!", 4.0, "ELIAS"))
	car.stopped_dead.connect(_on_car_dead)
	rain.add_to_group("rain")
	moon.add_to_group("moon")
	if Settings.lite:
		for grp in [get_node("View/World/Roadside"), get_node("View/World/Estate/Trees")]:
			var kids: Array = grp.get_children()
			for i in kids.size():
				if i % 2 == 1 and kids[i].name.begins_with("Tree"):
					kids[i].queue_free()
	Settings.apply_to_tree()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Sfx.loop("wind_rain", -10.0, "Ambience")
	radio_song = Sfx.loop("radio_song", -18.0, "SFX")
	radio_static = Sfx.loop("radio_static", -80.0, "SFX")
	beats = [
		[8.0, "RADIO", "…KHOL Hollow County, nine p.m. Heavy rain across the valley tonight, so keep it slow out there, folks…", 7.0],
		[95.0, "RADIO", "…the county road remains closed past Mile Marker 9. Authorities warn drivers against…", 6.0],
		[190.0, "ELIAS", "Hollowbrook Sanatorium. Twelve years empty. Sure.", 4.5],
		[290.0, "RADIO", "…still no word on the three hikers who vanished near the old Hollowbrook grounds…", 6.5],
		[390.0, "RADIO", "…kzzzt… …Crane… …turn… around…", 4.5],
		[455.0, "RADIO", "…they're awake… they're all… awake…", 4.5],
		[500.0, "ELIAS", "Who is this? Hello? …Great. Now I'm hearing things.", 5.0],
		[road_len - 190.0, "ELIAS", "That must be the estate wall. Almost there.", 4.0],
	]
	Game.say("Gas / brake / steer with the on-screen pedals · drag to look around" if TouchInput.active else "Gas: W   Brake: S   Steer: A / D   Look around: mouse", 6.0)
	for a in OS.get_cmdline_user_args():
		if a == "--selftest":
			_selftest.call_deferred()
		if a.begins_with("--shots="):
			_shots_only.call_deferred(a.substr(8))
		if a.begins_with("--roll="):
			car.hand_roll = float(a.substr(7))

func chase_intensity() -> float:
	return 0.0

func chasers() -> int:
	return 0

func on_player_dead() -> void:
	pass

func objective_text() -> String:
	match mode:
		Mode.DRIVE:
			return "OBJECTIVE: drive to the Hollowbrook estate"
		_:
			return "OBJECTIVE: enter the house"

func touch_mode() -> String:
	match mode:
		Mode.DRIVE:
			return "drive"
		Mode.FOOT:
			return "foot"
	return "none"

func drive_info() -> Dictionary:
	return {"speed": car.speed * 3.6, "remaining": maxf(road_len - car_offset(), 0.0), "total": road_len}

func car_offset() -> float:
	return road.curve.get_closest_offset(road.to_local(car.global_position))

func road_info(p: Vector3) -> Dictionary:
	var curve: Curve3D = road.curve
	var off := curve.get_closest_offset(road.to_local(p))
	var cp := curve.sample_baked(off)
	var a := curve.sample_baked(maxf(off - 1.5, 0.0))
	var b := curve.sample_baked(minf(off + 1.5, curve.get_baked_length()))
	var tg := b - a
	tg.y = 0.0
	tg = tg.normalized()
	var side := Vector3(-tg.z, 0.0, tg.x)
	var lp := road.to_local(p) - cp
	return {"lateral": lp.dot(side), "yaw": atan2(-tg.x, -tg.z), "side": side, "offset": off}

func _process(delta: float) -> void:
	t += delta
	_lightning(delta)
	var active_cam: Camera3D = car.cam if mode == Mode.DRIVE else player.cam
	if active_cam:
		rain.global_position = active_cam.global_position + Vector3(0, 13, 0)
	match mode:
		Mode.DRIVE:
			_drive_logic()
		Mode.FOOT:
			_foot_logic()

func _lightning(delta: float) -> void:
	next_thunder -= delta
	if next_thunder <= 0.0:
		next_thunder = randf_range(9.0, 20.0)
		flash = 1.0
		get_tree().create_timer(randf_range(0.4, 1.6)).timeout.connect(func(): Sfx.play("thunder", -3.0, randf_range(0.85, 1.1), "Ambience"))
	flash = maxf(0.0, flash - delta * 2.6)
	var f := flash * (0.55 + 0.45 * sin(t * 70.0))
	moon.light_energy = 0.3 + f * 2.4
	env.ambient_light_energy = base_ambient + f * 0.5

func _drive_logic() -> void:
	var off := car_offset()
	while beat_i < beats.size() and off >= beats[beat_i][0]:
		var b: Array = beats[beat_i]
		Game.say(b[2], b[3], b[1])
		if b[1] == "RADIO":
			var creepy: bool = beat_i >= 4
			Sfx.play("radio_garble", -9.0 if creepy else -14.0, 0.8 if creepy else 1.0)
			if creepy:
				Sfx.play("whisper_2", -8.0)
		beat_i += 1
	crow_t -= get_process_delta_time()
	if crow_t <= 0.0:
		crow_t = randf_range(13.0, 26.0)
		var a := randf() * TAU
		Sfx.play3d("crow_%d" % randi_range(1, 2), car.global_position + Vector3(cos(a) * 22.0, 6.0, sin(a) * 22.0), -3.0, randf_range(0.9, 1.1), 20.0)
	if howl_i < 2 and off >= [250.0, 470.0][howl_i]:
		howl_i += 1
		Sfx.play("wolf_howl", -8.0, 1.0 - 0.15 * howl_i, "Ambience")
	# the radio fades from music into static, then dies with the engine
	var k := clampf((off - 330.0) / 120.0, 0.0, 1.0)
	if car.engine_on:
		radio_song.volume_db = lerpf(-18.0, -80.0, k)
		radio_static.volume_db = lerpf(-80.0, -14.0, k)
	else:
		radio_song.volume_db = -80.0
		radio_static.volume_db = -80.0
	if not stall_done and off >= road_len - 70.0:
		stall_done = true
		car.stall()
	if car.speed < 0.3 and not car.engine_on and mode == Mode.DRIVE:
		hud.prompt_label.text = "[E] get out of the car"
	else:
		hud.prompt_label.text = ""

func _on_car_dead() -> void:
	Game.say("Fine. I'll walk.", 3.5, "ELIAS")
	await get_tree().create_timer(3.2).timeout
	if mode == Mode.DRIVE:
		Sfx.play3d("knock", car.global_position + car.global_transform.basis.x * 1.6 + Vector3(0, 1.2, 0), 2.0, 1.0, 5.0)
		Game.say("…Did something just knock on the glass?", 3.5, "ELIAS")
		await get_tree().create_timer(2.2).timeout
		if mode == Mode.DRIVE:
			Sfx.play3d("whisper_3", car.global_position + car.global_transform.basis.x * -0.5 + car.global_transform.basis.z * 1.1 + Vector3(0, 1.2, 0), 1.0, 1.0, 3.0)

func _unhandled_input(e: InputEvent) -> void:
	# the car / player live inside the 3D SubViewport, which does not receive window input by itself
	if mode == Mode.DRIVE:
		car._unhandled_input(e)
	elif mode == Mode.FOOT:
		player._unhandled_input(e)
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_E:
		if mode == Mode.DRIVE and car.speed < 0.3 and not car.engine_on:
			_exit_car()
		elif mode == Mode.FOOT and player.global_position.distance_to(door_spot.global_position) < 3.4:
			_enter_house()

func _exit_car() -> void:
	mode = Mode.EXITING
	hud.prompt_label.text = ""
	car.open_door(true)
	await Game.fade_to(1.0, 0.5)
	Sfx.play("door_creak", -8.0)
	player.global_position = car.global_position + car.global_transform.basis.x * -2.6 + Vector3(0, 0.05, 0)
	player.yaw = car.yaw
	player.pitch = 0.0
	player.process_mode = Node.PROCESS_MODE_INHERIT
	player.visible = true
	player.cam.make_current()
	hud.set_mode("foot")
	await Game.fade_to(0.0, 0.7)
	mode = Mode.FOOT
	Game.say("Rain. Mud. A dead engine. This is how every good story starts.", 5.0, "ELIAS")
	Sfx.play3d("chains", Vector3(40, 1.5, -640), 1.0, 1.0, 10.0)

func _foot_logic() -> void:
	var d: float = player.global_position.distance_to(door_spot.global_position)
	if d < 3.4:
		hud.prompt_label.text = "[E] open the front door"
	else:
		hud.prompt_label.text = ""
	if not scare_done and d < 38.0:
		scare_done = true
		priest_window.visible = true
		flash = 1.2
		Sfx.play("alert_sting", -6.0)
		Sfx.play("violin_screech", -8.0)
		Sfx.play3d("music_box", Vector3(30, 12, -704), 0.0, 1.0, 16.0)
		Game.say("…Did something just move up there?", 4.0, "ELIAS")

func _enter_house() -> void:
	mode = Mode.ENTERING
	hud.prompt_label.text = ""
	player.frozen = true
	Sfx.play("door_creak", -2.0)
	Game.say("It's open. Of course it's open.", 3.0, "ELIAS")
	await get_tree().create_timer(1.6).timeout
	Game.goto("interior", 1.2)

# ---------------------------------------------------------------- screenshot harness
func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _shot(dir: String, nm: String) -> void:
	await _frames(14)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, nm])
	print("SHOT ", nm)

func _place_car(off: float, spd: float) -> void:
	var curve: Curve3D = road.curve
	var p := road.to_global(curve.sample_baked(off))
	var info := road_info(p)
	car.global_position = p + info["side"] * 1.9 + Vector3(0, 0.06, 0)
	car.yaw = info["yaw"]
	car.rotation.y = car.yaw
	car.speed = spd

func harness(dir: String) -> void:
	await _frames(30)
	await _shot(dir, "30_drive_start")
	_place_car(110.0, 12.0)
	await _shot(dir, "31_drive_road")
	_place_car(335.0, 12.0)
	await _shot(dir, "32_drive_curve")
	car.use_sim = true
	car.sim_gas = 0.0
	car.sim_steer = 1.0
	await _frames(40)
	await _shot(dir, "32b_turning_left")
	car.sim_steer = -1.0
	await _frames(60)
	await _shot(dir, "32c_turning_right")
	car.use_sim = false
	car.sim_steer = 0.0
	_place_car(335.0, 12.0)
	_place_car(road_len - 75.0, 9.0)
	await get_tree().create_timer(2.5).timeout
	await _shot(dir, "33_engine_dying")
	await get_tree().create_timer(4.0).timeout
	await _exit_car()
	await _shot(dir, "34_on_foot_by_car")
	var cp: Vector3 = car.global_position
	player.global_position = cp + Vector3(-4.6, 0.05, -3.6)
	player.yaw = deg_to_rad(-128.0)
	player.pitch = 0.0
	await _shot(dir, "34b_parked_jeep")
	player.global_position = Vector3(40, 0.05, -628)
	player.yaw = 0.0
	player.pitch = 0.05
	await _shot(dir, "35_gate_and_house")
	player.global_position = Vector3(40, 0.05, -676)
	player.pitch = 0.32
	await _shot(dir, "36_priest_on_balcony")
	player.global_position = Vector3(40, 0.05, -700.8)
	player.pitch = 0.0
	await _shot(dir, "37_front_door_prompt")

var _fails := 0
func _check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		_fails += 1

func _selftest() -> void:
	Engine.time_scale = 3.0
	Engine.max_physics_steps_per_frame = 24
	await _frames(10)
	_check(road_len > 600.0, "road length %.0f m" % road_len)
	_check(car.cam.current, "car camera is active at start")
	_check(not player.visible and mode == Mode.DRIVE, "player hidden while driving")
	car.use_sim = true
	car.sim_gas = 1.0
	# --- real car: four wheels, steering wheel bone, hands follow the rim
	_check(car.wheels.size() == 4, "car has 4 separate wheels")
	_check(car.bone.has("steer") and car.bone.has("door") and car.bone.has("speed"), "jeep rig bones found (steering wheel, door, speedometer)")
	# --- touch controls while driving: pedals + steering buttons (real input path, no test bot)
	car.use_sim = false
	car.sim_gas = 0.0
	car.sim_steer = 0.0
	car.speed = 0.0
	TouchInput.active = true
	await _frames(3)
	_check(TouchInput.visible and TouchInput.mode == "drive", "touch layer shows driving controls")
	var tev := InputEventScreenTouch.new()
	tev.index = 0
	tev.pressed = true
	tev.position = TouchInput.button_center("gas")
	get_viewport().push_input(tev)
	var tev2 := InputEventScreenTouch.new()
	tev2.index = 1
	tev2.pressed = true
	tev2.position = TouchInput.button_center("left")
	get_viewport().push_input(tev2)
	_check(TouchInput.gas == 1.0 and TouchInput.steer == 1.0, "gas pedal + steer-left buttons register")
	for i in 40:
		await get_tree().physics_frame
	_check(car.speed > 1.5 and car.steer > 0.3, "touch pedal drives the car (%.1f m/s, steer %.2f)" % [car.speed, car.steer])
	tev.pressed = false
	get_viewport().push_input(tev)
	tev2.pressed = false
	get_viewport().push_input(tev2)
	_check(TouchInput.gas == 0.0 and TouchInput.steer == 0.0, "pedals released")
	TouchInput.active = false
	car.speed = 0.0
	car.use_sim = true
	car.sim_gas = 0.0
	car.sim_steer = 0.0
	await _frames(6)
	var hand_straight: Vector3 = car.arms.target["L"]
	var spin0: float = car.spin
	car.sim_steer = 1.0
	car.speed = 8.0
	await _frames(25)
	var hand_turned: Vector3 = car.arms.target["L"]
	_check(hand_straight.distance_to(hand_turned) > 0.05, "hands rotate with the steering wheel (%.2f m)" % hand_straight.distance_to(hand_turned))
	_check(car.spin > spin0 + 1.0, "wheels spin with speed")
	var fl: Basis = (car.wheels["FL"] as Node3D).basis
	var rl: Basis = (car.wheels["RL"] as Node3D).basis
	_check(absf(fl.get_euler().y) > 0.1 and absf(rl.get_euler().y) < 0.01, "front wheels steer, rear wheels stay straight")
	car.sim_steer = 0.0
	car.steer = 0.0
	_place_car(4.0, 0.0)
	car.sim_gas = 1.0
	var max_lat := 0.0
	var frames := 0
	while car.speed < 12.0 and frames < 900:
		await get_tree().physics_frame
		frames += 1
		max_lat = maxf(max_lat, absf(car.lateral))
	_check(car.speed >= 12.0, "car accelerates to %.1f m/s (%d frames)" % [car.speed, frames])
	var start_off := car_offset()
	var beats_before := beat_i
	frames = 0
	while car.stall_t < 0.0 and frames < 9000:
		await get_tree().physics_frame
		frames += 1
		max_lat = maxf(max_lat, absf(car.lateral))
	_check(car.stall_t >= 0.0, "engine stalls near the estate (offset %.0f / %.0f m)" % [car_offset(), road_len])
	_check(car_offset() > road_len - 90.0, "reached end of road")
	_check(max_lat < 5.0, "stayed on the road the whole way (max lateral %.2f m)" % max_lat)
	_check(beat_i > beats_before + 4, "story beats fired (%d of %d)" % [beat_i, beats.size()])
	frames = 0
	while car.engine_on or car.speed > 0.3:
		await get_tree().physics_frame
		frames += 1
		if frames > 3000:
			break
	await _frames(10)
	_check(not car.engine_on and car.speed < 0.3, "car comes to a stop with a dead engine")
	_check(hud.prompt_label.text.contains("get out"), "prompt: " + hud.prompt_label.text)
	await _exit_car()
	_check(mode == Mode.FOOT and player.visible and player.cam.current, "player gets out of the car (on foot)")
	player.global_position = Vector3(40, 0.05, -700.8)
	await _frames(6)
	_check(hud.prompt_label.text.contains("front door"), "door prompt: " + hud.prompt_label.text)
	_check(priest_window.visible, "priest silhouette revealed on approach")
	# walls: cannot walk through the house
	player.global_position = Vector3(40, 0.05, -703.0)
	player.yaw = 0.0
	player.sim_input = Vector2(0, -1)
	for i in 120:
		await get_tree().physics_frame
	player.sim_input = null
	_check(player.global_position.z > -706.0, "front wall blocks player (z=%.2f)" % player.global_position.z)
	print("DRIVE SELFTEST DONE fails=", _fails)
	Engine.time_scale = 1.0
	get_tree().quit(1 if _fails > 0 else 0)

func _shots_only(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	await harness(dir)
	get_tree().quit()
