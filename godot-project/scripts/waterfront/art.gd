extends Resource
class_name WaterfrontArt
## The district as it is drawn, small enough to download. Most of it is boxes,
## kept as a corner and a size and made into meshes when the district loads.

## Materials, shared by everything below.
@export var materials: Array[Material] = []
## Pictures, kept compressed, and where they go: [material, slot, picture].
@export var pictures: Array[PackedByteArray] = []
@export var slots: Array = []
## Groups drawn together: {key, kind, interior, boxes: {material: PackedFloat32Array},
## tris: {material: packed}}. See pack() for what packed holds.
@export var groups: Array = []

const FACES := [[Vector3.RIGHT, Vector3.UP, Vector3.BACK], [Vector3.LEFT, Vector3.BACK, Vector3.UP],
	[Vector3.UP, Vector3.BACK, Vector3.RIGHT], [Vector3.DOWN, Vector3.RIGHT, Vector3.BACK],
	[Vector3.BACK, Vector3.RIGHT, Vector3.UP], [Vector3.FORWARD, Vector3.UP, Vector3.RIGHT]]

## Unpacks the pictures on to the materials. Once, before making meshes.
func dress() -> void:
	var made := {}
	for slot: Array in slots:
		if not made.has(slot[2]):
			var image := Image.new()
			if image.load_webp_from_buffer(pictures[slot[2]]) != OK:
				continue
			image.generate_mipmaps()
			made[slot[2]] = ImageTexture.create_from_image(image)
		(materials[slot[0]] as BaseMaterial3D).set_texture(slot[1], made[slot[2]])

## Triangle corners, made small: positions to a millimetre or so within the
## group's own bounds, normals to two bytes, each shared corner kept once.
static func pack(points: PackedVector3Array, normals: PackedVector3Array, uvs: PackedVector2Array) -> Dictionary:
	var box := AABB(points[0], Vector3.ZERO)
	for p in points:
		box = box.expand(p)
	var step := box.size / 65535.0
	for a in 3:
		step[a] = maxf(step[a], 1e-6)
	var seen := {}
	var at := PackedByteArray()
	var facing := PackedByteArray()
	var mapped := PackedByteArray()
	var index := PackedInt32Array()
	index.resize(points.size())
	for i in points.size():
		var q := Vector3i(((points[i] - box.position) / step).round())
		var o := normals[i].normalized().octahedron_encode()
		var n := Vector2i((o * 255.0).round())
		var uv := uvs[i] if not uvs.is_empty() else Vector2.ZERO
		var key := [q, n, uv]
		var id: int = seen.get(key, -1)
		if id < 0:
			id = seen.size()
			seen[key] = id
			var v := at.size()
			at.resize(v + 6)
			for a in 3:
				at.encode_u16(v + a * 2, q[a])
			facing.append(n.x)
			facing.append(n.y)
			if not uvs.is_empty():
				var m := mapped.size()
				mapped.resize(m + 4)
				mapped.encode_half(m, uv.x)
				mapped.encode_half(m + 2, uv.y)
		index[i] = id
	return {"from": box.position, "step": step, "at": at, "facing": facing, "uv": mapped, "index": index}

## Plain materials differ only in colour, so they share one of two, and carry
## the colour on their corners. One draw instead of dozens.
var _plain: Array[StandardMaterial3D] = []

func _bucket(id: int) -> int:
	var m := materials[id] as StandardMaterial3D
	if m == null or m.albedo_texture != null or m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or m.emission_enabled or m.normal_texture != null or m.roughness_texture != null:
		return id
	if _plain.is_empty():
		for metal: float in [0.0, 0.6]:
			var made := StandardMaterial3D.new()
			made.vertex_color_use_as_albedo = true
			made.vertex_color_is_srgb = true
			made.metallic = metal
			made.roughness = 0.45 if metal > 0.0 else 0.85
			_plain.append(made)
	return -2 if m.metallic > 0.4 else -1

## The mesh of one group, a surface a material.
func mesh_of(group: Dictionary) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var buckets := {}
	for id: int in group.boxes.keys() + group.tris.keys():
		var list: Array = buckets.get_or_add(_bucket(id), [])
		if not list.has(id):
			list.append(id)
	for bucket: int in buckets:
		var ids: Array = buckets[bucket]
		var total := 0
		var total_index := 0
		for id: int in ids:
			var n: int = group.boxes.get(id, PackedFloat32Array()).size() / 6
			total += n * 24
			total_index += n * 36
			if group.tris.has(id):
				total += group.tris[id].facing.size() / 2
				total_index += group.tris[id].index.size()
		if total == 0 or total_index == 0:
			continue
		var plain := bucket < 0
		var textured: bool = not plain and materials[bucket] is BaseMaterial3D and (materials[bucket] as BaseMaterial3D).albedo_texture != null
		var verts := PackedVector3Array()
		var normals := PackedVector3Array()
		var uvs := PackedVector2Array()
		var colours := PackedColorArray()
		var index := PackedInt32Array()
		verts.resize(total)
		normals.resize(total)
		if textured:
			uvs.resize(total)
		if plain:
			colours.resize(total)
		index.resize(total_index)
		var v := 0
		var t := 0
		for id: int in ids:
			var first := v
			var boxes: PackedFloat32Array = group.boxes.get(id, PackedFloat32Array())
			for b in boxes.size() / 6:
				var low := Vector3(boxes[b * 6], boxes[b * 6 + 1], boxes[b * 6 + 2])
				var half := Vector3(boxes[b * 6 + 3], boxes[b * 6 + 4], boxes[b * 6 + 5]) * 0.5
				var middle := low + half
				for face: Array in FACES:
					var n: Vector3 = face[0]
					var centre := middle + n * half
					var du: Vector3 = face[1] * half
					var dw: Vector3 = face[2] * half
					verts[v] = centre - du - dw
					verts[v + 1] = centre + du - dw
					verts[v + 2] = centre + du + dw
					verts[v + 3] = centre - du + dw
					for k in 4:
						normals[v + k] = n
						if textured:
							var p := verts[v + k]
							uvs[v + k] = Vector2(p.z, -p.y) if n.x != 0.0 else (Vector2(p.x, p.z) if n.y != 0.0 else Vector2(p.x, -p.y))
					# Clockwise seen from outside is the front.
					index[t] = v
					index[t + 1] = v + 2
					index[t + 2] = v + 1
					index[t + 3] = v
					index[t + 4] = v + 3
					index[t + 5] = v + 2
					v += 4
					t += 6
			if group.tris.has(id):
				var shaped: Dictionary = group.tris[id]
				var from: Vector3 = shaped.from
				var step: Vector3 = shaped.step
				var at: PackedByteArray = shaped.at
				var facing: PackedByteArray = shaped.facing
				var mapped: PackedByteArray = shaped.uv
				var extra := facing.size() / 2
				for i in extra:
					verts[v + i] = from + step * Vector3(at.decode_u16(i * 6), at.decode_u16(i * 6 + 2), at.decode_u16(i * 6 + 4))
					normals[v + i] = Vector3.octahedron_decode(Vector2(facing[i * 2], facing[i * 2 + 1]) / 255.0)
					if textured and not mapped.is_empty():
						uvs[v + i] = Vector2(mapped.decode_half(i * 4), mapped.decode_half(i * 4 + 2))
				var order: PackedInt32Array = shaped.index
				for i in order.size():
					index[t + i] = v + order[i]
				v += extra
				t += order.size()
			if plain:
				var colour: Color = (materials[id] as StandardMaterial3D).albedo_color
				for i in range(first, v):
					colours[i] = colour
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		if textured:
			arrays[Mesh.ARRAY_TEX_UV] = uvs
		if plain:
			arrays[Mesh.ARRAY_COLOR] = colours
		arrays[Mesh.ARRAY_INDEX] = index
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _plain[-1 - bucket] if plain else materials[bucket])
	return mesh
