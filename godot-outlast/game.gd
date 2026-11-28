extends Node
## Autoload "Game": scene flow (menu -> intro -> drive -> house -> ending), fades, subtitles.

const SCENES := {
	"menu": "res://scenes/menu.tscn",
	"story": "res://scenes/story.tscn",
	"outdoor": "res://scenes/outdoor.tscn",
	"interior": "res://main.tscn",
}

var story_id := "intro"
var fade_layer: CanvasLayer
var fade_rect: ColorRect
var sub_layer: CanvasLayer
var sub_label: Label
var sub_t := 0.0
var busy := false
var fps_label: Label
var font: SystemFont

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	font = SystemFont.new()
	font.font_names = PackedStringArray(["DejaVu Sans Mono", "Liberation Mono", "monospace"])
	sub_layer = CanvasLayer.new()
	sub_layer.layer = 90
	add_child(sub_layer)
	sub_label = Label.new()
	sub_label.add_theme_font_override("font", font)
	sub_label.add_theme_font_size_override("font_size", 22)
	sub_label.add_theme_color_override("font_color", Color(0.95, 0.95, 0.9))
	sub_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	sub_label.add_theme_constant_override("outline_size", 6)
	sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	sub_label.offset_left = 250
	sub_label.offset_right = -290
	sub_label.offset_top = -170
	sub_label.offset_bottom = -90
	sub_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_layer.add_child(sub_label)
	var fps_layer := CanvasLayer.new()
	fps_layer.layer = 130
	add_child(fps_layer)
	fps_label = Label.new()
	fps_label.position = Vector2(8, 4)
	fps_label.add_theme_font_size_override("font_size", 20)
	fps_label.add_theme_color_override("font_color", Color(1, 1, 0.3))
	fps_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	fps_label.add_theme_constant_override("outline_size", 5)
	fps_layer.add_child(fps_label)
	fade_layer = CanvasLayer.new()
	fade_layer.layer = 120
	add_child(fade_layer)
	fade_rect = ColorRect.new()
	fade_rect.color = Color(0, 0, 0, 0)
	fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_layer.add_child(fade_rect)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tour="):
			_tour.call_deferred(a.substr(7))

func _process(delta: float) -> void:
	fps_label.visible = Settings.v["show_fps"]
	if fps_label.visible:
		fps_label.text = "%d FPS" % Engine.get_frames_per_second()
	if sub_t > 0.0:
		sub_t -= delta
		sub_label.modulate.a = clampf(sub_t * 2.0, 0.0, 1.0)
		if sub_t <= 0.0:
			sub_label.text = ""

## Subtitle line. `who` is a speaker tag, e.g. "ELIAS" or "RADIO".
func say(text: String, secs := 4.0, who := "") -> void:
	if not Settings.v["subtitles"]:
		return
	# keep subtitles between the thumb controls on phones
	sub_label.offset_left = 400.0 if TouchInput.active else 250.0
	sub_label.offset_right = -400.0 if TouchInput.active else -290.0
	sub_label.text = ("[%s]  " % who if who != "" else "") + text
	sub_label.modulate.a = 1.0
	sub_t = secs

func fade_to(alpha: float, secs: float) -> void:
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", alpha, secs)
	await tw.finished

func goto(key: String, fade_secs := 0.9) -> void:
	if busy:
		return
	busy = true
	await fade_to(1.0, fade_secs)
	Sfx.stop_all_loops()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if key in ["menu", "story"] else Input.MOUSE_MODE_CAPTURED
	sub_label.text = ""
	sub_t = 0.0
	get_tree().change_scene_to_file(SCENES[key])
	await get_tree().process_frame
	await get_tree().process_frame
	busy = false
	await fade_to(0.0, fade_secs)

func start_story(id: String) -> void:
	story_id = id
	goto("story")

func new_game() -> void:
	start_story("intro")

# ---------------------------------------------------------------- screenshot tour (dev tool)
func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _snap(dir: String, nm: String) -> void:
	await _frames(6)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, nm])
	print("SHOT ", nm)

func _tour(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	await get_tree().create_timer(2.5).timeout
	var sc := get_tree().current_scene
	await _snap(dir, "10_main_menu")
	sc._open_settings()
	await _frames(8)
	await _snap(dir, "11_settings_display")
	sc.settings_ui.tabs.current_tab = 1
	await _frames(4)
	await _snap(dir, "12_settings_graphics")
	sc.settings_ui.tabs.current_tab = 2
	await _frames(4)
	await _snap(dir, "13_settings_audio")
	sc.settings_ui.closed.emit()
	Settings.set_value("gamma", 1.7)
	Settings.set_value("brightness", 1.25)
	await _frames(4)
	await _snap(dir, "14_menu_gamma_1.7_bright_1.25")
	Settings.reset_defaults()
	start_story("intro")
	await get_tree().create_timer(3.0).timeout
	await _snap(dir, "20_story_card")
	await goto("outdoor", 0.3)
	await get_tree().current_scene.harness(dir)
	await goto("interior", 0.3)
	await get_tree().current_scene.harness(dir)
	get_tree().quit()
