extends Node
## Autoload "Settings": persistent options + post-processing (gamma/brightness/contrast/
## saturation/film grain), graphics quality presets, audio buses, window options.

signal changed

const PATH := "user://settings.cfg"
const DEFAULTS := {
	"gamma": 1.0, "brightness": 1.0, "contrast": 1.0, "saturation": 1.0, "grain": 0.3,
	"fullscreen": false, "vsync": true, "fps_cap": 0,
	"quality": 2, "render_scale": 1.0, "show_fps": false, "msaa": 1, "shadows": true, "view_distance": 90.0, "rain_density": 1.0,
	"fov": 75.0, "sens": 1.0, "invert_y": false, "head_bob": true, "subtitles": true,
	"touch": 0, "touch_sens": 1.0, "touch_opacity": 0.6,
	"vol_master": 0.9, "vol_music": 0.7, "vol_sfx": 0.9, "vol_amb": 0.8,
}
# quality presets: msaa (0 off, 1 2x, 2 4x), shadows, view distance, rain
const PRESETS := [
	{"msaa": 0, "shadows": false, "view_distance": 38.0, "rain_density": 0.12, "render_scale": 0.6},
	{"msaa": 0, "shadows": true, "view_distance": 65.0, "rain_density": 0.7, "render_scale": 0.75},
	{"msaa": 1, "shadows": true, "view_distance": 90.0, "rain_density": 1.0, "render_scale": 1.0},
	{"msaa": 2, "shadows": true, "view_distance": 130.0, "rain_density": 1.0, "render_scale": 1.0},
]
const QUALITY_NAMES := ["Low", "Medium", "High", "Ultra"]

var v: Dictionary = DEFAULTS.duplicate()
var ephemeral := false
var lite := false          # Low preset: cheaper tonemap, fewer lights/audio nodes/trees
var post_layer: CanvasLayer
var post_rect: ColorRect
var post_mat: ShaderMaterial

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a == "--selftest" or a.begins_with("--shots") or a.begins_with("--tour") or a.begins_with("--bench"):
			ephemeral = true        # dev runs never read or write the player's saved settings
	var first_run := not FileAccess.file_exists(PATH) and not ephemeral
	if not ephemeral:
		load_settings()
	if first_run and OS.has_feature("mobile"):
		# phones: start on the lightest preset, no film grain, 60 fps cap
		v["quality"] = 0
		for k in PRESETS[0]:
			v[k] = PRESETS[0][k]
		v["grain"] = 0.0
		v["fps_cap"] = 60
	_setup_buses()
	_setup_post()
	get_tree().root.size_changed.connect(apply_to_tree)
	apply()

func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) == OK:
		for k in DEFAULTS:
			if cf.has_section_key("settings", k):
				v[k] = cf.get_value("settings", k)

func save_settings() -> void:
	if ephemeral:
		return
	var cf := ConfigFile.new()
	for k in v:
		cf.set_value("settings", k, v[k])
	cf.save(PATH)

func set_value(key: String, val) -> void:
	v[key] = val
	apply()
	save_settings()
	changed.emit()

func set_quality(q: int) -> void:
	v["quality"] = q
	for k in PRESETS[q]:
		v[k] = PRESETS[q][k]
	apply()
	save_settings()
	changed.emit()

func reset_defaults() -> void:
	v = DEFAULTS.duplicate()
	apply()
	save_settings()
	changed.emit()

# ---------------------------------------------------------------- audio buses
func _setup_buses() -> void:
	for nm in ["Music", "SFX", "Ambience"]:
		if AudioServer.get_bus_index(nm) == -1:
			AudioServer.add_bus()
			var i := AudioServer.get_bus_count() - 1
			AudioServer.set_bus_name(i, nm)
			AudioServer.set_bus_send(i, "Master")

func _set_bus(nm: String, lin: float) -> void:
	var i := AudioServer.get_bus_index(nm)
	if i >= 0:
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(lin, 0.0001)))
		AudioServer.set_bus_mute(i, lin <= 0.001)

# ---------------------------------------------------------------- post process
const POST_SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float gamma = 1.0;
uniform float brightness = 1.0;
uniform float contrast = 1.0;
uniform float saturation = 1.0;
uniform float grain = 0.0;
uniform float t = 0.0;
void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	c *= brightness;
	c = (c - 0.5) * contrast + 0.5;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(l), c, saturation);
	c = pow(max(c, vec3(0.0)), vec3(1.0 / gamma));
	float n = fract(sin(dot(SCREEN_UV * vec2(1280.0, 720.0) + t, vec2(12.9898, 78.233))) * 43758.5453);
	c += (n - 0.5) * grain * 0.12;
	COLOR = vec4(c, 1.0);
}
"""

func _setup_post() -> void:
	post_layer = CanvasLayer.new()
	post_layer.layer = 100
	add_child(post_layer)
	post_rect = ColorRect.new()
	post_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	post_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = POST_SHADER
	post_mat = ShaderMaterial.new()
	post_mat.shader = sh
	post_rect.material = post_mat
	post_layer.add_child(post_rect)

func _process(_d: float) -> void:
	if post_mat:
		post_mat.set_shader_parameter("t", fmod(Time.get_ticks_msec() / 1000.0, 100.0) * 37.0)

func apply() -> void:
	lite = int(v["quality"]) == 0
	if post_mat:
		post_mat.set_shader_parameter("gamma", v["gamma"])
		post_mat.set_shader_parameter("brightness", v["brightness"])
		post_mat.set_shader_parameter("contrast", v["contrast"])
		post_mat.set_shader_parameter("saturation", v["saturation"])
		post_mat.set_shader_parameter("grain", v["grain"])
	if post_rect:
		var neutral: bool = is_equal_approx(v["gamma"], 1.0) and is_equal_approx(v["brightness"], 1.0) and is_equal_approx(v["contrast"], 1.0) and is_equal_approx(v["saturation"], 1.0) and v["grain"] <= 0.001
		post_rect.visible = not neutral      # skip the full-screen pass when nothing is changed
	_set_bus("Master", v["vol_master"])
	_set_bus("Music", v["vol_music"])
	_set_bus("SFX", v["vol_sfx"])
	_set_bus("Ambience", v["vol_amb"])
	var win := get_window()
	if win:
		var want := Window.MODE_FULLSCREEN if v["fullscreen"] else Window.MODE_WINDOWED
		if win.mode != want and DisplayServer.get_name() != "headless" and not OS.has_feature("mobile"):
			win.mode = want
		pass
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if v["vsync"] else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = int(v["fps_cap"])
	apply_to_tree()

## Re-applies per-scene things (shadows, view distance, FOV, rain) to whatever is loaded now.
func apply_to_tree() -> void:
	var tree := get_tree()
	if tree == null:
		return
	get_viewport().msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][clampi(int(v["msaa"]), 0, 2)]
	# 3D world resolution: the world lives in a SubViewport that can render at a fraction of the
	# window size and is scaled up (the Compatibility renderer has no built-in 3D render scale)
	var sc: float = clampf(float(v["render_scale"]), 0.35, 1.0)
	var vis := get_viewport().get_visible_rect().size
	for n in tree.get_nodes_in_group("world3d"):
		var sub := n as SubViewport
		if sub == null:
			continue
		sub.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][clampi(int(v["msaa"]), 0, 2)]
		var cont := sub.get_parent() as SubViewportContainer
		if cont == null:
			continue
		if sc >= 0.99:
			cont.stretch = true
			cont.scale = Vector2.ONE
			cont.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		else:
			cont.stretch = false
			cont.set_anchors_preset(Control.PRESET_TOP_LEFT)
			cont.position = Vector2.ZERO
			cont.size = vis * sc
			cont.scale = Vector2.ONE / sc
			sub.size = Vector2i(vis * sc)
	var scn := tree.current_scene
	if scn:
		for we in scn.find_children("*", "WorldEnvironment", true, false):
			var envr := (we as WorldEnvironment).environment
			if envr:
				envr.tonemap_mode = Environment.TONE_MAPPER_LINEAR if lite else Environment.TONE_MAPPER_FILMIC
		# Low preset: do not even draw props/lamps/trees that fog already hides
		for grp in ["Props", "Lamps", "Items", "Roadside", "Trees"]:
			var gn := scn.find_child(grp, true, false)
			if gn == null:
				continue
			var far: float = 0.0
			if lite:
				far = 16.0 if grp in ["Props", "Lamps", "Items"] else 40.0
			elif grp in ["Roadside", "Trees"]:
				far = 130.0
			for gi in gn.find_children("*", "GeometryInstance3D", true, false):
				(gi as GeometryInstance3D).visibility_range_end = far
		for g in scn.find_children("Glow", "OmniLight3D", true, false):
			(g as Light3D).visible = not lite     # item glow lights are a luxury on weak GPUs
	for n in tree.get_nodes_in_group("shadow_light"):
		(n as Light3D).shadow_enabled = v["shadows"]
	for n in tree.get_nodes_in_group("game_camera"):
		(n as Camera3D).far = v["view_distance"]
	for n in tree.get_nodes_in_group("rain"):
		(n as CPUParticles3D).amount = maxi(10, int(900 * v["rain_density"]))

func vol_linear(bus_key: String) -> float:
	return v[bus_key]
