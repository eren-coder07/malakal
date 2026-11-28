extends Node
## Builds the outdoor scenes: house, estate (gate, fence, trees, statues), car, highway chapter,
## main menu and story screen.  Run AFTER build_scenes.gd:
##   godot --headless --path . res://tools/build_world_runner.tscn

var rng := RandomNumberGenerator.new()
var mats := {}

const ROAD_PTS := [
	Vector3(0, 0, 0), Vector3(0, 0, -80), Vector3(14, 0, -160), Vector3(52, 0, -230),
	Vector3(100, 0, -290), Vector3(112, 0, -370), Vector3(86, 0, -440), Vector3(48, 0, -490),
	Vector3(40, 0, -545), Vector3(40, 0, -612),
]
const ESTATE_POS := Vector3(40, 0, -712)

func _ready() -> void:
	rng.seed = 2024
	for d in ["scenes/world", "materials"]:
		DirAccess.make_dir_recursive_absolute("res://" + d)
	_materials()
	_tree_scenes()
	_house_scene()
	_estate_scene()
	_car_scene()
	_outdoor_scene()
	_menu_scene()
	_story_scene()
	print("WORLD BUILT")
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
	if ps.pack(root) != OK:
		push_error("pack failed " + path)
	ResourceSaver.save(ps, path)
	root.free()
	print("saved ", path)

func inst(path: String) -> Node3D:
	return (load(path) as PackedScene).instantiate() as Node3D

func model(m: String) -> Node3D:
	return inst("res://assets/models/%s/%s.gltf" % [m, m])

func tex_mat(nm: String, tex: String, uv: float, tri := true, tint := Color.WHITE) -> void:
	var m := StandardMaterial3D.new()
	var base := "res://assets/tex/%s/%s_" % [tex, tex]
	m.albedo_texture = load(base + "Diffuse.jpg")
	m.normal_enabled = true
	m.normal_texture = load(base + "nor_gl.jpg")
	m.roughness_texture = load(base + "Rough.jpg")
	m.albedo_color = tint
	m.uv1_triplanar = tri
	m.uv1_world_triplanar = tri
	m.uv1_scale = Vector3(uv, uv, uv if tri else 1.0)
	_save_mat(nm, m)

func flat_mat(nm: String, col: Color, rough := 0.8, emit := Color.BLACK, emit_e := 0.0) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = emit_e
	_save_mat(nm, m)

func _save_mat(nm: String, m: StandardMaterial3D) -> void:
	var path := "res://materials/%s.tres" % nm
	ResourceSaver.save(m, path)
	mats[nm] = load(path)

func _materials() -> void:
	tex_mat("ground", "forest_floor", 0.12, true, Color(0.55, 0.58, 0.55))
	tex_mat("asphalt", "worn_asphalt", 0.22, true, Color(0.75, 0.75, 0.78))
	tex_mat("brick", "dark_brick_wall", 0.22, true, Color(0.8, 0.75, 0.75))
	tex_mat("roof", "roof_tiles_14", 0.25, true, Color(0.55, 0.55, 0.6))
	tex_mat("gravel", "gravel_floor", 0.3, true, Color(0.7, 0.68, 0.62))
	tex_mat("wood", "raw_plank_wall", 0.4, true, Color(0.5, 0.42, 0.36))
	tex_mat("stone", "rock_wall_02", 0.3, true, Color(0.7, 0.72, 0.72))
	tex_mat("metal_dark", "rusty_metal_02", 0.6, true, Color(0.42, 0.42, 0.44))
	flat_mat("line_yellow", Color(0.85, 0.7, 0.1), 0.6, Color(0.9, 0.7, 0.1), 0.25)
	flat_mat("line_white", Color(0.85, 0.85, 0.85), 0.6, Color(0.9, 0.9, 0.9), 0.2)
	flat_mat("window_on", Color(0.9, 0.6, 0.2), 0.3, Color(1.0, 0.65, 0.2), 1.4)
	flat_mat("window_off", Color(0.03, 0.04, 0.06), 0.2)
	flat_mat("trim_dark", Color(0.06, 0.05, 0.05), 0.9)
	flat_mat("vinyl", Color(0.05, 0.05, 0.055), 0.75)
	flat_mat("gauge_glow", Color(0.35, 0.22, 0.08), 0.5, Color(1.0, 0.6, 0.2), 0.35)
	flat_mat("needle_red", Color(0.9, 0.1, 0.05), 0.5, Color(1.0, 0.15, 0.05), 1.2)
	flat_mat("mirror", Color(0.08, 0.09, 0.1), 0.1)
	var rain := StandardMaterial3D.new()
	rain.albedo_color = Color(0.75, 0.8, 0.9, 0.3)
	rain.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rain.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_save_mat("rain", rain)

func fit(n: Node3D, size_axis: int, target: float) -> AABB:
	## scales node uniformly so its AABB extent along an axis (0=x,1=y,2=z) equals `target`
	var bb := Util.aabb_of(n)
	var s := target / bb.size[size_axis]
	n.scale = Vector3.ONE * s
	return AABB(bb.position * s, bb.size * s)

func limit_range(n: Node, far: float) -> void:
	for mi in Util._meshes(n):
		(mi as MeshInstance3D).visibility_range_end = far
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func box(parent: Node, owner_node: Node, nm: String, size: Vector3, pos: Vector3, mat: Material, collide := false) -> Node3D:
	var holder: Node3D
	if collide:
		holder = StaticBody3D.new()
	else:
		holder = Node3D.new()
	add(parent, holder, owner_node, nm)
	holder.position = pos
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	add(holder, mi, owner_node, "Mesh")
	if collide:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		add(holder, cs, owner_node, "CollisionShape3D")
	return holder

func glow_light(parent: Node, owner_node: Node, nm: String, pos: Vector3, col: Color, energy: float, rng_m: float, flicker := false) -> Node3D:
	var root := Node3D.new()
	root.set_script(load("res://lamp.gd"))
	root.set("flicker", flicker)
	root.set("base_energy", energy)
	add(parent, root, owner_node, nm)
	root.position = pos
	var lt := OmniLight3D.new()
	lt.light_color = col
	lt.light_energy = energy
	lt.omni_range = rng_m
	add(root, lt, owner_node, "Light")
	return root

# ------------------------------------------------------------ prefabs
func _tree_scenes() -> void:
	for tn in [["TreeA", "dead_quiver_trunk"], ["TreeB", "quiver_tree_01"], ["Log", "dead_tree_trunk_02"], ["Stump", "tree_stump_01"]]:
		var root := StaticBody3D.new()
		root.name = tn[0]
		var mdl := model(tn[1])
		add(root, mdl, root, "Model")
		limit_range(mdl, 130.0)
		var bb := Util.aabb_of(mdl)
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = maxf(0.25, minf(bb.size.x, bb.size.z) * 0.22)
		cyl.height = bb.size.y
		cs.shape = cyl
		cs.position = Vector3(bb.get_center().x, bb.get_center().y, bb.get_center().z)
		add(root, cs, root, "Collision")
		save_scene(root, "res://scenes/world/%s.tscn" % (tn[0] as String).to_snake_case())

func _tscale(kind: String) -> float:
	match kind:
		"tree_a": return rng.randf_range(2.2, 3.8)
		"tree_b": return rng.randf_range(1.7, 2.8)
	return rng.randf_range(1.0, 1.7)

func _house_scene() -> void:
	var root := Node3D.new()
	root.name = "House"
	var W := 26.0
	var D := 14.0
	var H := 10.0
	# main body (collides)
	box(root, root, "Walls", Vector3(W, H, D), Vector3(0, H * 0.5, 0), mats["brick"], true)
	# roof: prism with the ridge running along X
	var roof := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(D + 2.0, 5.5, W + 2.0)
	pm.material = mats["roof"]
	roof.mesh = pm
	add(root, roof, root, "Roof")
	roof.position = Vector3(0, H + 2.75, 0)
	roof.rotation.y = PI * 0.5
	# tower with balcony (front-left)
	box(root, root, "Tower", Vector3(6, 17, 6), Vector3(-10, 8.5, 4), mats["brick"], true)
	var tr := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 5.0
	cone.height = 5.5
	cone.radial_segments = 4
	cone.rings = 1
	cone.material = mats["roof"]
	tr.mesh = cone
	add(root, tr, root, "TowerRoof")
	tr.position = Vector3(-10, 17 + 2.75, 4)
	tr.rotation.y = PI * 0.25
	box(root, root, "Balcony", Vector3(5.0, 0.3, 2.2), Vector3(-10, 11.2, 8.0), mats["trim_dark"], true)
	box(root, root, "BalconyRail", Vector3(5.0, 1.0, 0.1), Vector3(-10, 11.85, 9.0), mats["trim_dark"])
	box(root, root, "TowerWindow", Vector3(1.6, 2.6, 0.1), Vector3(-10, 12.6, 7.05), mats["window_on"])
	# chimney
	box(root, root, "Chimney", Vector3(2.0, 6.0, 2.0), Vector3(8.0, H + 4.0, -3.0), mats["brick"])
	# porch (flush with the ground so the player can just walk up to the door)
	box(root, root, "PorchFloor", Vector3(8.0, 0.08, 4.0), Vector3(0, 0.04, 9.0), mats["stone"])
	box(root, root, "PorchRoof", Vector3(8.8, 0.3, 4.6), Vector3(0, 4.9, 9.2), mats["trim_dark"])
	for sx in [-3.7, 3.7]:
		var col := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.24
		cm.bottom_radius = 0.28
		cm.height = 4.8
		cm.material = mats["stone"]
		col.mesh = cm
		add(root, col, root, "Column%d" % int(sx))
		col.position = Vector3(sx, 2.4, 10.9)
	# front door (real model) + frame
	var door := model("large_castle_door")
	add(root, door, root, "FrontDoor")
	var bb := fit(door, 1, 3.8)
	door.position = Vector3(0, -bb.position.y, 7.12 - (bb.position.z + bb.size.z * 0.5))
	box(root, root, "DoorFrameL", Vector3(0.35, 4.2, 0.4), Vector3(-1.9, 2.1, 7.1), mats["stone"])
	box(root, root, "DoorFrameR", Vector3(0.35, 4.2, 0.4), Vector3(1.9, 2.1, 7.1), mats["stone"])
	box(root, root, "DoorFrameTop", Vector3(4.15, 0.4, 0.4), Vector3(0, 4.2, 7.1), mats["stone"])
	# windows: front wall
	var wi := 0
	for row in [[3.4, [-10.0, -6.0, 6.0, 10.0]], [7.6, [-10.0, -6.0, -2.0, 2.0, 6.0, 10.0]]]:
		for x in row[1]:
			if row[0] > 7.0 and x == -10.0:
				continue   # tower there
			var on := (wi % 3 == 1)
			wi += 1
			box(root, root, "WinFrame_%d" % wi, Vector3(1.9, 2.7, 0.18), Vector3(x, row[0], 7.04), mats["trim_dark"])
			box(root, root, "WinGlass_%d" % wi, Vector3(1.5, 2.3, 0.05), Vector3(x, row[0], 7.14), mats["window_on"] if on else mats["window_off"])
	# oil lamp by the door
	var oil := model("vintage_oil_lamp")
	add(root, oil, root, "OilLamp")
	var obb := fit(oil, 1, 0.45)
	oil.position = Vector3(2.6, 1.0 - obb.position.y, 8.9)
	box(root, root, "LampTable", Vector3(0.6, 1.0, 0.6), Vector3(2.6, 0.5, 8.9), mats["wood"])
	glow_light(root, root, "PorchLight", Vector3(2.6, 1.6, 9.2), Color(1.0, 0.7, 0.35), 1.8, 14.0, true)
	glow_light(root, root, "WindowLight", Vector3(-5.5, 3.4, 9.0), Color(1.0, 0.6, 0.25), 1.2, 12.0, true)
	var ds := Marker3D.new()
	add(root, ds, root, "DoorSpot")
	ds.position = Vector3(0, 0, 9.6)
	# the Priest watching from the balcony (revealed by outdoor.gd)
	var pr := inst("res://scenes/enemies/priest.tscn")
	add(root, pr, root, "PriestWindow")
	pr.position = Vector3(-10, 11.35, 8.0)
	pr.rotation.y = PI
	pr.set("dormant", true)
	pr.visible = false
	save_scene(root, "res://scenes/world/house.tscn")

func _estate_scene() -> void:
	var root := Node3D.new()
	root.name = "Estate"
	var house := inst("res://scenes/world/house.tscn")
	add(root, house, root, "House")
	# ground tiles (3 x 4 of 80 m) and a collider
	var gnd := add(root, Node3D.new(), root, "Ground")
	var tile := PlaneMesh.new()
	tile.size = Vector2(80, 80)
	tile.material = mats["ground"]
	for ix in range(-1, 2):
		for iz in range(-1, 3):
			var mi := MeshInstance3D.new()
			mi.mesh = tile
			add(gnd, mi, root, "Tile_%d_%d" % [ix, iz])
			mi.position = Vector3(ix * 80.0, 0, iz * 80.0 + 30.0)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var gb := StaticBody3D.new()
	add(root, gb, root, "GroundBody")
	var gcs := CollisionShape3D.new()
	var gbs := BoxShape3D.new()
	gbs.size = Vector3(240, 1, 320)
	gcs.shape = gbs
	gcs.position = Vector3(0, -0.5, 70)
	add(gb, gcs, root, "CollisionShape3D")
	# gravel drive from porch to the road
	var drive := MeshInstance3D.new()
	var dm := PlaneMesh.new()
	dm.size = Vector2(6.5, 100)
	dm.material = mats["gravel"]
	drive.mesh = dm
	add(root, drive, root, "Drive")
	drive.position = Vector3(0, 0.03, 61)
	drive.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# fence line + gate (z = +72)
	var fence := add(root, Node3D.new(), root, "Fence")
	var fm := model("modular_chainlink_fence")
	var fbb := Util.aabb_of(fm)
	var seg_w := maxf(fbb.size.x, fbb.size.z)
	fm.free()
	var segs := int(ceil(52.0 / seg_w))
	for side in [-1.0, 1.0]:
		for i in segs:
			var f := model("modular_chainlink_fence")
			add(fence, f, root, "Fence_%s_%d" % ["L" if side < 0 else "R", i])
			var s := 3.2 / seg_w
			f.scale = Vector3.ONE * s
			f.position = Vector3(side * (6.2 + (i + 0.5) * seg_w * s), 0, 72)
			if fbb.size.z > fbb.size.x:
				f.rotation.y = PI * 0.5
			limit_range(f, 150.0)
		var cs := StaticBody3D.new()
		add(fence, cs, root, "FenceBody_" + ("L" if side < 0 else "R"))
		cs.position = Vector3(side * (6.2 + segs * seg_w * 3.2 / seg_w * 0.5), 1.0, 72)
		var shp := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(segs * 3.2, 2.0, 0.3)
		shp.shape = bs
		add(cs, shp, root, "CollisionShape3D")
	for sx in [-5.6, 5.6]:
		box(root, root, "GatePillar_%d" % int(sx), Vector3(1.3, 4.2, 1.3), Vector3(sx, 2.1, 72), mats["stone"], true)
		glow_light(root, root, "GateLantern_%d" % int(sx), Vector3(sx, 4.6, 72.6), Color(1.0, 0.65, 0.3), 0.9, 9.0, true)
	for side in [-1.0, 1.0]:
		var g := model("large_iron_gate")
		add(root, g, root, "GateLeaf_" + ("L" if side < 0 else "R"))
		var gbb := Util.aabb_of(g)
		var wax := 0 if gbb.size.x >= gbb.size.z else 2
		var s := 4.9 / gbb.size[wax]
		g.scale = Vector3.ONE * s
		var hinge := Vector3(side * 4.95, -gbb.position.y * s, 72)
		g.position = hinge - Vector3(gbb.position.x * s if wax == 0 else 0, 0, 0)
		if wax == 2:
			g.rotation.y = PI * 0.5
		if side < 0:
			# the left leaf hangs open (swung into the yard)
			g.position = hinge + Vector3(0.2, -gbb.position.y * s, -0.3)
			g.rotation.y += deg_to_rad(-78.0)
		limit_range(g, 150.0)
		if side > 0:
			var gbody := StaticBody3D.new()
			add(root, gbody, root, "GateBody_R")
			gbody.position = Vector3(2.5, 1.2, 72)
			var shp := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(4.6, 2.4, 0.3)
			shp.shape = bs
			add(gbody, shp, root, "CollisionShape3D")
	# statues flanking the drive
	for sx in [-7.5, 7.5]:
		var st := model("gothic_statue")
		add(root, st, root, "Statue_%d" % int(sx))
		var sbb := fit(st, 1, 2.8)
		st.position = Vector3(sx, -sbb.position.y, 38)
		st.rotation.y = PI if sx < 0 else PI + 0.4
		box(root, root, "StatueBase_%d" % int(sx), Vector3(1.4, 0.5, 1.4), Vector3(sx, 0.25, 38), mats["stone"], true)
		st.position.y += 0.5
	# drive lamps
	for z in [48.0, 62.0, 88.0]:
		for sx in [-3.8, 3.8]:
			var lamp := model("street_lamp_02")
			add(root, lamp, root, "DriveLamp_%d_%d" % [int(z), int(sx)])
			var lbb := fit(lamp, 1, 3.0)
			lamp.position = Vector3(sx, -lbb.position.y, z)
			limit_range(lamp, 140.0)
	for z in [62.0, 88.0]:
		glow_light(root, root, "DriveLight_%d" % int(z), Vector3(0, 4.0, z), Color(1.0, 0.8, 0.5), 1.1, 16.0, z == 88.0)
	# dead trees + stumps around the grounds
	var trees := add(root, Node3D.new(), root, "Trees")
	var n := 0
	while n < 46:
		var p := Vector3(rng.randf_range(-70, 70), 0, rng.randf_range(-70, 68))
		if absf(p.x) < 7.5 and p.z > -2.0:
			continue
		if absf(p.x) < 18.0 and absf(p.z) < 14.0:
			continue
		var kinds := ["tree_a", "tree_b", "tree_a", "tree_a", "log", "stump"]
		var k: String = kinds[rng.randi() % 6]
		var t := inst("res://scenes/world/%s.tscn" % k)
		add(trees, t, root, "Tree_%d" % n)
		t.position = p
		t.rotation.y = rng.randf() * TAU
		t.scale = Vector3.ONE * _tscale(k)
		n += 1
	save_scene(root, "res://scenes/world/estate.tscn")

func _car_scene() -> void:
	var root := Node3D.new()
	root.name = "Car"
	root.set_script(load("res://car.gd"))
	var seat := Node3D.new()
	add(root, seat, root, "Seat")
	seat.position = Vector3(-0.38, 1.22, 0.10)
	var cam := Camera3D.new()
	cam.fov = 75.0
	cam.near = 0.05
	cam.far = 120.0
	add(seat, cam, root, "Camera3D")
	var dash := Node3D.new()
	add(root, dash, root, "Dash")
	box(dash, root, "DashBody", Vector3(1.7, 0.26, 0.55), Vector3(0, 0.80, -0.72), mats["vinyl"])
	box(dash, root, "Binnacle", Vector3(0.36, 0.14, 0.14), Vector3(-0.38, 0.97, -0.62), mats["vinyl"])
	var gauge := MeshInstance3D.new()
	var gq := QuadMesh.new()
	gq.size = Vector2(0.15, 0.15)
	gq.material = mats["gauge_glow"]
	gauge.mesh = gq
	add(dash, gauge, root, "Gauge")
	gauge.position = Vector3(-0.38, 0.97, -0.545)
	var gl := Label3D.new()
	gl.text = "0      40      80"
	gl.font_size = 22
	gl.pixel_size = 0.0016
	gl.modulate = Color(1.0, 0.8, 0.5)
	add(dash, gl, root, "GaugeText")
	gl.position = Vector3(-0.38, 0.915, -0.542)
	var needle := Node3D.new()
	add(dash, needle, root, "Needle")
	needle.position = Vector3(-0.38, 0.97, -0.538)
	var nm := MeshInstance3D.new()
	var nbm := BoxMesh.new()
	nbm.size = Vector3(0.004, 0.06, 0.002)
	nbm.material = mats["needle_red"]
	nm.mesh = nbm
	add(needle, nm, root, "Mesh")
	nm.position = Vector3(0, 0.03, 0)
	# steering wheel
	var wheel := Node3D.new()
	add(dash, wheel, root, "Wheel")
	wheel.position = Vector3(-0.38, 0.80, -0.27)
	wheel.rotation.x = deg_to_rad(52.0)
	var spin := Node3D.new()
	add(wheel, spin, root, "Spin")
	var rim := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.172
	tm.outer_radius = 0.205
	tm.material = mats["vinyl"]
	rim.mesh = tm
	add(spin, rim, root, "Rim")
	var hub := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.045
	hm.bottom_radius = 0.05
	hm.height = 0.05
	hm.material = mats["vinyl"]
	hub.mesh = hm
	add(spin, hub, root, "Hub")
	for a in [90.0, 210.0, 330.0]:
		var sp := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(0.015, 0.012, 0.19)
		sb.material = mats["vinyl"]
		sp.mesh = sb
		add(spin, sp, root, "Spoke_%d" % int(a))
		sp.position = Vector3(cos(deg_to_rad(a)) * 0.095, 0, sin(deg_to_rad(a)) * 0.095)
		sp.rotation.y = -deg_to_rad(a) + PI * 0.5
	var gl_m := Marker3D.new()
	add(spin, gl_m, root, "GripL")
	gl_m.position = Vector3(-0.145, 0.0, -0.125)
	var gr_m := Marker3D.new()
	add(spin, gr_m, root, "GripR")
	gr_m.position = Vector3(0.145, 0.0, -0.125)
	# hood, pillars, roof, mirrors, door panels
	box(root, root, "Hood", Vector3(1.75, 0.10, 1.3), Vector3(0, 0.80, -1.62), mats["metal_dark"])
	box(root, root, "Cowl", Vector3(1.75, 0.22, 0.08), Vector3(0, 0.92, -0.98), mats["vinyl"])
	for sx in [-0.86, 0.86]:
		var pil := box(root, root, "APillar_%d" % int(sx * 10), Vector3(0.09, 0.85, 0.12), Vector3(sx, 1.38, -0.98), mats["vinyl"])
		pil.rotation.z = deg_to_rad(-9.0 * signf(sx))
		box(root, root, "DoorPanel_%d" % int(sx * 10), Vector3(0.07, 0.55, 1.5), Vector3(sx * 1.04, 0.92, -0.1), mats["vinyl"])
		box(root, root, "SideMirror_%d" % int(sx * 10), Vector3(0.05, 0.14, 0.2), Vector3(sx * 1.2, 1.12, -0.95), mats["vinyl"])
	box(root, root, "Roof", Vector3(1.8, 0.07, 1.7), Vector3(0, 1.78, -0.05), mats["vinyl"])
	box(root, root, "WindshieldTop", Vector3(1.8, 0.1, 0.1), Vector3(0, 1.75, -0.98), mats["vinyl"])
	box(root, root, "RearMirror", Vector3(0.26, 0.07, 0.03), Vector3(0.0, 1.55, -0.9), mats["mirror"])
	# headlights + dash glow
	for sx in [-1.0, 1.0]:
		var sl := SpotLight3D.new()
		sl.spot_range = 85.0
		sl.spot_angle = 32.0
		sl.spot_angle_attenuation = 0.7
		sl.light_energy = 7.0
		sl.light_color = Color(1.0, 0.94, 0.8)
		add(root, sl, root, "HeadlightL" if sx < 0 else "HeadlightR")
		sl.position = Vector3(sx * 0.62, 0.78, -2.35)
		sl.rotation.x = deg_to_rad(-3.0)
	var dl := OmniLight3D.new()
	dl.light_color = Color(1.0, 0.7, 0.4)
	dl.light_energy = 0.12
	dl.omni_range = 1.2
	add(root, dl, root, "DashLight")
	dl.position = Vector3(-0.38, 1.1, -0.35)
	# hands on the wheel
	var arms := inst("res://scenes/arms.tscn")
	add(root, arms, root, "Arms")
	arms.set("shoulder_l", Vector3(-0.62, 1.02, 0.02))
	arms.set("shoulder_r", Vector3(-0.14, 1.02, 0.02))
	save_scene(root, "res://scenes/car.tscn")

func _env(ambient_e: float, fog_d: float, ambient_col: Color) -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.015, 0.02, 0.05)
	sm.sky_horizon_color = Color(0.05, 0.06, 0.09)
	sm.ground_bottom_color = Color(0.02, 0.025, 0.03)
	sm.ground_horizon_color = Color(0.05, 0.06, 0.09)
	sm.sky_energy_multiplier = 0.8
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = ambient_col
	env.ambient_light_energy = ambient_e
	env.fog_enabled = true
	env.fog_light_color = Color(0.045, 0.055, 0.075)
	env.fog_density = fog_d
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	return env

func _rain_node(extent: float) -> CPUParticles3D:
	var r := CPUParticles3D.new()
	r.amount = 900
	r.lifetime = 0.7
	r.local_coords = false
	r.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	r.emission_box_extents = Vector3(extent, 0.2, extent)
	r.direction = Vector3(0, -1, 0)
	r.spread = 2.0
	r.gravity = Vector3(0, -22, 0)
	r.initial_velocity_min = 10.0
	r.initial_velocity_max = 14.0
	var bm := BoxMesh.new()
	bm.size = Vector3(0.012, 0.5, 0.012)
	bm.material = mats["rain"]
	r.mesh = bm
	r.visibility_aabb = AABB(Vector3(-40, -40, -40), Vector3(80, 80, 80))
	return r

func _outdoor_scene() -> void:
	var root := Node3D.new()
	root.name = "Outdoor"
	root.set_script(load("res://outdoor.gd"))
	var we := WorldEnvironment.new()
	we.environment = _env(0.8, 0.014, Color(0.2, 0.25, 0.4))
	add(root, we, root, "WorldEnvironment")
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.55, 0.65, 1.0)
	moon.light_energy = 0.45
	moon.rotation_degrees = Vector3(-48, 28, 0)
	add(root, moon, root, "Moon")
	# terrain: 80 m tiles around the whole route + collider (kept 5 cm under the estate ground)
	var ter := add(root, Node3D.new(), root, "Terrain")
	var tile := PlaneMesh.new()
	tile.size = Vector2(80, 80)
	tile.material = mats["ground"]
	for ix in range(-2, 4):
		for iz in range(-9, 2):
			var mi := MeshInstance3D.new()
			mi.mesh = tile
			add(ter, mi, root, "Tile_%d_%d" % [ix, iz])
			mi.position = Vector3(ix * 80.0 + 40.0, -0.05, iz * 80.0 + 40.0)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tb := StaticBody3D.new()
	add(ter, tb, root, "TerrainBody")
	var tcs := CollisionShape3D.new()
	var tbs := BoxShape3D.new()
	tbs.size = Vector3(480, 1, 760)
	tcs.shape = tbs
	tcs.position = Vector3(80, -0.55, -340)
	add(tb, tcs, root, "CollisionShape3D")
	# road
	var road := Path3D.new()
	var curve := Curve3D.new()
	for i in ROAD_PTS.size():
		var prev: Vector3 = ROAD_PTS[maxi(i - 1, 0)]
		var nxt: Vector3 = ROAD_PTS[mini(i + 1, ROAD_PTS.size() - 1)]
		var h := (nxt - prev) / 6.0
		curve.add_point(ROAD_PTS[i], -h, h)
	curve.bake_interval = 4.0
	road.curve = curve
	add(root, road, root, "Road")
	var pts := curve.get_baked_points()
	var segs := add(road, Node3D.new(), root, "Segments")
	var rm := MeshInstance3D.new()
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var d := b - a
		var len := d.length()
		var yaw := atan2(d.x, d.z)
		var mid := (a + b) * 0.5
		var seg := Node3D.new()
		add(segs, seg, root, "Seg_%03d" % i)
		seg.position = mid
		seg.rotation.y = yaw
		var m1 := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(8.2, 0.12, len + 0.45)
		bm.material = mats["asphalt"]
		m1.mesh = bm
		add(seg, m1, root, "Asphalt")
		m1.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for sx in [-3.85, 3.85]:
			var el := MeshInstance3D.new()
			var em := BoxMesh.new()
			em.size = Vector3(0.14, 0.02, len + 0.1)
			em.material = mats["line_white"]
			el.mesh = em
			add(seg, el, root, "EdgeLine_%s" % ("L" if sx < 0 else "R"))
			el.position = Vector3(sx, 0.07, 0)
			el.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if i % 2 == 0:
			var cl := MeshInstance3D.new()
			var cm := BoxMesh.new()
			cm.size = Vector3(0.16, 0.02, len * 0.8)
			cm.material = mats["line_yellow"]
			cl.mesh = cm
			add(seg, cl, root, "CenterLine")
			cl.position = Vector3(0, 0.07, 0)
			cl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# roadside: trees, lamps, barriers, signs
	var side := add(root, Node3D.new(), root, "Roadside")
	var n := 0
	for i in range(2, pts.size() - 3, 3):
		var a := pts[i]
		var tg := (pts[i + 1] - pts[i - 1]).normalized()
		var perp := Vector3(-tg.z, 0, tg.x)
		for sd in [-1.0, 1.0]:
			if rng.randf() < 0.18:
				continue
			var off: float = rng.randf_range(8.0, 30.0) * sd
			var kinds := ["tree_a", "tree_b", "tree_a", "tree_a", "log", "stump"]
			var k: String = kinds[rng.randi() % 6]
			var t := inst("res://scenes/world/%s.tscn" % k)
			add(side, t, root, "Tree_%03d" % n)
			t.position = a + perp * off + Vector3(rng.randf_range(-2, 2), 0, rng.randf_range(-2, 2))
			t.rotation.y = rng.randf() * TAU
			t.scale = Vector3.ONE * _tscale(k)
			n += 1
	var lamp_n := 0
	for i in range(8, 60, 11):
		if i >= pts.size() - 2:
			break
		var a := pts[i]
		var tg := (pts[i + 1] - pts[i - 1]).normalized()
		var perp := Vector3(-tg.z, 0, tg.x)
		var lamp := model("street_lamp_01")
		add(side, lamp, root, "StreetLamp_%d" % lamp_n)
		var lbb := fit(lamp, 1, 6.0)
		lamp.position = a + perp * 5.4 + Vector3(0, -lbb.position.y, 0)
		lamp.rotation.y = atan2(-perp.x, -perp.z)
		limit_range(lamp, 160.0)
		if lamp_n < 4:
			glow_light(side, root, "StreetLight_%d" % lamp_n, a + perp * 4.2 + Vector3(0, 5.6, 0), Color(1.0, 0.85, 0.55), 1.4, 20.0, lamp_n == 2)
		lamp_n += 1
	_sign(side, root, "Sign_Welcome", pts, 14, "HOLLOW COUNTY\nHollowbrook 11 mi", 1.0)
	_sign(side, root, "Sign_Closed", pts, 74, "ROAD CLOSED\nTURN BACK", -1.0)
	_sign(side, root, "Sign_Private", pts, pts.size() - 14, "HOLLOWBROOK ESTATE\nPRIVATE PROPERTY", 1.0)
	for k in [66, 70]:
		var bar := model("concrete_road_barrier")
		add(side, bar, root, "Barrier_%d" % k)
		var bbb := fit(bar, 0, 3.6)
		var a2 := pts[k]
		var tg2 := (pts[k + 1] - pts[k - 1]).normalized()
		var perp2 := Vector3(-tg2.z, 0, tg2.x)
		bar.position = a2 + perp2 * (-5.8 if k == 66 else 5.8) + Vector3(0, -bbb.position.y, 0)
		bar.rotation.y = atan2(tg2.x, tg2.z) + (0.15 if k == 66 else -0.2)
		limit_range(bar, 140.0)
	# the estate
	var est := inst("res://scenes/world/estate.tscn")
	add(root, est, root, "Estate")
	est.position = ESTATE_POS
	# car
	var car := inst("res://scenes/car.tscn")
	add(root, car, root, "Car")
	car.position = Vector3(1.9, 0.06, 0)
	# player (disabled until you get out)
	var pl := inst("res://scenes/player.tscn")
	add(root, pl, root, "Player")
	pl.position = Vector3(-4, 0.05, -4)
	add(root, (load("res://scenes/hud.tscn") as PackedScene).instantiate(), root, "HUD")
	var pm := CanvasLayer.new()
	pm.set_script(load("res://pause_menu.gd"))
	add(root, pm, root, "PauseMenu")
	var rain := _rain_node(18.0)
	add(root, rain, root, "Rain")
	rain.position = Vector3(0, 13, 0)
	# invisible walls keeping the on-foot area to the final road stretch + estate
	var bounds := add(root, Node3D.new(), root, "Bounds")
	for w in [
		["N", Vector3(40, 3, -748), Vector3(130, 6, 2)],
		["S", Vector3(40, 3, -500), Vector3(130, 6, 2)],
		["W", Vector3(-24, 3, -625), Vector3(2, 6, 250)],
		["E", Vector3(104, 3, -625), Vector3(2, 6, 250)],
	]:
		var sb := StaticBody3D.new()
		add(bounds, sb, root, "Wall_" + w[0])
		sb.position = w[1]
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = w[2]
		cs.shape = bs
		add(sb, cs, root, "CollisionShape3D")
	save_scene(root, "res://scenes/outdoor.tscn")

func _sign(parent: Node, owner_node: Node, nm: String, pts: PackedVector3Array, idx: int, text: String, sd: float) -> void:
	var a := pts[idx]
	var tg := (pts[idx + 1] - pts[idx - 1]).normalized()
	var perp := Vector3(-tg.z, 0, tg.x)
	var s := Node3D.new()
	add(parent, s, owner_node, nm)
	s.position = a + perp * 5.6 * sd
	s.rotation.y = atan2(-tg.x, -tg.z) + PI   # board faces the oncoming driver
	box(s, owner_node, "PostL", Vector3(0.12, 2.6, 0.12), Vector3(-0.9, 1.3, 0), mats["wood"])
	box(s, owner_node, "PostR", Vector3(0.12, 2.6, 0.12), Vector3(0.9, 1.3, 0), mats["wood"])
	box(s, owner_node, "Board", Vector3(2.3, 1.1, 0.08), Vector3(0, 2.1, 0), mats["trim_dark"])
	var lb := Label3D.new()
	lb.text = text
	lb.font_size = 40
	lb.pixel_size = 0.0045
	lb.modulate = Color(0.9, 0.9, 0.85)
	lb.outline_size = 4
	add(s, lb, owner_node, "Text")
	lb.position = Vector3(0, 2.1, 0.06)

func _menu_scene() -> void:
	var root := Node3D.new()
	root.name = "Menu"
	root.set_script(load("res://menu.gd"))
	var we := WorldEnvironment.new()
	we.environment = _env(0.7, 0.012, Color(0.25, 0.3, 0.45))
	add(root, we, root, "WorldEnvironment")
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.6, 0.7, 1.0)
	moon.light_energy = 0.55
	moon.rotation_degrees = Vector3(-35, 35, 0)
	add(root, moon, root, "Moon")
	add(root, inst("res://scenes/world/estate.tscn"), root, "Estate")
	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.far = 200.0
	add(root, cam, root, "Camera3D")
	cam.position = Vector3(6, 3.4, 36)
	var rain := _rain_node(30.0)
	add(root, rain, root, "Rain")
	rain.position = Vector3(0, 14, 25)
	save_scene(root, "res://scenes/menu.tscn")

func _story_scene() -> void:
	var root := Control.new()
	root.name = "Story"
	root.set_script(load("res://story.gd"))
	save_scene(root, "res://scenes/story.tscn")
