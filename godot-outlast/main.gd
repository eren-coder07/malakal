extends Node3D
## Asylum Trials - game logic. All geometry, props, items, lamps and characters
## are real nodes placed in scenes/level.tscn (regenerate with tools/build_scenes.gd).

const NOTES: Array[String] = [
	"PATIENT LOG 14\nThe sedatives stopped working on Tuesday. He hums at night.\nThe staff stopped answering the corridor phones.",
	"INTERNAL MEMO\nWard C is sealed. Whatever Dr. Rick is doing in the lower rooms,\nnobody who goes down comes back with the same face.",
	"SCRAWLED ON PAPER\nTHE EAST GATE OPENS WHEN YOU HAVE ALL THREE PAGES.\nRun. Don't let the guard hear you.",
]

@onready var level: Node3D = $Level
@onready var nav: NavigationRegion3D = $Level/Nav
@onready var player = $Player
@onready var hud = $HUD
@onready var env: Environment = $WorldEnvironment.environment
@onready var exit_door: StaticBody3D = $Level/Nav/ExitDoor
@onready var exit_light: OmniLight3D = $Level/ExitLight
@onready var exit_sign: Label3D = $Level/ExitSign
@onready var start_pos: Vector3 = $Level/PlayerStart.global_position

var items: Array = []
var enemies: Array = []
var floor_cells: Array[Vector3] = []
var docs_total := 0
var docs_found := 0
var exit_open := false
var game_state := "play"
var rng := RandomNumberGenerator.new()
var nav_done := false

func _ready() -> void:
	rng.seed = 1337
	player.main = self
	hud.main = self
	items = get_tree().get_nodes_in_group("items")
	enemies = get_tree().get_nodes_in_group("enemies")
	for m in $Level/FloorMarkers.get_children():
		floor_cells.append((m as Node3D).global_position)
	for it in items:
		if it.kind == "doc":
			docs_total += 1
	for e in enemies:
		e.main = self
	player.global_position = start_pos + Vector3(0, 0.05, 0)
	player.yaw = PI
	_bake_nav()
	var args := OS.get_cmdline_user_args()
	var is_harness := false
	for a in args:
		if a.begins_with("--shots") or a == "--selftest":
			is_harness = true
	if not is_harness:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		hud.say("Find the 3 documents, unlock the east gate, and escape.\nWASD move · SHIFT run · CTRL crouch · N night vision · F flashlight · E interact", 7.0)
		while not nav_done:
			await get_tree().process_frame
		await get_tree().create_timer(1.0).timeout
		for e in enemies:
			e.activate(self)
	else:
		_run_harness(args)

func _bake_nav() -> void:
	var nm := NavigationMesh.new()
	nm.agent_radius = 0.5
	nm.agent_height = 1.8
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	nav.navigation_mesh = nm
	nav.bake_navigation_mesh(false)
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

func on_enemy_alert(_e) -> void:
	pass

func on_player_hit(_e) -> void:
	pass

func on_player_dead() -> void:
	game_state = "dead"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.show_end("YOU DIED", "Press R to try again", Color(0.85, 0.1, 0.1))

func _win() -> void:
	game_state = "won"
	player.frozen = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.show_end("YOU ESCAPED", "Press R to play again", Color(0.8, 0.9, 0.8))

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
	match it.kind:
		"doc":
			docs_found += 1
			hud.say(NOTES[(docs_found - 1) % NOTES.size()], 7.0)
			if docs_found >= docs_total:
				open_exit()
		"battery":
			player.battery = minf(100.0, player.battery + 50.0)
			hud.say("Batteries +50%", 2.5)
		"medkit":
			player.health = 100.0
			hud.say("Health restored", 2.5)

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_E:
				interact()
			KEY_R:
				if game_state != "play":
					get_tree().reload_current_scene()
			KEY_ESCAPE:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif e is InputEventMouseButton and e.pressed and game_state == "play":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _process(_delta: float) -> void:
	if player.nv_on:
		env.ambient_light_color = Color(0.3, 1.0, 0.4)
		env.ambient_light_energy = 0.85
		env.fog_light_color = Color(0.0, 0.12, 0.03)
	else:
		env.ambient_light_color = Color(0.45, 0.5, 0.6)
		env.ambient_light_energy = 0.16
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

func _run_harness(args: PackedStringArray) -> void:
	while not nav_done:
		await get_tree().process_frame
	for a in args:
		if a == "--selftest":
			await _selftest()
			return
		if a.begins_with("--shots="):
			await _shots(a.substr(8))
			return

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
	get_tree().quit()

var _fails := 0
func _check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + msg)
	if not cond:
		_fails += 1

func _selftest() -> void:
	_hold_enemies()
	var map := nav_map()
	for it in items:
		var p: Vector3 = it.global_position
		var path := NavigationServer3D.map_get_path(map, start_pos, p, true)
		_check(path.size() > 1 and path[path.size() - 1].distance_to(p) < 1.5, "navmesh path start -> %s (%d pts)" % [it.kind, path.size()])
	var epath := NavigationServer3D.map_get_path(map, start_pos, exit_center() + Vector3(-2, 0, 0), true)
	_check(epath.size() > 1, "navmesh path start -> exit")
	_check(docs_total == 3, "level contains 3 documents")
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
		if it.kind == "battery":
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
	g.active = false
	_view(exit_center(), 0, 0)
	await get_tree().create_timer(1.0).timeout
	await get_tree().process_frame
	_check(game_state == "won", "reaching open gate wins")
	print("SELFTEST DONE fails=", _fails)
	get_tree().quit(1 if _fails > 0 else 0)
