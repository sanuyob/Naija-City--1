extends RefCounted
class_name Batcher
## Merges still scenery into one mesh per material and map cell, so a phone
## issues a few hundred draw calls instead of thousands.

static func merge(root: Node3D, skip: Array = [], cell := 48.0) -> int:
	var groups := {}
	var merged: Array[MeshInstance3D] = []
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		if instance.mesh == null or instance.skeleton != NodePath("") and instance.skin != null:
			continue
		if not instance.visible or skip.any(func(n): return n == instance or n.is_ancestor_of(instance)):
			continue
		var at := root.global_transform.affine_inverse() * instance.global_transform
		var key_cell := Vector2i(floori(at.origin.x / cell), floori(at.origin.z / cell))
		for surface in instance.mesh.get_surface_count():
			var material := instance.get_active_material(surface)
			if material == null:
				continue
			var key := [material, key_cell, instance.cast_shadow]
			if not groups.has(key):
				var tool := SurfaceTool.new()
				groups[key] = tool
			groups[key].append_from(instance.mesh, surface, at)
		merged.append(instance)
	for key in groups:
		var batch := MeshInstance3D.new()
		batch.name = "Batch"
		batch.mesh = groups[key].commit()
		batch.material_override = key[0]
		batch.cast_shadow = key[2]
		root.add_child(batch, true)
	for instance in merged:
		# Children (collision, labels) must outlive the mesh they hang from.
		if instance.get_child_count() == 0:
			instance.get_parent().remove_child(instance)
			instance.queue_free()
		else:
			instance.mesh = null
	return groups.size()

## One mesh from several coloured primitives: parts are [mesh, transform, colour].
static func paint(parts: Array) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	for part in parts:
		var arrays: Array = (part[0] as PrimitiveMesh).get_mesh_arrays()
		var at: Transform3D = part[1]
		var turn := at.basis.inverse().transposed()
		var first := vertices.size()
		for v in arrays[Mesh.ARRAY_VERTEX]:
			vertices.append(at * v)
			colours.append(part[2])
		for n in arrays[Mesh.ARRAY_NORMAL]:
			normals.append((turn * n).normalized())
		for i in arrays[Mesh.ARRAY_INDEX]:
			indices.append(first + i)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = vertices
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_COLOR] = colours
	out[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	return mesh

static var _painted: Dictionary = {}

static func painted_material(roughness := 0.8, metallic := 0.0) -> StandardMaterial3D:
	var key := Vector2(roughness, metallic)
	if not _painted.has(key):
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = true
		material.roughness = roughness
		material.metallic = metallic
		_painted[key] = material
	return _painted[key]
