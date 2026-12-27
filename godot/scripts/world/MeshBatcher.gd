class_name MeshBatcher
extends RefCounted

## Lightweight static Box batcher for mobile GLES3 performance.
## Merges hundreds of decorative architectural boxes into 1 ArrayMesh draw call
## per Material with exact Godot BoxMesh winding and non-stretched world-scale UVs.

var _buckets: Dictionary = {} # Material -> { "verts": PackedVector3Array, "normals": PackedVector3Array, "uvs": PackedVector2Array }
static var _unit_verts: PackedVector3Array
static var _unit_normals: PackedVector3Array
static var _unit_indices: PackedInt32Array
static var _init_done := false


static func _ensure_unit_box() -> void:
	if _init_done:
		return
	_init_done = true
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	var arr := bm.get_mesh_arrays()
	_unit_verts = arr[Mesh.ARRAY_VERTEX]
	_unit_normals = arr[Mesh.ARRAY_NORMAL]
	_unit_indices = arr[Mesh.ARRAY_INDEX]


func add_box(size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO, uv_scale: float = 1.0) -> void:
	_ensure_unit_box()
	if not _buckets.has(mat):
		_buckets[mat] = {
			"verts": PackedVector3Array(),
			"normals": PackedVector3Array(),
			"uvs": PackedVector2Array(),
		}
	var bucket: Dictionary = _buckets[mat]
	var verts: PackedVector3Array = bucket["verts"]
	var normals: PackedVector3Array = bucket["normals"]
	var uvs: PackedVector2Array = bucket["uvs"]

	var rot_basis := Basis.from_euler(rot) if rot != Vector3.ZERO else Basis.IDENTITY
	var basis_s := rot_basis.scaled_local(size)
	var xform := Transform3D(basis_s, pos)

	for idx in _unit_indices:
		var lv := _unit_verts[idx]
		var ln := _unit_normals[idx]
		var wp := xform * lv
		var wn := (rot_basis * ln).normalized()
		verts.append(wp)
		normals.append(wn)
		# World-aligned planar UVs prevent brick/stucco stretching across thin piers & spandrels
		if absf(ln.x) > 0.5:
			uvs.append(Vector2(wp.z * uv_scale, wp.y * uv_scale))
		elif absf(ln.y) > 0.5:
			uvs.append(Vector2(wp.x * uv_scale, wp.z * uv_scale))
		else:
			uvs.append(Vector2(wp.x * uv_scale, wp.y * uv_scale))

	bucket["verts"] = verts
	bucket["normals"] = normals
	bucket["uvs"] = uvs


func build_into(parent: Node3D, cast_shadow: GeometryInstance3D.ShadowCastingSetting = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF) -> int:
	var mesh_count := 0
	for mat in _buckets.keys():
		var bucket: Dictionary = _buckets[mat]
		var verts: PackedVector3Array = bucket["verts"]
		if verts.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = bucket["normals"]
		arrays[Mesh.ARRAY_TEX_UV] = bucket["uvs"]
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mi := MeshInstance3D.new()
		mi.mesh = am
		mi.material_override = mat
		mi.cast_shadow = cast_shadow
		parent.add_child(mi)
		mesh_count += 1
	_buckets.clear()
	return mesh_count
