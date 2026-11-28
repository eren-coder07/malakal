extends SceneTree
## Run in the temp copy by build_android.sh: shrinks the pre-built enemy meshes (*_apose.res).
func _init() -> void:
	var dirs := DirAccess.get_directories_at("res://assets/chars")
	for d in dirs:
		for f in DirAccess.get_files_at("res://assets/chars/" + d):
			if f.ends_with("_apose.res"):
				var p := "res://assets/chars/%s/%s" % [d, f]
				var m: ArrayMesh = load(p)
				var before := 0
				for i in m.get_surface_count():
					before += MeshDecimate.tri_count(m.surface_get_arrays(i))
				var out := MeshDecimate.decimate_mesh(m, 7000)
				var after := 0
				for i in out.get_surface_count():
					after += MeshDecimate.tri_count(out.surface_get_arrays(i))
				ResourceSaver.save(out, p)
				print("decimated ", p.get_file(), " ", before, " -> ", after)
	quit()
