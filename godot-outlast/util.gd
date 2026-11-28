class_name Util
extends RefCounted

## Merged AABB of every MeshInstance3D under `n`, in n's local space.
static func aabb_of(n: Node3D) -> AABB:
	var result := AABB()
	var first := true
	for mi in _meshes(n):
		var xf: Transform3D = _rel_xf(mi, n)
		var b: AABB = xf * mi.get_aabb()
		if first:
			result = b
			first = false
		else:
			result = result.merge(b)
	return result

static func _meshes(n: Node) -> Array:
	var out: Array = []
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		out.append_array(_meshes(c))
	return out

static func _rel_xf(node: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != root:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

static func no_shadow(n: Node) -> void:
	for mi in _meshes(n):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
