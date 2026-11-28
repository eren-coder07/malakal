extends Node3D
## Ceiling lamp: optional flicker, power on/off (blackout event) and a quiet 3D buzz.
@export var flicker := false
@export var base_energy := 1.6
var off := 0.0
var powered := true
var buzz: AudioStreamPlayer3D
@onready var light: OmniLight3D = $Light

func _ready() -> void:
	buzz = AudioStreamPlayer3D.new()
	buzz.stream = Sfx.stream("lamp_buzz", true)
	buzz.volume_db = -24.0
	buzz.unit_size = 3.0
	buzz.max_distance = 16.0
	buzz.bus = "Ambience"
	add_child(buzz)
	buzz.play()

func set_power(on: bool) -> void:
	powered = on
	light.visible = on
	buzz.stream_paused = not on

func _process(delta: float) -> void:
	if not powered or not flicker:
		return
	if off > 0.0:
		off -= delta
		light.light_energy = base_energy * randf_range(0.0, 0.25)
		buzz.volume_db = -34.0
	else:
		light.light_energy = base_energy * randf_range(0.9, 1.05)
		buzz.volume_db = -24.0
		if randf() < 0.012:
			off = randf_range(0.08, 0.5)
