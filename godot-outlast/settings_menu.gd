extends Control
## Full settings screen (tabs: Display / Graphics / Audio / Controls). Used by the main
## menu and the pause menu. Every control writes straight through to Settings.

signal closed

var tabs: TabContainer
var rows := {}   # key -> control, to refresh on preset/reset

func _ready() -> void:
	theme = UITheme.make()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(860, 560)
	panel.position = Vector2(210, 80)
	add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)
	var title := Label.new()
	title.text = "SETTINGS"
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(0.85, 0.12, 0.12))
	vb.add_child(title)
	tabs = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(tabs)
	_tab_display()
	_tab_graphics()
	_tab_audio()
	_tab_controls()
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_END
	hb.add_theme_constant_override("separation", 16)
	vb.add_child(hb)
	var reset := Button.new()
	reset.text = "RESET DEFAULTS"
	reset.pressed.connect(func():
		Sfx.play("ui_click", -6.0)
		Settings.reset_defaults()
		_refresh())
	hb.add_child(reset)
	var back := Button.new()
	back.text = "BACK"
	back.pressed.connect(func():
		Sfx.play("ui_click", -6.0)
		closed.emit())
	hb.add_child(back)
	_wire_sounds(self)

func _wire_sounds(n: Node) -> void:
	for c in n.get_children():
		if c is Button:
			(c as Button).mouse_entered.connect(func(): Sfx.play("ui_hover", -10.0))
		_wire_sounds(c)

func _page(title: String) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.name = title
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(vb)
	tabs.add_child(sc)
	return vb

func _row(parent: Node, label: String, tip := "") -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(270, 0)
	l.tooltip_text = tip
	hb.add_child(l)
	parent.add_child(hb)
	return hb

func _slider(parent: Node, label: String, key: String, lo: float, hi: float, step: float, suffix := "") -> void:
	var hb := _row(parent, label)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = float(Settings.v[key])
	s.custom_minimum_size = Vector2(340, 24)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(s)
	var val := Label.new()
	val.custom_minimum_size = Vector2(90, 0)
	hb.add_child(val)
	var upd := func(x: float): val.text = ("%.2f" % x if step < 1.0 else "%d" % int(x)) + suffix
	upd.call(s.value)
	s.value_changed.connect(func(x: float):
		upd.call(x)
		Settings.set_value(key, x)
		if key.begins_with("vol_"):
			Sfx.play("ui_hover", -8.0))
	rows[key] = [s, upd]

func _check(parent: Node, label: String, key: String) -> void:
	var hb := _row(parent, label)
	var c := CheckButton.new()
	c.button_pressed = bool(Settings.v[key])
	c.toggled.connect(func(on: bool):
		Sfx.play("ui_click", -6.0)
		Settings.set_value(key, on))
	hb.add_child(c)
	rows[key] = [c, null]

func _option(parent: Node, label: String, key: String, items: Array, values: Array) -> void:
	var hb := _row(parent, label)
	var o := OptionButton.new()
	o.custom_minimum_size = Vector2(240, 0)
	for i in items.size():
		o.add_item(items[i], i)
	var cur := values.find(Settings.v[key])
	o.select(maxi(cur, 0))
	o.item_selected.connect(func(i: int):
		Sfx.play("ui_click", -6.0)
		Settings.set_value(key, values[i]))
	hb.add_child(o)
	rows[key] = [o, values]

func _tab_display() -> void:
	var p := _page("Display")
	_slider(p, "Gamma", "gamma", 0.5, 2.0, 0.05)
	_slider(p, "Brightness", "brightness", 0.5, 2.0, 0.05)
	_slider(p, "Contrast", "contrast", 0.5, 1.6, 0.05)
	_slider(p, "Saturation", "saturation", 0.0, 1.5, 0.05)
	_slider(p, "Film grain", "grain", 0.0, 1.0, 0.05)
	_check(p, "Fullscreen", "fullscreen")
	_check(p, "V-Sync", "vsync")
	_check(p, "Show FPS counter", "show_fps")
	_option(p, "FPS limit", "fps_cap", ["Unlimited", "30", "60", "120", "144"], [0, 30, 60, 120, 144])

func _tab_graphics() -> void:
	var p := _page("Graphics")
	var hb := _row(p, "Quality preset")
	var o := OptionButton.new()
	o.custom_minimum_size = Vector2(240, 0)
	for i in Settings.QUALITY_NAMES.size():
		o.add_item(Settings.QUALITY_NAMES[i], i)
	o.select(int(Settings.v["quality"]))
	o.item_selected.connect(func(i: int):
		Sfx.play("ui_click", -6.0)
		Settings.set_quality(i)
		_refresh())
	hb.add_child(o)
	rows["quality"] = [o, null]
	_option(p, "3D resolution", "render_scale", ["50%", "60%", "75%", "100%"], [0.5, 0.6, 0.75, 1.0])
	_option(p, "Anti-aliasing (MSAA)", "msaa", ["Off", "2x", "4x"], [0, 1, 2])
	_check(p, "Dynamic shadows", "shadows")
	_slider(p, "View distance", "view_distance", 30.0, 160.0, 5.0, " m")
	_slider(p, "Rain density", "rain_density", 0.0, 1.0, 0.05)
	_slider(p, "Field of view", "fov", 60.0, 100.0, 1.0, "°")

func _tab_audio() -> void:
	var p := _page("Audio")
	_slider(p, "Master volume", "vol_master", 0.0, 1.0, 0.05)
	_slider(p, "Music", "vol_music", 0.0, 1.0, 0.05)
	_slider(p, "Sound effects", "vol_sfx", 0.0, 1.0, 0.05)
	_slider(p, "Ambience", "vol_amb", 0.0, 1.0, 0.05)
	_check(p, "Subtitles", "subtitles")

func _tab_controls() -> void:
	var p := _page("Controls")
	_slider(p, "Mouse sensitivity", "sens", 0.2, 3.0, 0.05)
	_check(p, "Invert Y axis", "invert_y")
	_check(p, "Head bob / view-model sway", "head_bob")
	_option(p, "Touch controls", "touch", ["Auto (phones)", "Always on", "Off"], [0, 1, 2])
	_slider(p, "Touch look sensitivity", "touch_sens", 0.3, 3.0, 0.05)
	_slider(p, "Touch button opacity", "touch_opacity", 0.2, 1.0, 0.05)
	var l := Label.new()
	l.text = "\nWASD  move        SHIFT  run        CTRL / C  crouch\nN  night vision (uses battery)        F  flashlight\nE  interact        ESC  pause        Driving: W/S gas & brake, A/D steer"
	l.add_theme_color_override("font_color", Color(0.65, 0.65, 0.6))
	p.add_child(l)

func _refresh() -> void:
	for k in rows:
		var ctl = rows[k][0]
		var extra = rows[k][1]
		if ctl is HSlider:
			(ctl as HSlider).set_value_no_signal(float(Settings.v[k]))
			extra.call(Settings.v[k])
		elif ctl is CheckButton:
			(ctl as CheckButton).set_pressed_no_signal(bool(Settings.v[k]))
		elif ctl is OptionButton:
			if k == "quality":
				(ctl as OptionButton).select(int(Settings.v[k]))
			else:
				(ctl as OptionButton).select(maxi((extra as Array).find(Settings.v[k]), 0))
