extends Node
## Generates every .tscn in the project (level, props, items, enemies, player, HUD, main).
## Run:  godot --headless --path . res://tools/build_runner.tscn   (autoloads must exist)
## Open the resulting scenes in the Godot editor to move/edit any model.

const CELL := 4.0
const WALL_H := 3.2

# '#' wall  '.' floor  'D' doorway  S start  K document  B battery  M medkit
# G guard  R doctor  P patient  E exit gate
# props: w wheelchair, b bed, c crate, o barrel, d desk, t cart, f cabinet
const LAYOUT: Array[String] = [
	"#########################",
	"#S..#.....#.......#.....#",
	"#...#..f..#...b...#..K..#",
	"#.c.D..N..#.......D..o..#",
	"#...#..d..#...b...#.....#",
	"###.#######.......#######",
	"#.......w...........t...#",
	"#.....o.....P.c.........#",
	"#.......B.........w.....#",
	"####.######.###.#########",
	"#....#.....#.Y.#........#",
	"#.B..#..K..#.M.#...c.o..#",
	"#....D.....D...D....f...#",
	"#..G.#..R..#...#..P...K.E",
	"#########################",
]
# lamp cells: [col, row, flicker]
const LIGHTS: Array = [
	[2, 2, false], [14, 2, true], [21, 2, false],
	[3, 7, false], [9, 7, true], [15, 7, false], [20, 7, true], [23, 7, false],
	[8, 11, true], [13, 11, false], [20, 11, false], [8, 3, false],
]
const PROPS := {
	"w": ["Wheelchair", "wheelchair_01"],
	"b": ["BedFrame", "old_bed_frame"],
	"c": ["WoodenCrate", "wooden_crate_01"],
	"o": ["Barrel", "barrel_03"],
	"d": ["OfficeDesk", "metal_office_desk"],
	"t": ["StorageCart", "industrial_storage_cart"],
	"f": ["Cabinet", "vintage_cabinet_01"],
}

var rng := RandomNumberGenerator.new()
var rows: Array[String] = []
var mats := {}

func _ready() -> void:
	rng.seed = 42
	for r in LAYOUT:
		rows.append(r + "#")
	for d in ["scenes", "scenes/props", "scenes/items", "scenes/enemies", "materials"]:
		DirAccess.make_dir_recursive_absolute("res://" + d)
	_materials()
	for k in PROPS:
		_prop_scene(PROPS[k][0], PROPS[k][1])
	_lamp_scene()
	_item_scenes()
	_arms_scene()
	_enemy_scenes()
	_player_scene()
	_hud_scene()
	_level_scene()
	_main_scene()
	print("SCENES BUILT")
	get_tree().quit()

# ------------------------------------------------------------ helpers
func add(parent: Node, child: Node, owner_node: Node, nm := "") -> Node:
	if nm != "":
		child.name = nm
	parent.add_child(child)
	child.owner = owner_node
	return child

func save_scene(root: Node, path: String) -> void:
	var ps := PackedScene.new()
	var err := ps.pack(root)
	if err != OK:
		push_error("pack failed " + path)
	ResourceSaver.save(ps, path)
	root.free()
	print("saved ", path)

func inst(path: String) -> Node3D:
	return (load(path) as PackedScene).instantiate() as Node3D

func inst_node(path: String) -> Node:
	return (load(path) as PackedScene).instantiate()

func model_path(m: String) -> String:
	return "res://assets/models/%s/%s.gltf" % [m, m]

func _mat(name: String, tex: String, uv: float, tri: bool) -> void:
	var m := StandardMaterial3D.new()
	var base := "res://assets/tex/%s/%s_" % [tex, tex]
	m.albedo_texture = load(base + "Diffuse.jpg")
	m.normal_enabled = true
	m.normal_texture = load(base + "nor_gl.jpg")
	m.roughness_texture = load(base + "Rough.jpg")
	m.uv1_triplanar = tri
	m.uv1_world_triplanar = tri
	m.uv1_scale = Vector3(uv, uv, uv if tri else 1.0)
	var path := "res://materials/%s.tres" % name
	ResourceSaver.save(m, path)
	mats[name] = load(path)

func _materials() -> void:
	_mat("wall", "peeling_painted_wall", 0.5, true)
	_mat("floor", "dirty_tiles", 0.5, false)
	_mat("ceiling", "ceiling_interior", 0.5, false)
	_mat("rusty_metal", "rusty_metal_02", 0.5, true)

# ------------------------------------------------------------ prefabs
func _prop_scene(nm: String, model: String) -> void:
	var root := StaticBody3D.new()
	root.name = nm
	var mdl := inst(model_path(model))
	add(root, mdl, root, "Model")
	var bb := Util.aabb_of(mdl)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = bb.size
	cs.shape = bs
	cs.position = bb.get_center()
	add(root, cs, root, "Collision")
	save_scene(root, "res://scenes/props/%s.tscn" % nm.to_snake_case())

func _lamp_scene() -> void:
	var root := Node3D.new()
	root.name = "CeilingLamp"
	root.set_script(load("res://lamp.gd"))
	var mdl := inst(model_path("caged_hanging_light"))
	add(root, mdl, root, "Model")
	var bb := Util.aabb_of(mdl)
	mdl.position = Vector3(0, -bb.end.y, 0)
	var lt := OmniLight3D.new()
	lt.omni_range = 11.0
	lt.light_energy = 1.6
	lt.light_color = Color(1.0, 0.92, 0.75)
	lt.omni_attenuation = 1.3
	lt.position = Vector3(0, -0.9, 0)
	add(root, lt, root, "Light")
	save_scene(root, "res://scenes/props/ceiling_lamp.tscn")

func _glow(parent: Node, owner_node: Node, col: Color, rng_m: float, energy: float, y: float) -> void:
	var lt := OmniLight3D.new()
	lt.omni_range = rng_m
	lt.light_energy = energy
	lt.light_color = col
	lt.position = Vector3(0, y, 0)
	add(parent, lt, owner_node, "Glow")

func _item_scenes() -> void:
	# document
	var d := Node3D.new()
	d.name = "Document"
	d.set_script(load("res://item.gd"))
	d.set("kind", "doc")
	var binder := inst(model_path("binder_notebook"))
	add(d, binder, d, "Binder")
	binder.position = Vector3(0, 0.95, 0)
	binder.scale = Vector3.ONE * 2.2
	binder.rotation = Vector3(deg_to_rad(-20), 0, 0)
	_glow(d, d, Color(1.0, 0.85, 0.4), 3.5, 0.9, 1.2)
	save_scene(d, "res://scenes/items/document.tscn")
	# battery
	var b := Node3D.new()
	b.name = "Battery"
	b.set_script(load("res://item.gd"))
	b.set("kind", "battery")
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.1, 0.9, 0.2)
	bm.emission_enabled = true
	bm.emission = Color(0.1, 0.9, 0.2)
	bm.emission_energy_multiplier = 1.2
	for i in 3:
		var cm := CylinderMesh.new()
		cm.top_radius = 0.035
		cm.bottom_radius = 0.035
		cm.height = 0.18
		cm.material = bm
		var mi := MeshInstance3D.new()
		mi.mesh = cm
		add(b, mi, b, "Cell%d" % (i + 1))
		mi.position = Vector3(i * 0.09 - 0.09, 0.1, 0)
		mi.rotation.z = PI * 0.5
	_glow(b, b, Color(0.3, 1.0, 0.4), 2.5, 0.7, 0.5)
	save_scene(b, "res://scenes/items/battery.tscn")
	# medkit
	var m := Node3D.new()
	m.name = "Medkit"
	m.set_script(load("res://item.gd"))
	m.set("kind", "medkit")
	add(m, inst(model_path("medical_box")), m, "Model")
	_glow(m, m, Color(1.0, 0.4, 0.4), 3.0, 0.6, 0.6)
	save_scene(m, "res://scenes/items/medkit.tscn")

func _apose_mesh(src: String, dst: String) -> String:
	## The OBJ rips are T-posed. Rotate the arm vertices about the shoulders so the arms hang.
	var mesh: ArrayMesh = load(src)
	var out := ArrayMesh.new()
	var sx := 28.0
	var sy := 146.0
	var ramp := 12.0
	var ang := deg_to_rad(72.0)
	for si in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(si)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		for i in verts.size():
			var v := verts[i]
			var ax := absf(v.x)
			var w := clampf((ax - sx) / ramp, 0.0, 1.0)
			w = w * w * (3.0 - 2.0 * w)
			if w > 0.0 and v.y > 85.0:
				var sgn := 1.0 if v.x > 0.0 else -1.0
				var a := -sgn * ang * w
				var rel := Vector2(v.x - sx * sgn, v.y - sy).rotated(a)
				verts[i] = Vector3(rel.x + sx * sgn, rel.y + sy, v.z)
				if i < norms.size():
					var nn := Vector2(norms[i].x, norms[i].y).rotated(a)
					norms[i] = Vector3(nn.x, nn.y, norms[i].z)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = norms
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(si, mesh.surface_get_material(si))
	ResourceSaver.save(out, dst)
	return dst

func _enemy_scenes() -> void:
	var g := "res://assets/chars/"
	var defs := [
		# name, kind, mesh, yaw, patrol, chase, dmg, growl, step, step_pitch, voice_loop, sight
		["Guard", "guard", _apose_mesh(g + "guard/guard.obj", g + "guard/guard_apose.res"), 0.0, 1.7, 3.9, 34.0, "growl_guard", "step_3", 0.75, "", 16.0],
		["DrRick", "rick", _apose_mesh(g + "rick/rick.obj", g + "rick/rick_apose.res"), 180.0, 1.5, 4.5, 50.0, "growl_guard", "step_2", 0.85, "", 16.0],
		["Patient1", "patient", _apose_mesh(g + "patient1/patient1.obj", g + "patient1/patient1_apose.res"), 0.0, 1.2, 3.0, 20.0, "growl_patient", "", 1.0, "", 14.0],
		["Patient3", "patient", _apose_mesh(g + "patient3/patient3.obj", g + "patient3/patient3_apose.res"), 0.0, 1.2, 3.0, 20.0, "growl_patient", "", 1.0, "", 14.0],
	]
	for d in defs:
		var root := _enemy_root(d[0], d[1], d[4], d[5], d[6], d[7], d[8], d[9], d[10], d[11])
		var body := root.get_node("Body")
		var mi := MeshInstance3D.new()
		mi.mesh = load(d[2])
		mi.scale = Vector3.ONE * 0.01
		mi.rotation.y = deg_to_rad(d[3])
		add(body, mi, root, "Model")
		save_scene(root, "res://scenes/enemies/%s.tscn" % (d[0] as String).to_snake_case())
	# rigged FBX enemies: model is an instanced scene (skeleton visible in the editor)
	var rigs := [
		["Monster", "monster", g + "monster/monster.fbx", 0.5, 1.4, 4.2, 70.0, "roar_monster", "step_heavy", 1.0, "", 20.0, {
			"Soldier_V3_ID1": {"albedo": g + "monster/id_1_d.png", "normal": g + "monster/id_1_n.png"},
			"Solider_V3_ID2": {"albedo": g + "monster/id_2_d_bloody.png"},
			"Solider_V3_ID3": {"albedo": g + "monster/id_3_d_2.png", "normal": g + "monster/id_3_n_2.png"},
		}],
		["Priest", "priest", g + "priest/priest.fbx", 0.41, 1.5, 3.7, 45.0, "growl_patient", "step_1", 0.7, "priest_chant", 18.0, {
			"Priest_Face_CINE": {"albedo": g + "priest/head_d.png", "normal": g + "priest/head_n.png"},
			"Priest_body": {"albedo": g + "priest/body_d.png", "normal": g + "priest/body_n.png"},
			"Priest_leg": {"albedo": g + "priest/skirt_d.png", "normal": g + "priest/skirt_n.png"},
			"Priest_leg_2_sided": {"albedo": g + "priest/skirt_d.png", "normal": g + "priest/skirt_n.png"},
			"Priest_Eye_INST": {"albedo": g + "priest/eye_maxiris_da.png"},
		}],
	]
	for d in rigs:
		var root := _enemy_root(d[0], d[1], d[4], d[5], d[6], d[7], d[8], d[9], d[10], d[11])
		root.set("skin_map", d[12])
		var mdl := inst(d[2])
		mdl.scale = Vector3.ONE * d[3]
		mdl.rotation.y = PI
		add(root.get_node("Body"), mdl, root, "Model")
		save_scene(root, "res://scenes/enemies/%s.tscn" % (d[0] as String).to_snake_case())

func _enemy_root(nm: String, kind: String, ps: float, cs: float, dmg: float, growl: String, step: String, step_pitch: float, vloop: String, sight: float) -> CharacterBody3D:
	var root := CharacterBody3D.new()
	root.name = nm
	root.set_script(load("res://enemy.gd"))
	root.set("kind", kind)
	root.set("patrol_speed", ps)
	root.set("chase_speed", cs)
	root.set("damage", dmg)
	root.set("growl_sound", growl)
	root.set("step_sound", step)
	root.set("step_pitch", step_pitch)
	root.set("voice_loop", vloop)
	root.set("sight_range", sight)
	root.add_to_group("enemies", true)
	var cs_node := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	cs_node.shape = cap
	cs_node.position.y = 0.9
	add(root, cs_node, root, "CollisionShape3D")
	add(root, Node3D.new(), root, "Body")
	return root

func _arm_mesh(side: float, shoulder: Vector3, out_path: String) -> ArrayMesh:
	## Cuts one arm (sleeve + hand) out of the full Outlast "Miles" model and shifts it so the
	## shoulder is the origin.  side = +1 (right, +X) or -1 (left, -X).
	var src: ArrayMesh = load("res://assets/chars/miles/miles.obj")
	var out := ArrayMesh.new()
	for si in src.get_surface_count():
		var arr := src.surface_get_arrays(si)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var remap := {}
		var nv := PackedVector3Array()
		var nn := PackedVector3Array()
		var nu := PackedVector2Array()
		var ni := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			var ok := true
			for k in 3:
				var v := verts[idx[t + k]]
				if v.x * side < 22.0 or v.y < 92.0:
					ok = false
			if not ok:
				continue
			for k in 3:
				var o := idx[t + k]
				if not remap.has(o):
					remap[o] = nv.size()
					nv.append(verts[o] - shoulder)
					nn.append(norms[o])
					nu.append(uvs[o])
				ni.append(remap[o])
		if ni.size() == 0:
			continue
		var na := []
		na.resize(Mesh.ARRAY_MAX)
		na[Mesh.ARRAY_VERTEX] = nv
		na[Mesh.ARRAY_NORMAL] = nn
		na[Mesh.ARRAY_TEX_UV] = nu
		na[Mesh.ARRAY_INDEX] = ni
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, na)
		out.surface_set_material(out.get_surface_count() - 1, src.surface_get_material(si))
	ResourceSaver.save(out, out_path)
	return load(out_path)

func _arms_scene() -> void:
	var root := Node3D.new()
	root.name = "Arms"
	root.set_script(load("res://arms.gd"))
	var shader: Shader = load("res://arms.gdshader")
	var S := Vector3(24.0, 139.6, -7.6)
	for sd in ["L", "R"]:
		# the Miles rip faces +Z, so its +X arm is his LEFT arm
		var sg := -1.0 if sd == "R" else 1.0
		var mesh := _arm_mesh(sg, Vector3(S.x * sg, S.y, S.z), "res://assets/chars/miles/arm_%s.res" % sd)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 8.0
		add(root, mi, root, "ArmMesh_" + sd)
		for i in mesh.get_surface_count():
			var src_mat := mesh.surface_get_material(i)
			var sm := ShaderMaterial.new()
			sm.shader = shader
			if src_mat is StandardMaterial3D:
				sm.set_shader_parameter("albedo_tex", (src_mat as StandardMaterial3D).albedo_texture)
			mi.set_surface_override_material(i, sm)
	save_scene(root, "res://scenes/arms.tscn")

func _player_scene() -> void:
	var root := CharacterBody3D.new()
	root.name = "Player"
	root.set_script(load("res://player.gd"))
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.85
	add(root, cs, root, "CollisionShape3D")
	var head := Node3D.new()
	add(root, head, root, "Head")
	head.position.y = 1.55
	var cam := Camera3D.new()
	cam.fov = 75.0
	cam.near = 0.05
	cam.far = 90.0
	add(head, cam, root, "Camera3D")
	var fl := SpotLight3D.new()
	fl.spot_range = 24.0
	fl.spot_angle = 34.0
	fl.spot_angle_attenuation = 0.8
	fl.light_energy = 3.2
	fl.light_color = Color(1.0, 0.95, 0.82)
	fl.shadow_enabled = true
	fl.position = Vector3(0.15, -0.1, -0.2)
	add(cam, fl, root, "Flashlight")
	var vm := Node3D.new()
	add(cam, vm, root, "ViewModel")
	var cc := inst(model_path("vintage_video_camera"))
	add(vm, cc, root, "Camcorder")
	add(vm, inst("res://scenes/arms.tscn"), root, "Arms")
	var bb := Util.aabb_of(cc)
	var s := 0.22 / maxf(bb.size.x, maxf(bb.size.y, bb.size.z))
	cc.scale = Vector3.ONE * s
	cc.position = Vector3(0.2, -0.17, -0.42) - bb.get_center() * s
	cc.rotation_degrees = Vector3(0, -90, 0)
	save_scene(root, "res://scenes/player.tscn")

func _hud_scene() -> void:
	var root := CanvasLayer.new()
	root.name = "HUD"
	root.set_script(load("res://hud.gd"))
	save_scene(root, "res://scenes/hud.tscn")

# ------------------------------------------------------------ level
func cell_pos(c: int, r: int) -> Vector3:
	return Vector3((c + 0.5) * CELL, 0.0, (r + 0.5) * CELL)

func _level_scene() -> void:
	var lv := Node3D.new()
	lv.name = "Level"
	var nav := NavigationRegion3D.new()
	add(lv, nav, lv, "Nav")
	var walls := add(nav, Node3D.new(), lv, "Walls")
	var tiles := add(nav, Node3D.new(), lv, "FloorTiles")
	var ceil_n := add(nav, Node3D.new(), lv, "CeilingTiles")
	var frames := add(nav, Node3D.new(), lv, "DoorFrames")
	var props := add(nav, Node3D.new(), lv, "Props")
	var lamps := add(lv, Node3D.new(), lv, "Lamps")
	var items := add(lv, Node3D.new(), lv, "Items")
	var enemies := add(lv, Node3D.new(), lv, "Enemies")
	var markers := add(lv, Node3D.new(), lv, "FloorMarkers")

	var h := rows.size()
	var w := rows[0].length()
	# floor collider
	var fb := StaticBody3D.new()
	add(nav, fb, lv, "FloorBody")
	var fcs := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(w * CELL, 1.0, h * CELL)
	fcs.shape = fbox
	fcs.position = Vector3(w * CELL * 0.5, -0.5, h * CELL * 0.5)
	add(fb, fcs, lv, "CollisionShape3D")

	var wall_mesh := BoxMesh.new()
	wall_mesh.size = Vector3(CELL, WALL_H, CELL)
	wall_mesh.material = mats["wall"]
	var wall_shape := BoxShape3D.new()
	wall_shape.size = Vector3(CELL, WALL_H, CELL)
	var tile_mesh := PlaneMesh.new()
	tile_mesh.size = Vector2(CELL, CELL)
	tile_mesh.material = mats["floor"]
	var ceil_mesh := PlaneMesh.new()
	ceil_mesh.size = Vector2(CELL, CELL)
	ceil_mesh.material = mats["ceiling"]

	var counters := {}
	for r in h:
		for c in w:
			var ch := rows[r][c]
			var p := cell_pos(c, r)
			var tag := "r%02d_c%02d" % [r, c]
			if ch == "#":
				var sb := StaticBody3D.new()
				add(walls, sb, lv, "Wall_" + tag)
				sb.position = p + Vector3(0, WALL_H * 0.5, 0)
				var mi := MeshInstance3D.new()
				mi.mesh = wall_mesh
				add(sb, mi, lv, "Mesh")
				var cs := CollisionShape3D.new()
				cs.shape = wall_shape
				add(sb, cs, lv, "CollisionShape3D")
				continue
			var f := MeshInstance3D.new()
			f.mesh = tile_mesh
			add(tiles, f, lv, "Floor_" + tag)
			f.position = p
			f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var cl := MeshInstance3D.new()
			cl.mesh = ceil_mesh
			add(ceil_n, cl, lv, "Ceiling_" + tag)
			cl.position = p + Vector3(0, WALL_H, 0)
			cl.rotation.x = PI
			cl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if ch != "E":
				var mk := Marker3D.new()
				add(markers, mk, lv, "Patrol_" + tag)
				mk.position = p
			match ch:
				"S":
					var ps := Marker3D.new()
					add(lv, ps, lv, "PlayerStart")
					ps.position = p
				"D":
					_door_frame(frames, lv, rows, r, c, p)
				"K":
					var n := inst("res://scenes/items/document.tscn")
					add(items, n, lv, "Document_" + tag)
					n.position = p
				"B":
					var n := inst("res://scenes/items/battery.tscn")
					add(items, n, lv, "Battery_" + tag)
					n.position = p + Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(-0.6, 0.6))
				"M":
					var n := inst("res://scenes/items/medkit.tscn")
					add(items, n, lv, "Medkit_" + tag)
					n.position = p + Vector3(0.3, 0, -0.3)
				"N", "Y":
					var n := inst("res://scenes/enemies/monster.tscn" if ch == "N" else "res://scenes/enemies/priest.tscn")
					add(enemies, n, lv, n.name + "_" + tag)
					n.position = p + Vector3(0, 0.05, 0)
					n.set("dormant", true)
					n.rotation.y = PI * (0.0 if ch == "N" else 0.5)
				"G", "R", "P":
					var path := ""
					if ch == "G":
						path = "res://scenes/enemies/guard.tscn"
					elif ch == "R":
						path = "res://scenes/enemies/dr_rick.tscn"
					else:
						counters["P"] = counters.get("P", 0) + 1
						path = "res://scenes/enemies/patient_1.tscn" if counters["P"] == 1 else "res://scenes/enemies/patient_3.tscn"
					var n := inst(path)
					add(enemies, n, lv, n.name + "_" + tag)
					n.position = p + Vector3(0, 0.05, 0)
				"E":
					_exit(lv, nav, p)
				_:
					if PROPS.has(ch):
						var pr: Array = PROPS[ch]
						var n := inst("res://scenes/props/%s.tscn" % (pr[0] as String).to_snake_case())
						add(props, n, lv, "%s_%s" % [pr[0], tag])
						n.position = p + Vector3(rng.randf_range(-0.7, 0.7), 0, rng.randf_range(-0.7, 0.7))
						n.rotation.y = rng.randf() * TAU
	for l in LIGHTS:
		var n := inst("res://scenes/props/ceiling_lamp.tscn")
		add(lamps, n, lv, "Lamp_c%02d_r%02d" % [l[0], l[1]])
		n.position = cell_pos(l[0], l[1]) + Vector3(0, WALL_H, 0)
		if l[2]:
			n.set("flicker", true)
	save_scene(lv, "res://scenes/level.tscn")

func _door_frame(parent: Node, owner_node: Node, rws: Array[String], r: int, c: int, p: Vector3) -> void:
	var horizontal := rws[r][c - 1] == "#" and rws[r][c + 1] == "#"
	var sb := StaticBody3D.new()
	add(parent, sb, owner_node, "DoorFrame_r%02d_c%02d" % [r, c])
	sb.position = p + Vector3(0, WALL_H - 0.4, 0)
	var bm := BoxMesh.new()
	bm.size = Vector3(CELL, 0.8, 0.5) if horizontal else Vector3(0.5, 0.8, CELL)
	bm.material = mats["rusty_metal"]
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	add(sb, mi, owner_node, "Mesh")

func _exit(lv: Node, nav: Node, p: Vector3) -> void:
	var door := StaticBody3D.new()
	add(nav, door, lv, "ExitDoor")
	door.position = p + Vector3(-1.2, WALL_H * 0.5, 0)
	var bm := BoxMesh.new()
	bm.size = Vector3(1.0, WALL_H, CELL)
	bm.material = mats["rusty_metal"]
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	add(door, mi, lv, "Mesh")
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = bm.size
	cs.shape = bs
	add(door, cs, lv, "CollisionShape3D")
	var lt := OmniLight3D.new()
	lt.light_color = Color(1.0, 0.15, 0.1)
	lt.light_energy = 1.4
	lt.omni_range = 7.0
	add(lv, lt, lv, "ExitLight")
	lt.position = p + Vector3(-2.2, 2.4, 0)
	var sg := Label3D.new()
	sg.text = "EXIT"
	sg.font_size = 96
	sg.pixel_size = 0.006
	sg.modulate = Color(1, 0.2, 0.15)
	add(lv, sg, lv, "ExitSign")
	sg.position = p + Vector3(-1.55, 2.5, 0)
	sg.rotation.y = -PI * 0.5

## 3D content lives in a SubViewport so its resolution can be lowered on weak phones
## (Compatibility renderer has no built-in 3D resolution scale). HUD stays full-res outside it.
func _world_view(root: Node) -> SubViewport:
	var cont := SubViewportContainer.new()
	add(root, cont, root, "View")
	cont.stretch = true
	cont.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cont.set_anchors_preset(Control.PRESET_FULL_RECT)
	var vp := SubViewport.new()
	add(cont, vp, root, "World")
	vp.audio_listener_enable_3d = true
	vp.gui_disable_input = true
	vp.handle_input_locally = false
	vp.add_to_group("world3d", true)
	return vp

func _main_scene() -> void:
	var root := Node3D.new()
	root.name = "Main"
	root.set_script(load("res://main.gd"))
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.5, 0.6)
	env.ambient_light_energy = 0.16
	env.fog_enabled = true
	env.fog_light_color = Color(0.025, 0.03, 0.03)
	env.fog_density = 0.035
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	var world := _world_view(root)
	add(world, we, root, "WorldEnvironment")
	add(world, inst("res://scenes/level.tscn"), root, "Level")
	var pl := inst("res://scenes/player.tscn")
	add(world, pl, root, "Player")
	pl.position = cell_pos(1, 1) + Vector3(0, 0.05, 0)
	pl.rotation.y = PI
	add(root, inst_node("res://scenes/hud.tscn"), root, "HUD")
	var pm := CanvasLayer.new()
	pm.set_script(load("res://pause_menu.gd"))
	add(root, pm, root, "PauseMenu")
	save_scene(root, "res://main.tscn")
