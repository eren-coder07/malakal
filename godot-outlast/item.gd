extends Node3D
## Pickup placed in the level scene. kind: doc / battery / medkit
@export_enum("doc", "battery", "medkit") var kind := "doc"
var taken := false

func _ready() -> void:
	add_to_group("items")

func _process(delta: float) -> void:
	if kind == "doc" and not taken:
		rotation.y += delta * 0.8

func take() -> void:
	taken = true
	visible = false
