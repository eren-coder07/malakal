class_name UITheme
extends RefCounted
## Shared dark horror UI theme (flat boxes, blood-red accents).

static func make() -> Theme:
	var th := Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["DejaVu Sans Mono", "Liberation Mono", "monospace"])
	th.default_font = font
	th.default_font_size = 20
	th.set_color("font_color", "Label", Color(0.88, 0.88, 0.84))
	var normal := _box(Color(0.05, 0.05, 0.05, 0.0), Color(0.6, 0.6, 0.6, 0.0))
	var hover := _box(Color(0.35, 0.03, 0.03, 0.85), Color(0.8, 0.1, 0.1, 1.0))
	var press := _box(Color(0.55, 0.05, 0.05, 0.95), Color(1.0, 0.2, 0.2, 1.0))
	for k in ["Button", "OptionButton", "CheckButton", "CheckBox"]:
		th.set_stylebox("normal", k, _box(Color(0.06, 0.06, 0.06, 0.75), Color(0.35, 0.35, 0.35, 1.0)) if k == "OptionButton" else normal)
		th.set_stylebox("hover", k, hover)
		th.set_stylebox("pressed", k, press)
		th.set_stylebox("focus", k, hover)
		th.set_color("font_color", k, Color(0.9, 0.9, 0.85))
		th.set_color("font_hover_color", k, Color(1, 1, 1))
	th.set_stylebox("panel", "PanelContainer", _box(Color(0.03, 0.03, 0.03, 0.92), Color(0.5, 0.05, 0.05, 1.0), 2))
	th.set_stylebox("panel", "Panel", _box(Color(0.03, 0.03, 0.03, 0.92), Color(0.5, 0.05, 0.05, 1.0), 2))
	var slider_bg := StyleBoxFlat.new()
	slider_bg.bg_color = Color(0.15, 0.15, 0.15)
	slider_bg.content_margin_top = 4
	slider_bg.content_margin_bottom = 4
	var slider_fill := StyleBoxFlat.new()
	slider_fill.bg_color = Color(0.7, 0.08, 0.08)
	slider_fill.content_margin_top = 4
	slider_fill.content_margin_bottom = 4
	th.set_stylebox("slider", "HSlider", slider_bg)
	th.set_stylebox("grabber_area", "HSlider", slider_fill)
	th.set_stylebox("grabber_area_highlight", "HSlider", slider_fill)
	return th

static func _box(bg: Color, border: Color, bw := 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s
