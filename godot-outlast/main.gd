extends Node3D
## Asylum Trials - game logic. All geometry, props, items, lamps and characters
## are real nodes placed in scenes/level.tscn (regenerate with tools/build_scenes.gd).

const NOTES: Array[String] = [
	"PATIENT LOG 14\nDr. Rick has stopped charting vitals. Subject 14 ignores the sedatives\nand hums the same hymn every night. The Priest says that is the sign.",
	"INTERNAL MEMO — BOARD EYES ONLY\nWard C stays sealed. The 'transferred' patients were never transferred.\nThe east gate opens only when all three founder pages are together.",
	"FOUNDER'S PAGE\nWhat we built here was never a hospital. It was a door.\nIf you are reading this, the door is already open. Run.",
]

@onready var level: Node3D = $View/World/Level
@onready var nav: NavigationRegion3D = $View/World/Level/Nav
@onready var player = $View/World/Player
@onready var hud = $HUD
@onready var pause = $PauseMenu
@onready var env: Environment = $View/World/WorldEnvironment.environment
@onready var exit_door: StaticBody3D = $View/World/Level/Nav/ExitDoor
@onready var exit_light: OmniLight3D = $View/World/Level/ExitLight
@onready var exit_sign: Label3D = $View/World/Level/ExitSign
@onready var start_pos: Vector3 = $View/World/Level/PlayerStart.global_position

var items: Array = []
var enemies: Array = []
var floor_cells: Array[Vector3] = []
var docs_total := 0
var docs_found := 0
var exit_open := false
var game_state := "play"
var rng := RandomNumberGenerator.new()
var nav_done := false
var alerted := {}
var blackout_t := 0.0
var ending := false
var test_mode := false
var live := false
var scare_t := 28.0

func _ready() -> void:
	rng.seed = 1337
	player.main = self
	hud.main = self
	items = get_tree().get_nodes_in_group("items")
	enemies = get_tree().get_nodes_in_group("enemies")
	for m in $View/World/Level/FloorMarkers.get_children():
		floor_cells.append((m as Node3D).global_position)
	for it in items:
		if it.kind == "doc":
			docs_total += 1
	for e in enemies:
		e.main = self
	player.global_position = start_pos + Vector3(0, 0.05, 0)
	player.yaw = PI
	hud.set_mode("foot")
	if "--lite" in OS.get_cmdline_user_args():
		Settings.set_quality(0)
	Settings.apply_to_tree()
	_bake_nav()
	var args := OS.get_cmdline_user_args()
	var is_harness := false
	for a in args:
		if a.begins_with("--tour") or a.begins_with("--shots") or a.begins_with("--bench") or a == "--selftest":
			is_harness = true
	if not is_harness:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		Sfx.loop("ambient_drone", -9.0, "Ambience")
		Sfx.loop("wind_rain", -22.0, "Ambience")
		live = true
		Sfx.play("door_slam", -1.0)
		player.add_shake(0.9)
		if TouchInput.active:
			hud.say("HOW TO PLAY\nFind the 3 founder pages, unlock the east gate and escape.\nLeft thumb: move  ·  right side: look  ·  USE interact  ·  RUN / SNEAK  ·  camera icon: night vision (uses battery)  ·  sun icon: flashlight", 9.0)
		else:
			hud.say("HOW TO PLAY\nFind the 3 founder pages, unlock the east gate and escape.\nN night vision (uses battery)  ·  F flashlight  ·  E interact  ·  SHIFT run  ·  CTRL crouch", 8.0)
		Game.say("The door locked behind me. Okay. Get the story. Get out.", 5.0, "ELIAS")
		while not nav_done:
			await get_tree().process_frame
		await get_tree().create_timer(1.0).timeout
		for e in enemies:
			e.activate(self)
	else:
		_run_harness(args)

const NAV_PATH := "res://scenes/level_nav.res"

func _bake_nav() -> void:
	var rebake := "--bakenav" in OS.get_cmdline_user_args()
	if not rebake and ResourceLoader.exists(NAV_PATH):
		nav.navigation_mesh = load(NAV_PATH)       # pre-baked: no multi-second bake on slow phones
		await get_tree().physics_frame
		await get_tree().physics_frame
		nav_done = true
		return
	var nm := NavigationMesh.new()
	nm.agent_radius = 0.5
	nm.agent_height = 1.8
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	nav.navigation_mesh = nm
	nav.bake_navigation_mesh(false)
	if rebake:
		ResourceSaver.save(nm, NAV_PATH)
		print("NAVMESH SAVED ", NAV_PATH)
		get_tree().quit()
		return
	await get_tree().physics_frame
	await get_tree().physics_frame
	nav_done = true

func nav_map() -> RID:
	return nav.get_navigation_map()

func random_floor_cell() -> Vector3:
	return floor_cells[rng.randi() % floor_cells.size()]

func enemy_of(kind: String):
	for e in enemies:
		if e.kind == kind:
			return e
	return null

# ---------------------------------------------------------------- gameplay
func chasers() -> int:
	var n := 0
	for e in enemies:
		if e.state == 1:
			n += 1
	return n

func objective_text() -> String:
	if game_state == "won":
		return ""
	if exit_open:
		return "OBJECTIVE: reach the EAST GATE"
	return "OBJECTIVE: find the documents  %d/%d" % [docs_found, docs_total]

func touch_mode() -> String:
	if game_state == "dead":
		return "end"
	return "foot" if game_state == "play" else "none"

func chase_intensity() -> float:
	var best := 0.0
	for e in enemies:
		if e.state == 1 and e.active:
			var d: float = e.global_position.distance_to(player.global_position)
			best = maxf(best, clampf(1.0 - (d - 3.0) / 24.0, 0.15, 1.0))
	return best

func on_enemy_alert(e) -> void:
	if chasers() == 1:
		Sfx.play("alert_sting", -7.0)
		Sfx.play("violin_screech", -9.0)
	if not alerted.has(e.kind):
		alerted[e.kind] = true
		var lines := {
			"guard": "A guard! He's seen me — run!",
			"rick": "That's the doctor. Do NOT let him catch me.",
			"patient": "They're not sick. They're hunting.",
			"monster": "Oh god. What is that thing?!",
			"priest": "The priest… he's walking right at me.",
		}
		if lines.has(e.kind):
			Game.say(lines[e.kind], 3.5, "ELIAS")

func on_player_hit(_e) -> void:
	pass

func blackout(secs: float) -> void:
	blackout_t = secs
	for l in $View/World/Level/Lamps.get_children():
		l.set_power(false)
	Sfx.play("thunder", -4.0)
	Game.say("The power's gone. Night vision — N. Don't burn the battery.", 5.0, "ELIAS")
	get_tree().create_timer(secs).timeout.connect(func():
		for l in $View/World/Level/Lamps.get_children():
			l.set_power(true)
		Game.say("…the lights came back. Something wanted me to see.", 4.0, "ELIAS"))

func on_player_dead() -> void:
	game_state = "dead"
	pause.active = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.show_end("YOU DIED", "tap RETRY or MENU" if TouchInput.active else "R  try again        M  main menu", Color(0.85, 0.1, 0.1))

func _win() -> void:
	game_state = "won"
	player.frozen = true
	pause.active = false
	hud.show_end("YOU ESCAPED", "", Color(0.8, 0.9, 0.8))
	Sfx.play("door_slam", -2.0)
	await get_tree().create_timer(3.0).timeout
	Game.start_story("ending")

func exit_center() -> Vector3:
	return Vector3(exit_door.global_position.x + 1.2, 0.0, exit_door.global_position.z)

func open_exit() -> void:
	if exit_open:
		return
	exit_open = true
	var tw := create_tween()
	tw.tween_property(exit_door, "position:y", exit_door.position.y - 3.9, 2.0)
	for cs in exit_door.get_children():
		if cs is CollisionShape3D:
			cs.disabled = true
	Sfx.play("gate_open", 0.0)
	exit_light.light_color = Color(0.2, 1.0, 0.3)
	exit_sign.modulate = Color(0.3, 1.0, 0.4)
	hud.say("ALL DOCUMENTS FOUND\nThe east gate grinds open. RUN!", 5.0)

func nearest_item():
	var best = null
	var bd := 2.4
	for it in items:
		if it.taken:
			continue
		var d: float = it.global_position.distance_to(player.global_position)
		if d < bd:
			bd = d
			best = it
	return best

func interact() -> void:
	if game_state != "play":
		return
	var it = nearest_item()
	if it == null:
		return
	it.take()
	player.reach()
	match it.kind:
		"doc":
			docs_found += 1
			Sfx.play("paper", -2.0)
			Sfx.play("riser", -6.0)
			hud.say(NOTES[(docs_found - 1) % NOTES.size()], 8.0)
			_story_event(docs_found)
		"battery":
			player.battery = minf(100.0, player.battery + 50.0)
			Sfx.play("battery", -2.0)
			hud.say("Batteries +50%", 2.5)
		"medkit":
			player.health = 100.0
			Sfx.play("pickup", -2.0)
			hud.say("Health restored", 2.5)

func _story_event(n: int) -> void:
	if test_mode:
		if docs_found >= docs_total:
			open_exit()
		return
	match n:
		1:
			Game.say("Hollowbrook never treated anyone. It was a farm.", 4.5, "ELIAS")
			await get_tree().create_timer(3.5).timeout
			var mon = enemy_of("monster")
			if mon:
				mon.wake()
				player.add_shake(0.8)
				Game.say("What was THAT? Something just woke up…", 4.0, "ELIAS")
		2:
			await get_tree().create_timer(2.5).timeout
			blackout(14.0)
			var pr = enemy_of("priest")
			if pr:
				pr.wake()
		_:
			if docs_found >= docs_total:
				open_exit()

func _unhandled_input(e: InputEvent) -> void:
	# the player lives inside the 3D SubViewport, which does not receive window input by itself
	if is_instance_valid(player):
		player._unhandled_input(e)
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_E:
				interact()
			KEY_R:
				if game_state != "play":
					get_tree().reload_current_scene()
			KEY_M:
				if game_state == "dead":
					Game.goto("menu")
	elif e is InputEventMouseButton and e.pressed and game_state == "play" and not get_tree().paused:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _random_scare() -> void:
	var pool := ["whisper_1", "whisper_2", "whisper_3", "distant_scream", "knock", "floor_creak", "chains", "metal_scrape", "music_box", "whisper_2", "floor_creak"]
	var nm: String = pool[randi() % pool.size()]
	var ang: float = player.yaw + PI + randf_range(-1.3, 1.3)
	var d := randf_range(5.0, 11.0)
	var pos: Vector3 = player.global_position + Vector3(-sin(ang) * d, 1.3, -cos(ang) * d)
	Sfx.play3d(nm, pos, randf_range(-1.0, 4.0), randf_range(0.92, 1.05), 7.0)
	var tags := {"distant_scream": "(a distant scream)", "knock": "(knocking)", "chains": "(chains rattling)", "metal_scrape": "(metal scraping)"}
	if tags.has(nm):
		Game.say(tags[nm], 2.2)
	elif nm.begins_with("whisper"):
		Game.say("(whispers)", 2.0)

func _process(delta: float) -> void:
	if live and game_state == "play" and not get_tree().paused:
		scare_t -= delta
		if scare_t <= 0.0:
			scare_t = randf_range(22.0, 46.0) * (1.0 - 0.17 * docs_found)
			_random_scare()
	if player.nv_on:
		env.ambient_light_color = Color(0.3, 1.0, 0.4)
		env.ambient_light_energy = 0.85
		env.fog_light_color = Color(0.0, 0.12, 0.03)
	else:
		env.ambient_light_color = Color(0.45, 0.5, 0.6)
		env.ambient_light_energy = 0.16 * (1.9 if Settings.lite else 1.0)   # fewer lights on Low -> lift the ambient
		env.fog_light_color = Color(0.025, 0.03, 0.03)
	if game_state == "play":
		var it = nearest_item()
		if it == null:
			hud.prompt_label.text = ""
		else:
			var what := {"doc": "read document", "battery": "take batteries", "medkit": "use medkit"}
			hud.prompt_label.text = "[E] " + what[it.kind]
		if exit_open and player.global_position.distance_to(exit_center()) < 2.0:
			_win()
	else:
		hud.prompt_label.text = ""

# ---------------------------------------------------------------- test / screenshot harness
func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _cell(c: int, r: int) -> Vector3:
	return Vector3((c + 0.5) * 4.0, 0.0, (r + 0.5) * 4.0)

func _view(p: Vector3, yaw_deg: float, pitch_deg := 0.0) -> void:
	player.global_position = p + Vector3(0, 0.05, 0)
	player.velocity = Vector3.ZERO
	player.yaw = deg_to_rad(yaw_deg)
	player.pitch = deg_to_rad(pitch_deg)

func _shot(dir: String, nm: String) -> void:
	await _frames(12)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [dir, nm])
	print("SHOT ", nm, " ", img.get_size())

func harness(dir: String) -> void:
	while not nav_done:
		await get_tree().process_frame
	await _shots(dir)

func _run_harness(args: PackedStringArray) -> void:
	if args.size() > 0 and args[0].begins_with("--tour"):
		return
	while not nav_done:
		await get_tree().process_frame
	for a in args:
		if a == "--selftest":
			await _selftest()
			return
		if a.begins_with("--bench="):
			await _bench(int(a.substr(8)))
			return
		if a.begins_with("--shots="):
			await _shots(a.substr(8))
			get_tree().quit()
			return

func _bench(q: int) -> void:
	Settings.set_quality(q)
	_hold_enemies()
	_view(_cell(2, 7), -90, 0)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hide="):
			for nm in a.substr(7).split(","):
				var nd := level.find_child(nm, true, false)
				if nd == null:
					nd = player.find_child(nm, true, false)
				if nd:
					nd.visible = false
				elif nm == "lights":
					for l in level.find_children("*", "Light3D", true, false):
						l.visible = false
				elif nm == "flash":
					player.flash_on = false
	await _frames(40)
	var t0 := Time.get_ticks_usec()
	for i in 90:
		await get_tree().process_frame
	var dt := (Time.get_ticks_usec() - t0) / 1e6
	print("BENCH quality=%d  %.1f fps  (%.0f ms/frame)  draw_calls=%d  primitives=%d  objects=%d" % [q, 90.0 / dt, dt / 90.0 * 1000.0,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)])
	get_tree().quit()

func _hold_enemies() -> void:
	for e in enemies:
		e.active = false
		e.position = Vector3(-50, 0, -50)

func _place(e, p: Vector3, face_dir: Vector3) -> void:
	e.position = p + Vector3(0, 0.05, 0)
	e.look_dir = face_dir
	e.rotation.y = atan2(-face_dir.x, -face_dir.z)

func _shots(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	_hold_enemies()
	var guard = enemy_of("guard")
	var rick = enemy_of("rick")
	var pats: Array = []
	for e in enemies:
		if e.kind == "patient":
			pats.append(e)
	player.flash_on = true
	_view(_cell(2, 3), 160, -4)
	await _shot(dir, "01_start_room")
	_view(_cell(2, 7), -90, 0)
	_place(guard, _cell(5, 7), Vector3(-1, 0, 0))
	await _shot(dir, "02_hall_guard")
	player.nv_on = true
	await _shot(dir, "03_night_vision")
	player.nv_on = false
	guard.position = Vector3(-50, 0, -50)
	var doc = null
	for it in items:
		if it.kind == "doc":
			doc = it
			break
	_view(doc.global_position + Vector3(-1.6, 0, 1.2), -50, -20)
	await _shot(dir, "04_document_prompt")
	hud.say(NOTES[0], 9.0)
	await _frames(22)
	await _shot(dir, "04b_document_note")
	hud.note_t = 0.0
	hud.note.visible = false
	_view(_cell(14, 7), -90, 0)
	_place(rick, _cell(14, 7) + Vector3(4.0, 0, 0), Vector3(-1, 0, 0))
	rick.state = 1
	player.health = 40.0
	player.since_hurt = 0.2
	await _shot(dir, "05_chased_by_doctor")
	player.health = 100.0
	player.since_hurt = 99.0
	rick.position = Vector3(-50, 0, -50)
	rick.state = 0
	_view(_cell(2, 7), -90, 0)
	var line := [[guard, 6.0, -1.4], [rick, 6.0, 1.4], [pats[0], 10.0, -1.4], [pats[1], 10.0, 1.4]]
	for l in line:
		_place(l[0], _cell(2, 7) + Vector3(l[1], 0, l[2]), Vector3(-1, 0, 0))
	await _shot(dir, "06_lineup_all_enemies")
	for l in line:
		l[0].position = Vector3(-50, 0, -50)
	var mon = enemy_of("monster")
	var pri = enemy_of("priest")
	_view(_cell(2, 7), -90, 0)
	_place(mon, _cell(2, 7) + Vector3(7.0, 0, 0.6), Vector3(-1, 0, 0))
	_place(pri, _cell(2, 7) + Vector3(4.2, 0, -1.0), Vector3(-1, 0, 0))
	await _shot(dir, "06b_monster_and_priest")
	mon.position = Vector3(-50, 0, -50)
	pri.position = Vector3(-50, 0, -50)
	player.nv_on = true
	_view(_cell(2, 7), -90, 28)
	await _shot(dir, "06c_hands_closeup_nv")
	player.nv_on = false
	_view(_cell(18, 11) + Vector3(-1, 0, 0), -90, 0)
	await _shot(dir, "07_ward")
	for it in items:
		if it.kind == "doc":
			it.take()
	docs_found = docs_total
	open_exit()
	await get_tree().create_timer(2.2).timeout
	_view(_cell(19, 13), -90, 0)
	await _shot(dir, "08_gate_open")

func _tp(idx: int, pos: Vector2, pressed: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = idx
	ev.position = pos
	ev.pressed = pressed
	get_viewport().push_input(ev)

func _td(idx: int, pos: Vector2, rel: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = idx
	ev.position = pos
	ev.relative = rel
	get_viewport().push_input(ev)

func _touch_test() -> void:
	TouchInput.active = true
	await _frames(3)
	_check(TouchInput.visible and TouchInput.mode == "foot", "touch layer shows foot controls")
	# virtual stick: drag up = walk forward
	_view(_cell(2, 7), -90, 0)
	var x0: float = player.global_position.x
	_tp(0, Vector2(200, 560), true)
	_td(0, Vector2(200, 450), Vector2(0, -110))
	_check(TouchInput.move.y < -0.8, "stick up -> move forward (%.2f)" % TouchInput.move.y)
	for i in 70:
		await get_tree().physics_frame
	_check(player.global_position.x > x0 + 2.0, "player walks with the virtual stick (%.1f -> %.1f)" % [x0, player.global_position.x])
	_tp(0, Vector2(200, 450), false)
	_check(TouchInput.move == Vector2.ZERO, "stick released -> stop")
	# look drag on the right half
	var yaw0: float = player.yaw
	var pit0: float = player.pitch
	_tp(1, Vector2(900, 300), true)
	_td(1, Vector2(780, 270), Vector2(-120, -30))
	await _frames(3)
	_tp(1, Vector2(780, 270), false)
	_check(absf(player.yaw - yaw0) > 0.2 and absf(player.pitch - pit0) > 0.05, "right-side drag looks around (yaw %+.2f, pitch %+.2f)" % [player.yaw - yaw0, player.pitch - pit0])
	# buttons inject the keyboard actions
	var nv0: bool = player.nv_on
	_tp(2, TouchInput.button_center("nv"), true)
	_tp(2, TouchInput.button_center("nv"), false)
	await get_tree().create_timer(0.3).timeout
	_check(player.nv_on != nv0, "night-vision button toggles night vision")
	_tp(2, TouchInput.button_center("nv"), true)
	_tp(2, TouchInput.button_center("nv"), false)
	await get_tree().create_timer(0.3).timeout
	var fl0: bool = player.flash_on
	_tp(3, TouchInput.button_center("flash"), true)
	_tp(3, TouchInput.button_center("flash"), false)
	await get_tree().create_timer(0.3).timeout
	_check(player.flash_on != fl0, "flashlight button toggles the flashlight")
	player.flash_on = true
	_tp(4, TouchInput.button_center("crouch"), true)
	_tp(4, TouchInput.button_center("crouch"), false)
	await get_tree().create_timer(0.2).timeout
	_check(player.crouching, "sneak button crouches")
	_tp(4, TouchInput.button_center("crouch"), true)
	_tp(4, TouchInput.button_center("crouch"), false)
	await get_tree().create_timer(0.2).timeout
	_check(not player.crouching, "sneak button toggles back")
	_tp(5, TouchInput.button_center("run"), true)
	_check(TouchInput.sprint, "run button held -> sprint")
	_tp(5, TouchInput.button_center("run"), false)
	_check(not TouchInput.sprint, "run button released")
	# USE button picks things up
	for it in items:
		if it.kind == "battery":
			player.battery = 10.0
			_view(it.global_position + Vector3(0.4, 0, 0), 0, 0)
			await get_tree().process_frame
			_tp(6, TouchInput.button_center("use"), true)
			_tp(6, TouchInput.button_center("use"), false)
			await get_tree().create_timer(0.3).timeout
			_check(player.battery >= 59.0, "USE button picks up batteries (%.0f%%)" % player.battery)
			break
	game_state = "dead"
	await _frames(3)
	_check(TouchInput.mode == "end" and TouchInput.button_center("retry").x > 0, "game-over shows RETRY / MENU buttons")
	game_state = "play"
	await _frames(3)
	TouchInput.active = false
	player.battery = 100.0

var _fails := 0
func _check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		_fails += 1

func _selftest() -> void:
	test_mode = true
	_hold_enemies()
	var map := nav_map()
	for it in items:
		var p: Vector3 = it.global_position
		var path := NavigationServer3D.map_get_path(map, start_pos, p, true)
		_check(path.size() > 1 and path[path.size() - 1].distance_to(p) < 1.5, "navmesh path start -> %s (%d pts)" % [it.kind, path.size()])
	var epath := NavigationServer3D.map_get_path(map, start_pos, exit_center() + Vector3(-2, 0, 0), true)
	_check(epath.size() > 1, "navmesh path start -> exit")
	_check(docs_total == 3, "level contains 3 documents")
	# --- performance options: lower 3D resolution + lite mode
	var sub: SubViewport = $View/World
	var cont: SubViewportContainer = $View
	var vis := get_viewport().get_visible_rect().size
	Settings.set_value("render_scale", 0.5)
	await _frames(2)
	_check(sub.size == Vector2i(vis * 0.5) and absf(cont.scale.x - 2.0) < 0.01, "3D resolution 50%% (%s -> %s)" % [str(Vector2i(vis)), str(sub.size)])
	Settings.set_quality(0)
	await _frames(2)
	_check(Settings.lite and absf(cont.scale.x - 1.0 / 0.6) < 0.01, "Low preset = lite mode at 60%% resolution")
	var lite_env: Environment = $View/World/WorldEnvironment.environment
	_check(lite_env.tonemap_mode == Environment.TONE_MAPPER_LINEAR, "lite mode uses the cheap linear tonemap")
	var glow_on := false
	for g in level.find_children("Glow", "OmniLight3D", true, false):
		glow_on = glow_on or (g as Light3D).visible
	_check(not glow_on, "lite mode turns item glow lights off")
	Settings.set_quality(2)
	await _frames(2)
	_check(not Settings.lite and sub.size == Vector2i(vis) or cont.stretch, "High preset back at full resolution")
	await _touch_test()
	_view(_cell(2, 7), -90, 0)
	player.sim_input = Vector2(0, -1)
	var x0: float = player.global_position.x
	for i in 90:
		await get_tree().physics_frame
	player.sim_input = null
	_check(player.global_position.x > x0 + 2.0, "player walks east (%.1f -> %.1f)" % [x0, player.global_position.x])
	_view(_cell(1, 1), 90, 0)
	player.sim_input = Vector2(0, -1)
	for i in 60:
		await get_tree().physics_frame
	player.sim_input = null
	_check(player.global_position.x > 4.0 and player.global_position.x < 5.0, "wall blocks player (x=%.2f)" % player.global_position.x)
	for it in items:
		if it.kind == "doc":
			_view(it.global_position + Vector3(0.5, 0, 0), 0, 0)
			await get_tree().process_frame
			interact()
	_check(docs_found == 3, "collected %d/3 documents" % docs_found)
	_check(exit_open, "exit opens after all documents")
	player.battery = 10.0
	for it in items:
		if it.kind == "battery" and not it.taken:
			_view(it.global_position + Vector3(0.4, 0, 0), 0, 0)
			await get_tree().process_frame
			interact()
			break
	_check(player.battery >= 59.0, "battery pickup (%.0f%%)" % player.battery)
	player.toggle_nv()
	var b0: float = player.battery
	await get_tree().create_timer(1.0).timeout
	_check(player.nv_on and player.battery < b0, "night vision on and drains battery")
	player.toggle_nv()
	_view(_cell(2, 7), -90, 0)
	player.health = 100.0
	player.flash_on = true
	var g = enemy_of("guard")
	_place(g, _cell(5, 7), Vector3(-1, 0, 0))
	g.activate(self)
	var t := 0.0
	while t < 3.0 and g.state != 1:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	_check(g.state == 1, "guard spots player and starts chasing (t=%.1fs)" % t)
	var h0: float = player.health
	t = 0.0
	while t < 12.0 and player.health >= h0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	_check(absf((h0 - player.health) - 34.0) < 0.5, "guard reaches player and deals 34 dmg (%.0f -> %.0f in %.1fs)" % [h0, player.health, t])
	t = 0.0
	while t < 12.0 and game_state != "dead":
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	_check(game_state == "dead", "player can die -> game over")
	game_state = "play"
	player.dead = false
	player.frozen = false
	player.health = 100.0
	g.active = false
	g.position = Vector3(-50, 0, -50)
	# --- new enemies: Monster (FBX rig) and Priest (FBX rig)
	var mon = enemy_of("monster")
	var pri = enemy_of("priest")
	_check(mon != null and pri != null, "monster and priest exist in the level")
	_check(mon.skel != null and mon.skel.get_bone_count() > 50, "monster rig loaded (%d bones)" % mon.skel.get_bone_count())
	_check(pri.skel != null and pri.bones.has("arm_L") and pri.bones.has("thigh_R"), "priest rig bones mapped (arms/legs)")
	_check(mon.dormant and not mon.active, "monster starts dormant")
	_view(_cell(2, 7), -90, 0)
	_place(mon, _cell(5, 7), Vector3(-1, 0, 0))
	mon.wake()
	_check(not mon.dormant and mon.active, "monster wakes up")
	t = 0.0
	while t < 3.0 and mon.state != 1:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	_check(mon.state == 1, "monster spots player and chases")
	h0 = player.health
	t = 0.0
	while t < 12.0 and player.health >= h0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	_check(absf((h0 - player.health) - 70.0) < 0.5, "monster deals 70 dmg (%.0f -> %.0f)" % [h0, player.health])
	mon.active = false
	mon.position = Vector3(-50, 0, -50)
	player.health = 100.0
	player.dead = false
	game_state = "play"
	_check(pri.dormant, "priest starts dormant")
	pri.wake()
	_check(pri.active and pri.loop_voice.playing, "priest wakes and chants (3D audio loop)")
	pri.active = false
	pri.position = Vector3(-50, 0, -50)
	# --- scary audio: random 3D scares spawn positional players; enemies breathe
	var world3d: Node = $View/World
	var n3d_before := 0
	for ch in world3d.get_children():
		if ch is AudioStreamPlayer3D:
			n3d_before += 1
	for i in 6:
		_random_scare()
	var n3d_after := 0
	for ch in world3d.get_children():
		if ch is AudioStreamPlayer3D:
			n3d_after += 1
	_check(n3d_after >= n3d_before + 6, "random scare sounds spawn as 3D audio (%d new)" % (n3d_after - n3d_before))
	_check(mon.breath != null and mon.breath.stream != null and pri.breath != null, "enemies have raspy-breath audio")
	_check(mon.breath.playing, "monster breathing plays after waking")
	var lamps_node: Node = $View/World/Level/Lamps
	blackout(0.5)
	await get_tree().process_frame
	var all_off := true
	for l in lamps_node.get_children():
		all_off = all_off and not l.light.visible
	_check(all_off, "blackout turns every lamp off")
	await get_tree().create_timer(0.8).timeout
	var all_on := true
	for l in lamps_node.get_children():
		all_on = all_on and l.light.visible
	_check(all_on, "lamps come back on")
	_view(exit_center(), 0, 0)
	await get_tree().create_timer(1.0).timeout
	await get_tree().process_frame
	_check(game_state == "won", "reaching open gate wins")
	print("SELFTEST DONE fails=", _fails)
	get_tree().quit(1 if _fails > 0 else 0)
