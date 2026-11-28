extends Node3D
## Ceiling lamp: optional flicker, power on/off (blackout event) and a quiet 3D buzz.
@export var flicker := false
@export var base_energy := 1.6
var off := 0.0
var powered := true
var buzz: AudioStreamPlayer3D
@onready var light: OmniLight3D = $Light

var near := true
var cull_t := 0.0

func _ready() -> void:
	if Settings.lite:
		light.omni_range = 8.0
		return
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
	light.visible = on and near
	if buzz:
		buzz.stream_paused = not on

func _process(delta: float) -> void:
	if not Settings.lite and not near:
		near = true                    # left lite mode: un-cull this lamp
		light.visible = powered
	if Settings.lite:
		# only the lamps near the player actually light things (per-pixel lights are the main GPU cost)
		cull_t -= delta
		if cull_t <= 0.0:
			cull_t = 0.3
			var cam := get_viewport().get_camera_3d()
			if cam == null:
				cam = get_tree().root.get_camera_3d()
			if cam:
				near = global_position.distance_to(cam.global_position) < 15.0
				light.visible = powered and near
	if not powered or not flicker:
		return
	if off > 0.0:
		off -= delta
		light.light_energy = base_energy * randf_range(0.0, 0.25)
		if buzz:
			buzz.volume_db = -34.0
	else:
		light.light_energy = base_energy * randf_range(0.9, 1.05)
		if buzz:
			buzz.volume_db = -24.0
		if randf() < 0.012:
			off = randf_range(0.08, 0.5)
