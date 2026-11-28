extends CanvasLayer
## Camcorder-style HUD using real Outlast Trials UI textures.

var main: Node
var vignette: TextureRect
var blood: TextureRect
var nv_frame: TextureRect
var nv_tint: ColorRect
var health_bar: ColorProgress
var rec_label: Label
var batt_label: Label
var batt_bar: ColorProgress
var stam_bar: ColorProgress
var obj_label: Label
var prompt_label: Label
var msg_label: Label
var msg_t := 0.0
var overlay: ColorRect
var overlay_title: Label
var overlay_sub: Label
var warn_icon: TextureRect
var cam_icon: TextureRect
var font: SystemFont
var surv: Array = []
var mode := "foot"

class ColorProgress extends Control:
	var value := 1.0
	var col := Color.WHITE
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55))
		draw_rect(Rect2(Vector2.ONE, Vector2((size.x - 2) * clampf(value, 0, 1), size.y - 2)), col)
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.5), false, 1.0)

func _tex(path: String, full := true) -> TextureRect:
	var t := TextureRect.new()
	t.texture = load(path)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if full:
		t.set_anchors_preset(Control.PRESET_FULL_RECT)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_SCALE
	return t

func _label(size_px: int, col := Color(0.9, 0.95, 0.9)) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _ready() -> void:
	layer = 10
	font = SystemFont.new()
	font.font_names = PackedStringArray(["DejaVu Sans Mono", "Liberation Mono", "monospace"])
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	nv_tint = ColorRect.new()
	nv_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	nv_tint.color = Color(0.25, 1.0, 0.35, 1.0)
	nv_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cm := CanvasItemMaterial.new()
	cm.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	nv_tint.material = cm
	nv_tint.visible = false
	root.add_child(nv_tint)

	vignette = _tex("res://assets/ui/vignette.webp")
	vignette.modulate = Color(1, 1, 1, 0.75)
	root.add_child(vignette)
	blood = _tex("res://assets/ui/vignette_blood.webp")
	blood.modulate = Color(1, 1, 1, 0)
	root.add_child(blood)
	nv_frame = _tex("res://assets/ui/nv_vignette.webp")
	nv_frame.modulate = Color(0.6, 1.0, 0.6, 0.9)
	nv_frame.visible = false
	root.add_child(nv_frame)

	# top-left: REC + objective
	rec_label = _label(22, Color(1, 0.25, 0.25))
	rec_label.position = Vector2(48, 36)
	root.add_child(rec_label)
	surv.append(rec_label)
	obj_label = _label(18)
	obj_label.position = Vector2(48, 72)
	root.add_child(obj_label)
	cam_icon = _tex("res://assets/ui/watch_status.webp", false)
	cam_icon.custom_minimum_size = Vector2(40, 40)
	cam_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cam_icon.size = Vector2(40, 40)
	cam_icon.position = Vector2(1180, 30)
	root.add_child(cam_icon)
	surv.append(cam_icon)

	# bottom-left bars
	var y := 650
	batt_label = _label(16)
	batt_label.position = Vector2(48, y - 24)
	root.add_child(batt_label)
	surv.append(batt_label)
	batt_bar = ColorProgress.new()
	batt_bar.position = Vector2(48, y)
	batt_bar.size = Vector2(220, 14)
	batt_bar.col = Color(0.4, 1.0, 0.45)
	root.add_child(batt_bar)
	surv.append(batt_bar)
	var hl := _label(16)
	hl.text = "HEALTH"
	hl.position = Vector2(300, y - 24)
	root.add_child(hl)
	surv.append(hl)
	health_bar = ColorProgress.new()
	health_bar.position = Vector2(300, y)
	health_bar.size = Vector2(220, 14)
	health_bar.col = Color(0.9, 0.2, 0.2)
	root.add_child(health_bar)
	surv.append(health_bar)
	var sl := _label(16)
	sl.text = "STAMINA"
	sl.position = Vector2(552, y - 24)
	root.add_child(sl)
	surv.append(sl)
	stam_bar = ColorProgress.new()
	stam_bar.position = Vector2(552, y)
	stam_bar.size = Vector2(220, 14)
	stam_bar.col = Color(0.9, 0.85, 0.4)
	root.add_child(stam_bar)
	surv.append(stam_bar)

	warn_icon = _tex("res://assets/ui/warning_sign.webp", false)
	warn_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	warn_icon.size = Vector2(56, 56)
	warn_icon.position = Vector2(1180, 640)
	warn_icon.visible = false
	root.add_child(warn_icon)

	# centre
	var dot := ColorRect.new()
	dot.color = Color(1, 1, 1, 0.6)
	dot.size = Vector2(3, 3)
	dot.position = Vector2(638.5, 358.5)
	root.add_child(dot)
	prompt_label = _label(22, Color(1, 1, 0.8))
	prompt_label.position = Vector2(0, 440)
	prompt_label.size = Vector2(1280, 30)
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(prompt_label)
	msg_label = _label(20, Color(0.95, 0.95, 0.85))
	msg_label.position = Vector2(240, 130)
	msg_label.size = Vector2(800, 120)
	msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(msg_label)

	overlay = ColorRect.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.color = Color(0, 0, 0, 0.0)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.visible = false
	root.add_child(overlay)
	overlay_title = _label(64, Color(0.85, 0.1, 0.1))
	overlay_title.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	overlay.add_child(overlay_title)
	overlay_sub = _label(22)
	overlay_sub.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_sub.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	overlay_sub.offset_bottom = -200
	overlay.add_child(overlay_sub)

func set_mode(m: String) -> void:
	mode = m
	for n in surv:
		(n as Control).visible = (m == "foot")

func say(text: String, secs := 4.0) -> void:
	msg_label.text = text
	msg_t = secs

func show_end(title: String, sub: String, col: Color) -> void:
	overlay.visible = true
	overlay.color = Color(0, 0, 0, 0.78)
	overlay_title.text = title
	overlay_title.add_theme_color_override("font_color", col)
	overlay_sub.text = sub

func _process(delta: float) -> void:
	if main == null or main.player == null:
		return
	var p = main.player
	var t := Time.get_ticks_msec() / 1000.0
	var blink := int(t * 1.6) % 2 == 0
	var secs := int(t)
	rec_label.text = ("● REC  " if blink else "○ REC  ") + "%02d:%02d:%02d" % [secs / 3600, (secs / 60) % 60, secs % 60]
	batt_label.text = "BATTERY %d%%" % int(p.battery)
	batt_bar.value = p.battery / 100.0
	batt_bar.col = Color(0.4, 1.0, 0.45) if p.battery > 20.0 else Color(1.0, 0.3, 0.2)
	batt_bar.queue_redraw()
	health_bar.value = p.health / 100.0
	health_bar.queue_redraw()
	stam_bar.value = p.stamina / 100.0
	stam_bar.col = Color(0.9, 0.85, 0.4) if not p.exhausted else Color(0.6, 0.3, 0.3)
	stam_bar.queue_redraw()
	nv_tint.visible = p.nv_on and mode == "foot"
	nv_frame.visible = p.nv_on and mode == "foot"
	vignette.modulate.a = 0.55 if p.nv_on else 0.8
	var hurt_a := clampf(1.0 - p.health / 100.0, 0.0, 1.0)
	var flash_a := clampf(1.0 - p.since_hurt * 0.8, 0.0, 1.0) * 0.8
	blood.modulate.a = clampf(hurt_a * 1.1 + flash_a, 0.0, 1.0)
	warn_icon.visible = main.chasers() > 0 and not p.dead and mode == "foot"
	if warn_icon.visible:
		warn_icon.modulate.a = 0.6 + 0.4 * sin(t * 8.0)
	obj_label.text = main.objective_text()
	if msg_t > 0.0:
		msg_t -= delta
		msg_label.modulate.a = clampf(msg_t, 0.0, 1.0)
	else:
		msg_label.text = ""
