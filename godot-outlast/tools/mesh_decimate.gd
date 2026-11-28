class_name MeshDecimate
extends RefCounted
## Phone-build mesh simplification: repeatedly applies Godot's meshoptimizer-based LOD generator
## and keeps the lowest LOD, compacting vertices, until each surface reaches its triangle budget.
## Skinned meshes are left alone.

static func tri_count(arrays: Array) -> int:
	var idx = arrays[Mesh.ARRAY_INDEX]
	if idx != null and idx.size() > 0:
		return idx.size() / 3
	return (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3

static func decimate_surface(arrays: Array, target: int) -> Array:
	var cur := arrays
	for pass_i in 5:
		var tris := tri_count(cur)
		if tris <= target or cur[Mesh.ARRAY_INDEX] == null:
			break
		var im := ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, cur, [], {}, null, "s")
		im.generate_lods(25.0, 60.0, [])
		var lc := im.get_surface_lod_count(0)
		if lc == 0:
			break
		# highest-quality LOD that fits the budget; otherwise the lowest one and go again
		var pick := lc - 1
		for l in lc:
			if im.get_surface_lod_indices(0, l).size() / 3 <= target:
				pick = l
				break
		var idx := im.get_surface_lod_indices(0, pick)
		if idx.size() / 3 >= int(tris * 0.9):
			break
		cur = _compact(cur, idx)
	return cur

static func _compact(arr: Array, idx: PackedInt32Array) -> Array:
	var remap := {}
	var order: Array[int] = []
	var ni := PackedInt32Array()
	ni.resize(idx.size())
	for k in idx.size():
		var o := idx[k]
		if not remap.has(o):
			remap[o] = order.size()
			order.append(o)
		ni[k] = remap[o]
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nv := PackedVector3Array()
	for o in order:
		nv.append(v[o])
	out[Mesh.ARRAY_VERTEX] = nv
	if arr[Mesh.ARRAY_NORMAL] != null:
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var nn := PackedVector3Array()
		for o in order:
			nn.append(n[o])
		out[Mesh.ARRAY_NORMAL] = nn
	if arr[Mesh.ARRAY_TANGENT] != null:
		var t: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT]
		var nt := PackedFloat32Array()
		for o in order:
			for c in 4:
				nt.append(t[o * 4 + c])
		out[Mesh.ARRAY_TANGENT] = nt
	if arr[Mesh.ARRAY_COLOR] != null:
		var cc: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		var nc := PackedColorArray()
		for o in order:
			nc.append(cc[o])
		out[Mesh.ARRAY_COLOR] = nc
	for slot in [Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		if arr[slot] != null:
			var u: PackedVector2Array = arr[slot]
			var nu := PackedVector2Array()
			for o in order:
				nu.append(u[o])
			out[slot] = nu
	out[Mesh.ARRAY_INDEX] = ni
	return out

## Returns a decimated copy of `mesh`, or `mesh` itself if it is small or skinned.
static func decimate_mesh(mesh: ArrayMesh, budget: int) -> ArrayMesh:
	var total := 0
	for i in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(i)
		if a[Mesh.ARRAY_BONES] != null:
			return mesh
		total += tri_count(a)
	if total <= budget:
		return mesh
	var out := ArrayMesh.new()
	for i in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(i)
		var share := maxi(150, int(float(budget) * float(tri_count(a)) / float(total)))
		var d := decimate_surface(a, share)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, d)
		out.surface_set_material(out.get_surface_count() - 1, mesh.surface_get_material(i))
		out.surface_set_name(out.get_surface_count() - 1, mesh.surface_get_name(i))
	return out
