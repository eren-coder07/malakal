extends Control
## Story / cutscene card screen. Game.story_id selects the cards ("intro" or "ending").

const CARDS := {
	"intro": [
		["NOVEMBER 14, 1987\nHOLLOW COUNTY", 4.5],
		["Hollowbrook Sanatorium closed its doors in 1979.\n\nOfficially, every patient was transferred.\nOfficially.", 7.0],
		["Three weeks ago an envelope arrived at your apartment.\nNo return address.\nInside: an iron key, a hand-drawn map, and one line.\n\n\"They never left. Bring a camera.\"", 9.0],
		["You are ELIAS CRANE.\nFreelance journalist.\nHalf a tank of gas, one camcorder, one good battery.\n\nThe county road is closed past Mile Marker 9.\nYou are going anyway.", 9.0],
	],
	"ending": [
		["You burst through the east gate into the rain.\nThe iron doors slam shut behind you.\nThe inmates do not follow. They watch from the windows.", 8.0],
		["The tape is still recording.\n\nWhoever mailed you the key never shows up.\nWhoever mailed you the key was already inside.", 8.0],
		["HOLLOWBROOK\n\nEND OF CHAPTER ONE", 5.0],
		["CREDITS\n\nDesign, code, scenes & procedural audio — built with Godot 4.3\nCharacter models — Red Barrels' Outlast (rips by devilsnake88 / p3dm.ru)\nUI art — outlasttrialsstats.com\nProps, trees, textures — Poly Haven (CC0)\n\nPersonal-use fan project. Not affiliated with Red Barrels.", 11.0],
	],
}

var label: Label
var hint: Label
var cards: Array
var idx := 0
var shown := 0.0
var timer := 0.0
var card_secs := 6.0
var done := false
var drone: AudioStreamPlayer

func _ready() -> void:
	theme = UITheme.make()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var blood := TextureRect.new()
	blood.texture = load("res://assets/ui/vignette_blood_02.webp")
	blood.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	blood.stretch_mode = TextureRect.STRETCH_SCALE
	blood.set_anchors_preset(Control.PRESET_FULL_RECT)
	blood.modulate = Color(1, 1, 1, 0.45)
	add_child(blood)
	label = Label.new()
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.offset_left = 140
	label.offset_right = -140
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 28)
	add_child(label)
	hint = Label.new()
	hint.text = "SPACE / CLICK to continue"
	hint.add_theme_color_override("font_color", Color(0.5, 0.5, 0.5))
	hint.add_theme_font_size_override("font_size", 16)
	hint.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	hint.position = Vector2(1020, 670)
	add_child(hint)
	cards = CARDS[Game.story_id]
	drone = Sfx.loop("ambient_drone", -8.0, "Music")
	Sfx.loop("wind_rain", -16.0, "Ambience")
	_show(0)

func _show(i: int) -> void:
	idx = i
	label.text = cards[i][0]
	card_secs = cards[i][1]
	shown = 0.0
	timer = 0.0
	label.visible_characters = 0
	label.modulate.a = 1.0

func _process(delta: float) -> void:
	if done:
		return
	timer += delta
	shown += delta * 34.0
	label.visible_characters = int(shown)
	if timer > card_secs - 0.8:
		label.modulate.a = clampf((card_secs - timer) / 0.8, 0.0, 1.0)
	if timer >= card_secs:
		_advance()

func _input(e: InputEvent) -> void:
	if done:
		return
	var press: bool = (e is InputEventKey and e.pressed and not e.echo and e.physical_keycode in [KEY_SPACE, KEY_ENTER]) or (e is InputEventMouseButton and e.pressed)
	if e is InputEventKey and e.pressed and e.physical_keycode == KEY_ESCAPE:
		_finish()
		return
	if press:
		if label.visible_ratio < 1.0:
			shown = 9999.0
		else:
			_advance()

func _advance() -> void:
	if idx + 1 < cards.size():
		_show(idx + 1)
	else:
		_finish()

func _finish() -> void:
	if done:
		return
	done = true
	if Game.story_id == "intro":
		Game.goto("outdoor", 1.2)
	else:
		Game.goto("menu", 1.2)
