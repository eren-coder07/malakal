extends Node3D
## Main menu: haunted-house backdrop with drifting camera, rain, thunder and music.

@onready var cam: Camera3D = $Camera3D
@onready var moon: DirectionalLight3D = $Moon
@onready var env: Environment = $WorldEnvironment.environment
@onready var rain: CPUParticles3D = $Rain

var ui: CanvasLayer
var root: Control
var buttons: VBoxContainer
var settings_ui: Control
var t := 0.0
var flash := 0.0
var next_thunder := 6.0
var base_ambient := 0.0

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	cam.add_to_group("game_camera")
	rain.add_to_group("rain")
	Settings.apply_to_tree()
	base_ambient = env.ambient_light_energy
	Sfx.loop("menu_theme", -4.0, "Music")
	Sfx.loop("wind_rain", -12.0, "Ambience")
	_build_ui()

func _build_ui() -> void:
	ui = CanvasLayer.new()
	add_child(ui)
	root = Control.new()
	root.theme = UITheme.make()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(root)
	var vig := TextureRect.new()
	vig.texture = load("res://assets/ui/vignette.webp")
	vig.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vig.stretch_mode = TextureRect.STRETCH_SCALE
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(vig)
	var blood := TextureRect.new()
	blood.texture = load("res://assets/ui/vignette_blood.webp")
	blood.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	blood.stretch_mode = TextureRect.STRETCH_SCALE
	blood.set_anchors_preset(Control.PRESET_FULL_RECT)
	blood.modulate = Color(1, 1, 1, 0.35)
	blood.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(blood)
	var title := Label.new()
	title.text = "HOLLOWBROOK"
	title.add_theme_font_size_override("font_size", 92)
	title.add_theme_color_override("font_color", Color(0.82, 0.07, 0.07))
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	title.add_theme_constant_override("outline_size", 10)
	title.position = Vector2(80, 70)
	root.add_child(title)
	var sub := Label.new()
	sub.text = "A SURVIVAL HORROR   ·   1987"
	sub.add_theme_font_size_override("font_size", 22)
	sub.add_theme_color_override("font_color", Color(0.8, 0.8, 0.75))
	sub.position = Vector2(90, 178)
	root.add_child(sub)
	buttons = VBoxContainer.new()
	buttons.position = Vector2(80, 320)
	buttons.add_theme_constant_override("separation", 6)
	root.add_child(buttons)
	_btn("NEW GAME", func(): Game.new_game())
	_btn("SETTINGS", _open_settings)
	_btn("QUIT", func(): get_tree().quit())
	var foot := Label.new()
	foot.text = "WASD move · SHIFT run · CTRL crouch · N night vision · F flashlight · E interact · ESC pause"
	foot.add_theme_font_size_override("font_size", 14)
	foot.add_theme_color_override("font_color", Color(0.55, 0.55, 0.5))
	foot.position = Vector2(80, 680)
	root.add_child(foot)

func _btn(txt: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = txt
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(320, 0)
	b.add_theme_font_size_override("font_size", 34)
	b.pressed.connect(func():
		Sfx.play("ui_click", -4.0)
		cb.call())
	b.mouse_entered.connect(func(): Sfx.play("ui_hover", -10.0))
	buttons.add_child(b)

func _open_settings() -> void:
	buttons.visible = false
	settings_ui = (load("res://settings_menu.gd") as GDScript).new()
	settings_ui.closed.connect(func():
		settings_ui.queue_free()
		settings_ui = null
		buttons.visible = true)
	root.add_child(settings_ui)

func _process(delta: float) -> void:
	t += delta
	cam.position = Vector3(sin(t * 0.09) * 9.0 + 6.0, 3.4 + sin(t * 0.13) * 0.5, 36.0 + cos(t * 0.07) * 4.0)
	cam.look_at(Vector3(0, 7.5, 0))
	next_thunder -= delta
	if next_thunder <= 0.0:
		next_thunder = randf_range(9.0, 18.0)
		flash = 1.0
		Sfx.play("thunder", -6.0, randf_range(0.85, 1.1), "Ambience")
	flash = maxf(0.0, flash - delta * 2.4)
	var f := flash * (0.6 + 0.4 * sin(t * 60.0))
	moon.light_energy = 0.35 + f * 2.2
	env.ambient_light_energy = base_ambient + f * 0.6
