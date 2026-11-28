extends CanvasLayer
## ESC pause menu (resume / settings / main menu). Add to any gameplay scene.

var root: Control
var settings_ui: Control
var panel: Control
var active := true       # scenes can disable it (death screen, cutscenes)

func _ready() -> void:
	layer = 80
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UITheme.make()
	root.visible = false
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	panel = VBoxContainer.new()
	panel.position = Vector2(110, 200)
	panel.add_theme_constant_override("separation", 8)
	root.add_child(panel)
	var t := Label.new()
	t.text = "PAUSED"
	t.add_theme_font_size_override("font_size", 52)
	t.add_theme_color_override("font_color", Color(0.85, 0.12, 0.12))
	panel.add_child(t)
	_btn("RESUME", resume)
	_btn("SETTINGS", _open_settings)
	_btn("MAIN MENU", func():
		get_tree().paused = false
		Game.goto("menu"))
	_btn("QUIT GAME", func(): get_tree().quit())

func _btn(txt: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = txt
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", 28)
	b.pressed.connect(func():
		Sfx.play("ui_click", -6.0)
		cb.call())
	b.mouse_entered.connect(func(): Sfx.play("ui_hover", -10.0))
	panel.add_child(b)

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_ESCAPE and active:
		if settings_ui:
			_close_settings()
		elif root.visible:
			resume()
		else:
			pause()
		get_viewport().set_input_as_handled()

func pause() -> void:
	root.visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func resume() -> void:
	root.visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _open_settings() -> void:
	panel.visible = false
	settings_ui = (load("res://settings_menu.gd") as GDScript).new()
	settings_ui.closed.connect(_close_settings)
	root.add_child(settings_ui)

func _close_settings() -> void:
	if settings_ui:
		settings_ui.queue_free()
		settings_ui = null
	panel.visible = true
