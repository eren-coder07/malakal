extends Node
## Autoload "Sfx": loads the synthesised WAVs, plays one-shots / 3D sounds / loops.

var cache := {}

func stream(nm: String, loop := false) -> AudioStream:
	var key := nm + ("_loop" if loop else "")
	if cache.has(key):
		return cache[key]
	var base = load("res://assets/audio/%s.wav" % nm)
	if base == null:
		push_warning("missing sound " + nm)
		return null
	var s: AudioStreamWAV = (base as AudioStreamWAV).duplicate()
	if loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = s.data.size() / 2
	cache[key] = s
	return s

func play(nm: String, vol_db := 0.0, pitch := 1.0, bus := "SFX") -> AudioStreamPlayer:
	var s := stream(nm)
	if s == null:
		return null
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = vol_db
	p.pitch_scale = pitch
	p.bus = bus
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
	return p

func play3d(nm: String, pos: Vector3, vol_db := 0.0, pitch := 1.0, unit := 8.0, bus := "SFX") -> AudioStreamPlayer3D:
	var s := stream(nm)
	var root: Node = get_tree().get_first_node_in_group("world3d")
	if root == null:
		root = get_tree().current_scene
	if s == null or root == null:
		return null
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.volume_db = vol_db
	p.pitch_scale = pitch
	p.unit_size = unit
	p.max_distance = unit * 14.0
	p.bus = bus
	root.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()
	return p

## Persistent looping non-positional player; caller owns it (free it when done).
func loop(nm: String, vol_db := 0.0, bus := "Ambience", autoplay := true) -> AudioStreamPlayer:
	## Parented to the running scene, so it is freed automatically on scene change / reload.
	var p := AudioStreamPlayer.new()
	p.stream = stream(nm, true)
	p.volume_db = vol_db
	p.bus = bus
	p.process_mode = Node.PROCESS_MODE_PAUSABLE
	var host: Node = get_tree().current_scene
	if host == null:
		host = self
	p.autoplay = autoplay
	host.add_child.call_deferred(p)
	return p

func stop_all_loops() -> void:
	for c in get_children():
		if c is AudioStreamPlayer and (c as AudioStreamPlayer).stream is AudioStreamWAV and (c as AudioStreamPlayer).stream.loop_mode != 0:
			c.queue_free()
