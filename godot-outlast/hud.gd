extends CanvasLayer
## Camcorder-style HUD (1280x720 design space, scales with the window).
##  foot mode : viewfinder frame, REC + timecode, segmented battery gauge, pages found, objective card,
##              contextual health bar + stamina ring, key-cap interaction prompt, document panels
##  drive mode: objective card + speedometer / distance bar
## Uses the real Outlast Trials UI art (vignettes, blood, night-vision frame, camera & warning icons).

var main: Node
var mode := "foot"

var nv_tint: ColorRect
var vignette: TextureRect
var blood: TextureRect
var nv_frame: TextureRect
var foot: Control
var drive: Control
var frame_w: Control
var rec_dot: Control
var rec_label: Label
var time_label: Label
var nv_label: Label
var battery_w: Control
var pages_w: Control
var obj_title: Label
var obj_text: Label
var obj_panel: Control
var health_w: Control
var stamina_w: Control
var prompt_label: Control        # .text is read/written by game scripts
var danger_w: Control
var toast: Label
var toast_t := 0.0
var note: PanelContainer
var note_title: Label
var note_body: Label
var note_t := 0.0
var note_chars := 0.0
var overlay: ColorRect
var overlay_title: Label
var overlay_sub: Label
var speed_label: Label
var dist_label: Label
var dist_bar: Control
var font: SystemFont
var health_alpha := 0.0
var stam_alpha := 0.0

# ------------------------------------------------------------------ small drawing widgets
class Frame extends Control:
	var col := Color(1, 1, 1, 0.5)
	func _draw() -> void:
		var m := 40.0
		var l := 34.0
		var w := 2.0
		var s := size
		for c in [[Vector2(m, m), Vector2(1, 1)], [Vector2(s.x - m, m), Vector2(-1, 1)], [Vector2(m, s.y - m), Vector2(1, -1)], [Vector2(s.x - m, s.y - m), Vector2(-1, -1)]]:
			var p: Vector2 = c[0]
			var d: Vector2 = c[1]
			draw_line(p, p + Vector2(l * d.x, 0), col, w)
			draw_line(p, p + Vector2(0, l * d.y), col, w)
		draw_line(s * 0.5 + Vector2(-8, 0), s * 0.5 + Vector2(8, 0), Color(1, 1, 1, 0.35), 1.0)
		draw_line(s * 0.5 + Vector2(0, -8), s * 0.5 + Vector2(0, 8), Color(1, 1, 1, 0.35), 1.0)

class Dot extends Control:
	var col := Color(0.95, 0.1, 0.1)
	func _draw() -> void:
		draw_circle(size * 0.5, size.x * 0.5, col)

class Battery extends Control:
	var value := 1.0
	var blink := false
	var font: Font
	func _draw() -> void:
		var col := Color(0.45, 1.0, 0.5)
		if value < 0.5:
			col = Color(1.0, 0.8, 0.25)
		if value < 0.2:
			col = Color(1.0, 0.25, 0.2)
		var a := 1.0 if not (value < 0.2 and blink) else 0.25
		col.a = a
		var body := Rect2(0, 4, 96, 26)
		draw_rect(body, Color(0, 0, 0, 0.45))
		draw_rect(body, Color(1, 1, 1, 0.85 * a), false, 2.0)
		draw_rect(Rect2(98, 11, 6, 12), Color(1, 1, 1, 0.85 * a))
		var cells := 5
		var lit := ceili(value * cells - 0.001)
		for i in cells:
			var r := Rect2(5 + i * 18.0, 9, 14, 16)
			if i < lit:
				draw_rect(r, col)
			else:
				draw_rect(r, Color(1, 1, 1, 0.12))
		draw_string(font, Vector2(0, 52), "%d%%" % int(round(value * 100.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.8 * a))

class Pages extends Control:
	var found := 0
	var total := 3
	func _draw() -> void:
		for i in total:
			var r := Rect2(i * 26.0, 0, 18, 24)
			if i < found:
				draw_rect(r, Color(0.92, 0.88, 0.7))
				for k in 4:
					draw_line(Vector2(r.position.x + 4, 5 + k * 5), Vector2(r.position.x + 14, 5 + k * 5), Color(0.25, 0.2, 0.1), 1.0)
			else:
				draw_rect(r, Color(1, 1, 1, 0.1))
				draw_rect(r, Color(1, 1, 1, 0.45), false, 1.5)

class Vital extends Control:
	var value := 1.0
	var col := Color(0.85, 0.12, 0.12)
	func _draw() -> void:
		draw_rect(Rect2(0, 0, size.x, size.y), Color(0, 0, 0, 0.5))
		draw_rect(Rect2(2, 2, (size.x - 4) * clampf(value, 0, 1), size.y - 4), col)
		draw_rect(Rect2(0, 0, size.x, size.y), Color(1, 1, 1, 0.5), false, 1.0)

class Ring extends Control:
	var value := 1.0
	var col := Color(1, 1, 1, 0.8)
	func _draw() -> void:
		var c := size * 0.5
		draw_arc(c, 22.0, 0, TAU, 48, Color(1, 1, 1, 0.12), 2.0)
		draw_arc(c, 22.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(value, 0, 1), 48, col, 3.0)

class Prompt extends Control:
	var text := "":
		set(v):
			text = v
			queue_redraw()
	var font: Font
	var alpha := 0.0
	func _process(delta: float) -> void:
		alpha = move_toward(alpha, 1.0 if text != "" else 0.0, delta * 8.0)
		modulate.a = alpha
		if alpha > 0.0:
			queue_redraw()
	func _draw() -> void:
		var key := "E"
		var label := text
		if text.begins_with("["):
			var close := text.find("]")
			key = text.substr(1, close - 1)
			label = text.substr(close + 2)
		if TouchInput.active:
			key = "USE"
		var kw := 38.0 if key.length() == 1 else 70.0
		var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		var total := kw + 16 + tw
		var x := (size.x - total) * 0.5
		var key_r := Rect2(x, 0, kw, 38.0)
		draw_rect(Rect2(key_r.position + Vector2(0, 3), key_r.size), Color(0, 0, 0, 0.6))
		draw_rect(key_r, Color(0.92, 0.92, 0.9))
		draw_rect(key_r, Color(0.2, 0.2, 0.2), false, 2.0)
		draw_string(font, Vector2(x, 27), key, HORIZONTAL_ALIGNMENT_CENTER, kw, 24, Color(0.1, 0.1, 0.1))
		draw_string_outline(font, Vector2(x + kw + 16, 27), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 5, Color(0, 0, 0, 0.9))
		draw_string(font, Vector2(x + kw + 16, 27), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1, 1, 0.9))

class DistBar extends Control:
	var frac := 0.0
	func _draw() -> void:
		draw_rect(Rect2(0, 6, size.x, 4), Color(1, 1, 1, 0.2))
		draw_rect(Rect2(0, 6, size.x * clampf(frac, 0, 1), 4), Color(0.85, 0.15, 0.12))
		draw_rect(Rect2(size.x * clampf(frac, 0, 1) - 6, 0, 12, 16), Color(0.95, 0.95, 0.9))
		draw_rect(Rect2(size.x - 3, 0, 3, 16), Color(1, 0.8, 0.3))

# ------------------------------------------------------------------ construction
func _tex(path: String) -> TextureRect:
	var t := TextureRect.new()
	t.texture = load(path)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.set_anchors_preset(Control.PRESET_FULL_RECT)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	return t

func _label(size_px: int, col := Color(0.92, 0.95, 0.92)) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _at(c: Control, x: float, y: float, w := 0.0, h := 0.0) -> void:
	c.position = Vector2(x, y)
	if w > 0.0:
		c.size = Vector2(w, h)
		c.custom_minimum_size = Vector2(w, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	layer = 10
	font = SystemFont.new()
	font.font_names = PackedStringArray(["DejaVu Sans Mono", "Liberation Mono", "monospace"])
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- full-screen art overlays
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

	# --- on-foot widgets
	foot = Control.new()
	foot.set_anchors_preset(Control.PRESET_FULL_RECT)
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(foot)
	frame_w = Frame.new()
	frame_w.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame_w.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_child(frame_w)
	rec_dot = Dot.new()
	_at(rec_dot, 60, 58, 16, 16)
	foot.add_child(rec_dot)
	rec_label = _label(22, Color(1, 0.3, 0.3))
	rec_label.text = "REC"
	_at(rec_label, 86, 50)
	foot.add_child(rec_label)
	time_label = _label(22)
	_at(time_label, 150, 50)
	foot.add_child(time_label)
	nv_label = _label(16, Color(0.4, 1.0, 0.5))
	nv_label.text = "NIGHT VISION"
	_at(nv_label, 60, 84)
	foot.add_child(nv_label)
	var cam_icon := _tex("res://assets/ui/watch_status.webp")
	cam_icon.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_at(cam_icon, 1068, 40, 36, 36)
	cam_icon.modulate = Color(1, 1, 1, 0.85)
	foot.add_child(cam_icon)
	battery_w = Battery.new()
	battery_w.font = font
	_at(battery_w, 1116, 44, 110, 60)
	foot.add_child(battery_w)
	pages_w = Pages.new()
	_at(pages_w, 60, 118, 80, 24)
	foot.add_child(pages_w)

	# --- objective card (shown in both modes)
	obj_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.42)
	sb.border_color = Color(0.8, 0.1, 0.1)
	sb.border_width_left = 3
	sb.content_margin_left = 12
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 7
	(obj_panel as PanelContainer).add_theme_stylebox_override("panel", sb)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", -2)
	obj_panel.add_child(vb)
	obj_title = _label(12, Color(0.8, 0.25, 0.2))
	obj_title.text = "OBJECTIVE"
	vb.add_child(obj_title)
	obj_text = _label(17)
	vb.add_child(obj_text)
	_at(obj_panel, 60, 154)
	root.add_child(obj_panel)

	# --- vitals (fade in only when relevant)
	health_w = Vital.new()
	_at(health_w, 60, 664, 200, 10)
	foot.add_child(health_w)
	var hl := _label(12, Color(0.9, 0.5, 0.5))
	hl.text = "VITALS"
	_at(hl, 60, 644)
	health_w.add_child(hl)
	hl.position = Vector2(0, -20)
	stamina_w = Ring.new()
	_at(stamina_w, 640 - 30, 360 - 30, 60, 60)
	foot.add_child(stamina_w)

	# --- danger indicator
	danger_w = Control.new()
	_at(danger_w, 0, 0)
	danger_w.set_anchors_preset(Control.PRESET_FULL_RECT)
	danger_w.visible = false
	var wi := _tex("res://assets/ui/warning_sign.webp")
	wi.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_at(wi, 608, 34, 64, 64)
	danger_w.add_child(wi)
	var dl := _label(15, Color(1, 0.3, 0.25))
	dl.text = "DANGER"
	_at(dl, 578, 100, 124, 20)
	dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	danger_w.add_child(dl)
	root.add_child(danger_w)

	# --- prompt + toast + note
	prompt_label = Prompt.new()
	prompt_label.font = font
	_at(prompt_label, 340, 470, 600, 44)
	root.add_child(prompt_label)
	toast = _label(20, Color(1, 1, 0.85))
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_at(toast, 240, 130, 800, 30)
	root.add_child(toast)
	note = PanelContainer.new()
	var nsb := StyleBoxFlat.new()
	nsb.bg_color = Color(0.05, 0.045, 0.04, 0.9)
	nsb.border_color = Color(0.62, 0.55, 0.38)
	nsb.set_border_width_all(2)
	nsb.set_content_margin_all(22)
	note.add_theme_stylebox_override("panel", nsb)
	var nvb := VBoxContainer.new()
	nvb.add_theme_constant_override("separation", 10)
	note.add_child(nvb)
	note_title = _label(22, Color(0.95, 0.35, 0.3))
	nvb.add_child(note_title)
	var sep := ColorRect.new()
	sep.color = Color(0.62, 0.55, 0.38, 0.6)
	sep.custom_minimum_size = Vector2(0, 2)
	nvb.add_child(sep)
	note_body = _label(19, Color(0.9, 0.86, 0.75))
	note_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note_body.custom_minimum_size = Vector2(640, 0)
	nvb.add_child(note_body)
	_at(note, 320, 190)
	note.visible = false
	root.add_child(note)

	# --- drive widgets
	drive = Control.new()
	drive.set_anchors_preset(Control.PRESET_FULL_RECT)
	drive.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drive.visible = false
	root.add_child(drive)
	speed_label = _label(56, Color(1, 0.85, 0.5))
	speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_at(speed_label, 1010, 594, 150, 70)
	drive.add_child(speed_label)
	var kmh := _label(16, Color(1, 0.7, 0.3))
	kmh.text = "KM/H"
	_at(kmh, 1168, 636)
	drive.add_child(kmh)
	dist_label = _label(15, Color(0.85, 0.85, 0.8))
	_at(dist_label, 1010, 566)
	drive.add_child(dist_label)
	dist_bar = DistBar.new()
	_at(dist_bar, 1010, 676, 200, 16)
	drive.add_child(dist_bar)

	# --- end screen
	overlay = ColorRect.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.color = Color(0, 0, 0, 0.0)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.visible = false
	root.add_child(overlay)
	overlay_title = _label(72, Color(0.85, 0.1, 0.1))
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
	set_mode(mode)

# ------------------------------------------------------------------ public API
func set_mode(m: String) -> void:
	mode = m
	if foot:
		foot.visible = (m == "foot")
		drive.visible = (m == "drive")

## Multi-line text with a long duration becomes a document panel (first line = title);
## anything else is a short toast.
func say(text: String, secs := 4.0) -> void:
	if text.contains("\n") and secs >= 6.0:
		var parts := text.split("\n", true, 1)
		note_title.text = parts[0]
		note_body.text = parts[1]
		note_chars = 0.0
		note_body.visible_characters = 0
		note_t = secs
		note.visible = true
		note.modulate.a = 1.0
	else:
		toast.text = text.replace("\n", "  ·  ")
		toast_t = secs
		toast.modulate.a = 1.0

func show_end(title: String, sub: String, col: Color) -> void:
	overlay.visible = true
	overlay.color = Color(0, 0, 0, 0.78)
	overlay_title.text = title
	overlay_title.add_theme_color_override("font_color", col)
	overlay_sub.text = sub

# ------------------------------------------------------------------ per-frame update
func _process(delta: float) -> void:
	if main == null or main.player == null:
		return
	var p = main.player
	var t := Time.get_ticks_msec() / 1000.0
	var foot_mode := mode == "foot"
	# viewfinder
	var secs := int(t)
	time_label.text = "%02d:%02d:%02d" % [secs / 3600, (secs / 60) % 60, secs % 60]
	(rec_dot as Dot).modulate.a = 1.0 if int(t * 1.6) % 2 == 0 else 0.25
	nv_label.visible = p.nv_on
	nv_label.modulate.a = 0.6 + 0.4 * sin(t * 5.0)
	(battery_w as Battery).value = p.battery / 100.0
	(battery_w as Battery).blink = int(t * 3.0) % 2 == 0
	battery_w.queue_redraw()
	nv_tint.visible = p.nv_on and foot_mode
	nv_frame.visible = p.nv_on and foot_mode
	frame_w.visible = not p.nv_on
	vignette.modulate.a = 0.5 if p.nv_on else 0.8
	# pages
	var total = main.get("docs_total")
	if total != null and total > 0 and foot_mode:
		pages_w.visible = true
		(pages_w as Pages).found = main.docs_found
		(pages_w as Pages).total = total
		pages_w.queue_redraw()
		obj_panel.position.y = 154
	else:
		pages_w.visible = false
		obj_panel.position.y = 118 if foot_mode else 40
	var otxt: String = main.objective_text().replace("OBJECTIVE: ", "")
	obj_panel.visible = otxt != ""
	if obj_text.text != otxt:
		obj_text.text = otxt
	# vitals: health shows when hurt, stamina ring when running
	var hurt_a := clampf(1.0 - p.health / 100.0, 0.0, 1.0)
	var flash_a := clampf(1.0 - p.since_hurt * 0.8, 0.0, 1.0) * 0.8
	blood.modulate.a = clampf(hurt_a * 1.1 + flash_a, 0.0, 1.0)
	var want_h := 1.0 if (p.health < 99.0 or p.since_hurt < 5.0) else 0.0
	health_alpha = move_toward(health_alpha, want_h, delta * 3.0)
	health_w.modulate.a = health_alpha
	(health_w as Vital).value = p.health / 100.0
	health_w.queue_redraw()
	var want_s := 1.0 if (p.stamina < 99.0 or p.exhausted) else 0.0
	stam_alpha = move_toward(stam_alpha, want_s, delta * 4.0)
	stamina_w.modulate.a = stam_alpha
	(stamina_w as Ring).value = p.stamina / 100.0
	(stamina_w as Ring).col = Color(1, 0.3, 0.25, 0.9) if p.exhausted else Color(1, 1, 1, 0.8)
	stamina_w.queue_redraw()
	# danger
	danger_w.visible = main.chasers() > 0 and not p.dead and foot_mode
	if danger_w.visible:
		danger_w.modulate.a = 0.55 + 0.45 * sin(t * 8.0)
	# toast / note
	if toast_t > 0.0:
		toast_t -= delta
		toast.modulate.a = clampf(toast_t, 0.0, 1.0)
		if toast_t <= 0.0:
			toast.text = ""
	if note_t > 0.0:
		note_t -= delta
		note_chars += delta * 60.0
		note_body.visible_characters = int(note_chars)
		note.modulate.a = clampf(note_t, 0.0, 1.0)
		if note_t <= 0.0:
			note.visible = false
	# drive widgets
	if mode == "drive" and main.has_method("drive_info"):
		# on phones the pedals own the bottom-right, so the speedometer moves to the top-right
		var top := TouchInput.active
		speed_label.position = Vector2(1010, 70 if top else 594)
		(speed_label.get_parent().get_child(speed_label.get_index() + 1) as Control).position = Vector2(1168, 112 if top else 636)
		dist_label.position = Vector2(1010, 42 if top else 566)
		dist_bar.position = Vector2(1010, 150 if top else 676)
		var d: Dictionary = main.drive_info()
		speed_label.text = "%d" % int(d["speed"])
		dist_label.text = "ESTATE  %d m" % int(d["remaining"])
		(dist_bar as DistBar).frac = 1.0 - d["remaining"] / maxf(d["total"], 1.0)
		dist_bar.queue_redraw()
