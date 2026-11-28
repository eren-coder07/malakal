extends CanvasLayer
## Autoload "TouchInput": on-screen controls for phones/tablets.
##   foot : left virtual stick (move) · drag anywhere on the right to look · USE / RUN / SNEAK /
##          flashlight / night-vision / pause buttons
##   drive: steer left/right, gas, brake, USE (get out), pause
##   end  : RETRY / MENU after dying
## Multi-touch; buttons inject the same key events the keyboard produces, analog values are read
## by player.gd / car.gd.  Active automatically on Android/iOS, or with the --touch argument.

var active := false
var move := Vector2.ZERO        # same convention as the keyboard: x right, y back (forward = -1)
var sprint := false
var crouch := false
var gas := 0.0
var brake := 0.0
var steer := 0.0                # +1 = left (matches the A key)
var look_acc := Vector2.ZERO

const STICK_R := 100.0
var fingers := {}               # finger index -> {role, id}
var stick_finger := -1
var stick_base := Vector2.ZERO
var stick_knob := Vector2.ZERO
var mode := "none"
var force := false
var ui: Control
var tex_flash: Texture2D
var tex_cam: Texture2D
var size_now := Vector2(1280, 720)

func _ready() -> void:
	layer = 70
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a == "--touch":
			force = true
	tex_flash = load("res://assets/ui/visible_on.webp")
	tex_cam = load("res://assets/ui/watch_status.webp")
	ui = Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.draw.connect(_draw_ui)
	add_child(ui)
	Settings.changed.connect(_refresh_active)
	_refresh_active()

func _refresh_active() -> void:
	var m := int(Settings.v.get("touch", 0))
	active = m == 1 or (m == 0 and (OS.has_feature("mobile") or force))
	if not active:
		_clear()

func _mode() -> String:
	if not active:
		return "none"
	var sc := get_tree().current_scene
	if sc == null or not sc.has_method("touch_mode"):
		return "none"
	if get_tree().paused:
		return "none"
	return sc.touch_mode()

func _process(_d: float) -> void:
	var m := _mode()
	if m != mode:
		mode = m
		_clear()
	visible = active and mode != "none"
	size_now = get_viewport().get_visible_rect().size
	if visible:
		ui.queue_redraw()

func _clear() -> void:
	fingers.clear()
	stick_finger = -1
	move = Vector2.ZERO
	sprint = false
	gas = 0.0
	brake = 0.0
	steer = 0.0
	look_acc = Vector2.ZERO

func consume_look() -> Vector2:
	var l := look_acc * 0.0042 * float(Settings.v.get("touch_sens", 1.0))
	look_acc = Vector2.ZERO
	return l

# ------------------------------------------------------------------ layout
func buttons() -> Array:
	var W := size_now.x
	var H := size_now.y
	match mode:
		"foot":
			return [
				{"id": "use", "pos": Vector2(W - 118, H - 150), "r": 56.0, "label": "USE"},
				{"id": "run", "pos": Vector2(W - 252, H - 92), "r": 46.0, "label": "RUN"},
				{"id": "crouch", "pos": Vector2(W - 262, H - 214), "r": 42.0, "label": "SNEAK"},
				{"id": "flash", "pos": Vector2(W - 120, H - 292), "r": 38.0, "icon": "flash"},
				{"id": "nv", "pos": Vector2(W - 226, H - 336), "r": 38.0, "icon": "cam"},
				{"id": "pause", "pos": Vector2(W - 56, 170), "r": 26.0, "icon": "pause"},
			]
		"drive":
			return [
				{"id": "gas", "pos": Vector2(W - 120, H - 130), "r": 64.0, "label": "GAS"},
				{"id": "brake", "pos": Vector2(W - 268, H - 98), "r": 50.0, "label": "BRAKE"},
				{"id": "left", "pos": Vector2(150, H - 118), "r": 58.0, "icon": "left"},
				{"id": "right", "pos": Vector2(330, H - 118), "r": 58.0, "icon": "right"},
				{"id": "use", "pos": Vector2(W - 120, H - 272), "r": 46.0, "label": "OUT"},
				{"id": "pause", "pos": Vector2(W - 56, 232), "r": 26.0, "icon": "pause"},
			]
		"end":
			return [
				{"id": "retry", "pos": Vector2(W * 0.5 - 140, H * 0.72), "r": 64.0, "label": "RETRY"},
				{"id": "menu", "pos": Vector2(W * 0.5 + 140, H * 0.72), "r": 64.0, "label": "MENU"},
			]
	return []

func button_center(id: String) -> Vector2:
	for b in buttons():
		if b["id"] == id:
			return b["pos"]
	return Vector2(-999, -999)

func _hit_button(p: Vector2) -> String:
	for b in buttons():
		if p.distance_to(b["pos"]) <= float(b["r"]) + 12.0:
			return b["id"]
	return ""

# ------------------------------------------------------------------ input
func _input(e: InputEvent) -> void:
	if not active or mode == "none":
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			_press(e.index, e.position)
		else:
			_release(e.index)
		get_viewport().set_input_as_handled()
	elif e is InputEventScreenDrag:
		_drag(e.index, e.position, e.relative)
		get_viewport().set_input_as_handled()

func _press(idx: int, p: Vector2) -> void:
	var id := _hit_button(p)
	if id != "":
		fingers[idx] = {"role": "btn", "id": id}
		_button_down(id)
		_recompute()
		return
	if mode == "foot" and p.x < size_now.x * 0.42 and p.y > size_now.y * 0.25 and stick_finger == -1:
		stick_finger = idx
		stick_base = p
		stick_knob = p
		fingers[idx] = {"role": "stick"}
		return
	fingers[idx] = {"role": "look"}

func _drag(idx: int, p: Vector2, rel: Vector2) -> void:
	if not fingers.has(idx):
		return
	match fingers[idx]["role"]:
		"stick":
			var d := p - stick_base
			if d.length() > STICK_R:
				stick_base += d.normalized() * (d.length() - STICK_R)   # base follows the thumb
				d = p - stick_base
			stick_knob = p
			var v := d / STICK_R
			if v.length() < 0.14:
				v = Vector2.ZERO
			move = v.limit_length(1.0)
			sprint_from_stick(v)
		"look":
			look_acc += rel

func sprint_from_stick(_v: Vector2) -> void:
	pass

func _release(idx: int) -> void:
	if not fingers.has(idx):
		return
	var f: Dictionary = fingers[idx]
	fingers.erase(idx)
	if f["role"] == "stick":
		stick_finger = -1
		move = Vector2.ZERO
	_recompute()

func _recompute() -> void:
	var held := {}
	for f in fingers.values():
		if f["role"] == "btn":
			held[f["id"]] = true
	sprint = held.has("run")
	gas = 1.0 if held.has("gas") else 0.0
	brake = 1.0 if held.has("brake") else 0.0
	steer = (1.0 if held.has("left") else 0.0) - (1.0 if held.has("right") else 0.0)

func _button_down(id: String) -> void:
	match id:
		"use": _tap(KEY_E)
		"flash": _tap(KEY_F)
		"nv": _tap(KEY_N)
		"pause": _tap(KEY_ESCAPE)
		"retry": _tap(KEY_R)
		"menu": _tap(KEY_M)
		"crouch": crouch = not crouch

func _tap(key: Key) -> void:
	var down := InputEventKey.new()
	down.keycode = key
	down.physical_keycode = key
	down.pressed = true
	Input.parse_input_event(down)
	var up := InputEventKey.new()
	up.keycode = key
	up.physical_keycode = key
	up.pressed = false
	get_tree().create_timer(0.06, true, false, true).timeout.connect(func(): Input.parse_input_event(up))

# ------------------------------------------------------------------ drawing
func _draw_ui() -> void:
	var a := float(Settings.v.get("touch_opacity", 0.6))
	var font := ThemeDB.fallback_font
	var pressed := {}
	for f in fingers.values():
		if f["role"] == "btn":
			pressed[f["id"]] = true
	# joystick
	if mode == "foot":
		var base := stick_base if stick_finger != -1 else Vector2(180, size_now.y - 170)
		var knob := stick_knob if stick_finger != -1 else base
		ui.draw_circle(base, STICK_R, Color(0, 0, 0, 0.28 * a))
		ui.draw_arc(base, STICK_R, 0, TAU, 48, Color(1, 1, 1, 0.55 * a), 3.0)
		ui.draw_circle(knob, 44.0, Color(1, 1, 1, (0.45 if stick_finger != -1 else 0.25) * a))
		if stick_finger == -1:
			ui.draw_string(font, base + Vector2(-60, 8), "MOVE", HORIZONTAL_ALIGNMENT_CENTER, 120, 18, Color(1, 1, 1, 0.5 * a))
	for b in buttons():
		var p: Vector2 = b["pos"]
		var r: float = b["r"]
		var on: bool = pressed.has(b["id"]) or (b["id"] == "crouch" and crouch)
		ui.draw_circle(p, r, Color(0.05, 0.0, 0.0, (0.55 if on else 0.32) * a) if not on else Color(0.55, 0.05, 0.05, 0.75 * a))
		ui.draw_arc(p, r, 0, TAU, 40, Color(1, 1, 1, (0.9 if on else 0.6) * a), 3.0)
		match b.get("icon", ""):
			"flash":
				ui.draw_texture_rect(tex_flash, Rect2(p - Vector2(24, 24), Vector2(48, 48)), false, Color(1, 1, 1, 0.9 * a))
			"cam":
				ui.draw_texture_rect(tex_cam, Rect2(p - Vector2(24, 24), Vector2(48, 48)), false, Color(0.5, 1, 0.6, 0.95 * a))
			"pause":
				ui.draw_rect(Rect2(p + Vector2(-9, -11), Vector2(6, 22)), Color(1, 1, 1, 0.9 * a))
				ui.draw_rect(Rect2(p + Vector2(3, -11), Vector2(6, 22)), Color(1, 1, 1, 0.9 * a))
			"left":
				ui.draw_colored_polygon(PackedVector2Array([p + Vector2(-22, 0), p + Vector2(14, -26), p + Vector2(14, 26)]), Color(1, 1, 1, 0.9 * a))
			"right":
				ui.draw_colored_polygon(PackedVector2Array([p + Vector2(22, 0), p + Vector2(-14, -26), p + Vector2(-14, 26)]), Color(1, 1, 1, 0.9 * a))
			_:
				var fs := 22 if r > 50.0 else 17
				ui.draw_string(font, p + Vector2(-r, fs * 0.36), b["label"], HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, fs, Color(1, 1, 1, 0.95 * a))
