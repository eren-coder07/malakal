extends Node3D
## Ceiling lamp; optionally flickers.
@export var flicker := false
@export var base_energy := 1.6
var off := 0.0
@onready var light: OmniLight3D = $Light

func _process(delta: float) -> void:
	if not flicker:
		return
	if off > 0.0:
		off -= delta
		light.light_energy = base_energy * randf_range(0.0, 0.25)
	else:
		light.light_energy = base_energy * randf_range(0.9, 1.05)
		if randf() < 0.012:
			off = randf_range(0.08, 0.5)
