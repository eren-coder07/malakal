@tool
extends EditorScenePostImport
## glTF post-import hook used only by the Android build (tools/build_android.sh sets it as the
## import script for models): shrinks heavy props to a phone-friendly triangle budget.

func _post_import(scene: Node) -> Object:
	_walk(scene)
	return scene

func _walk(n: Node) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh is ArrayMesh:
		var mi := n as MeshInstance3D
		var tris := 0
		for i in mi.mesh.get_surface_count():
			tris += MeshDecimate.tri_count(mi.mesh.surface_get_arrays(i))
		var budget := clampi(int(tris * 0.07), 1200, 5000)
		mi.mesh = MeshDecimate.decimate_mesh(mi.mesh as ArrayMesh, budget)
	for c in n.get_children():
		_walk(c)
