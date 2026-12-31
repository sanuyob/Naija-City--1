extends SceneTree
## Turns the waterfront art into what the game needs to walk on it: collision,
## doorways cut where the art has a door, stairwell openings in the floors, and
## the positions of stairs and lifts.
##   godot --headless --path . -s tools/build_waterfront.gd

const ART := "res://assets/environment/LagosWaterfront_v41.glb"
const OUT := "res://data/waterfront/layout.res"
const ART_OUT := "res://data/waterfront/art.res"
const CELL := 80.0
const DOOR := Vector2(1.7, 2.45)
## Stair module, inside measure: across, along.
const CORE := Vector2(3.1, 5.2)
## No collision: nothing anyone should be stopped by.
const FLAT := ["Asphalt", "Pavement", "Sidewalk", "Curb", "Kerb", "Gutter", "Drain_Grate", "Manhole", "Parking", "RoadGrid", "Corner_Ramp"]
const SOFT := ["VEG_", "ENV_", "CABLE", "SHOP_SIGN_TEXT", "Cloud", "Water", "Foam", "Wake", "_Text", "Marking"]

var scene: Node3D
var buildings: Array = []
var layout_hidden: PackedStringArray = []

func _init() -> void:
	_run.call_deferred()

## Separate solids in a mesh: [{box, tris: [vertex index triples], surface, simple}]
func pieces(node: MeshInstance3D) -> Array:
	var found: Array = []
	var world := node.global_transform
	for s in node.mesh.get_surface_count():
		var arrays := node.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if index.is_empty():
			index = PackedInt32Array(range(verts.size()))
		var at := PackedVector3Array()
		at.resize(verts.size())
		var id := PackedInt32Array()
		id.resize(verts.size())
		var seen := {}
		for i in verts.size():
			at[i] = world * verts[i]
			var key := Vector3i((at[i] * 500.0).round())
			id[i] = seen.get_or_add(key, seen.size())
		var parent := PackedInt32Array(range(seen.size()))
		var roots := PackedInt32Array()
		roots.resize(3)
		for t in range(0, index.size(), 3):
			for j in 3:
				var k := id[index[t + j]]
				while parent[k] != k:
					parent[k] = parent[parent[k]]
					k = parent[k]
				roots[j] = k
			# Re-read: joining one may move another.
			for j in [1, 2]:
				var a := roots[0]
				while parent[a] != a:
					a = parent[a]
				var b := roots[j]
				while parent[b] != b:
					b = parent[b]
				parent[b] = a
		var groups := {}
		for t in range(0, index.size(), 3):
			var k := id[index[t]]
			while parent[k] != k:
				k = parent[k]
			var piece: Dictionary = groups.get_or_add(k, {"tris": PackedInt32Array(), "surface": s})
			piece.tris.append_array([index[t], index[t + 1], index[t + 2]])
		for piece: Dictionary in groups.values():
			var box := AABB(at[piece.tris[0]], Vector3.ZERO)
			for i: int in piece.tris:
				box = box.expand(at[i])
			var simple: bool = piece.tris.size() == 36
			if simple:
				for i: int in piece.tris:
					for axis in 3:
						if absf(at[i][axis] - box.position[axis]) > 0.004 and absf(at[i][axis] - box.end[axis]) > 0.004:
							simple = false
			piece.box = box
			piece.simple = simple
			piece.arrays = arrays
			found.append(piece)
	return found

## A box with another taken out of it: up to six boxes.
func subtract(box: AABB, cut: AABB) -> Array:
	var hit := box.intersection(cut)
	for axis in 3:
		# A flat panel has no depth to overlap with; being inside is enough.
		if box.size[axis] < 0.005:
			if box.position[axis] <= cut.position[axis] or box.position[axis] >= cut.end[axis]:
				return [box]
		elif hit.size[axis] < 0.005:
			return [box]
	var left: Array = []
	var rest := box
	for axis in 3:
		if hit.position[axis] - rest.position[axis] > 0.005:
			var low := rest
			low.size[axis] = hit.position[axis] - rest.position[axis]
			left.append(low)
		if rest.end[axis] - hit.end[axis] > 0.005:
			var high := rest
			high.position[axis] = hit.end[axis]
			high.size[axis] = rest.end[axis] - hit.end[axis]
			left.append(high)
		rest.position[axis] = hit.position[axis]
		rest.size[axis] = hit.size[axis]
	return left

## The triangles of a shaped piece that do not reach into a hole.
func outside(piece: Dictionary, tris: PackedInt32Array, world: Transform3D, hole: AABB) -> PackedInt32Array:
	if not piece.box.intersects(hole):
		return tris
	var verts: PackedVector3Array = piece.arrays[Mesh.ARRAY_VERTEX]
	var left := PackedInt32Array()
	var inner := hole.grow(-0.02)
	for t in range(0, tris.size(), 3):
		var box := AABB(world * verts[tris[t]], Vector3.ZERO).expand(world * verts[tris[t + 1]]).expand(world * verts[tris[t + 2]])
		if not box.grow(0.001).intersects(inner):
			left.append_array([tris[t], tris[t + 1], tris[t + 2]])
	return left

## A polygon of [point, normal, uv] corners cut at a plane: the part on one side.
static func _side(poly: Array, axis: int, at: float, above: bool) -> Array:
	var out: Array = []
	for i in poly.size():
		var a: Array = poly[i]
		var b: Array = poly[(i + 1) % poly.size()]
		var da: float = (a[0][axis] - at) * (1.0 if above else -1.0)
		var db: float = (b[0][axis] - at) * (1.0 if above else -1.0)
		if da >= 0.0:
			out.append(a)
		if (da > 0.0 and db < 0.0) or (da < 0.0 and db > 0.0):
			var t := da / (da - db)
			out.append([(a[0] as Vector3).lerp(b[0], t), (a[1] as Vector3).lerp(b[1], t).normalized(), (a[2] as Vector2).lerp(b[2], t)])
	return out

## The holes cut out of a mesh of triangles, exactly: every corner as
## [point, normal, uv], three to a triangle, in world space.
func clip(piece: Dictionary, world: Transform3D, holes: Array) -> Array:
	var a: Array = piece.arrays
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var uvs = a[Mesh.ARRAY_TEX_UV]
	var turn := world.basis.inverse().transposed()
	var polys: Array = []
	for t in range(0, piece.tris.size(), 3):
		var poly: Array = []
		for j in 3:
			var i: int = piece.tris[t + j]
			poly.append([world * verts[i], (turn * normals[i]).normalized(), uvs[i] if uvs != null and not uvs.is_empty() else Vector2.ZERO])
		polys.append(poly)
	for hole: AABB in holes:
		var next: Array = []
		for poly: Array in polys:
			var box := AABB(poly[0][0], Vector3.ZERO)
			for c: Array in poly:
				box = box.expand(c[0])
			if not box.intersects(hole):
				next.append(poly)
				continue
			var rest := poly
			for axis in 3:
				for above in [false, true]:
					if rest.size() < 3:
						break
					var at: float = hole.end[axis] if above else hole.position[axis]
					var kept := _side(rest, axis, at, above)
					if kept.size() >= 3:
						next.append(kept)
					rest = _side(rest, axis, at, not above)
		polys = next
	var out: Array = []
	for poly: Array in polys:
		for i in range(1, poly.size() - 1):
			out.append_array([poly[0], poly[i], poly[i + 1]])
	return out

## The twelve triangles of a box, facing out, as [points, normals].
static func box_faces(box: AABB) -> Array:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	for axis in 3:
		for side in 2:
			var n := Vector3.ZERO
			n[axis] = 1.0 if side else -1.0
			var u := (axis + 1) % 3
			var v := (axis + 2) % 3
			var quad := []
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var p := box.position
				p[axis] += box.size[axis] * side
				p[u] += box.size[u] * corner.x
				p[v] += box.size[v] * corner.y
				quad.append(p)
			if side:
				quad.reverse()
			for i in [0, 1, 2, 0, 2, 3]:
				points.append(quad[i])
				normals.append(n)
	return [points, normals]

func _building_of(node_name: String) -> int:
	var best := -1
	var length := 0
	for i in buildings.size():
		var b: String = buildings[i].name
		var tag := b.get_slice("_", 2)
		var want := "INT_" + b + "_"
		if tag == "":
			# The first of each kind has no number: INT_BLD_Block_Floor_Plates.
			if node_name.begins_with(want) and not node_name.trim_prefix(want).get_slice("_", 0).is_valid_int() and b.length() > length:
				best = i
				length = b.length()
		elif node_name.begins_with(want):
			return i
	return best

func _in_tower(at: Vector3) -> bool:
	return at.y < 14.0 and buildings.any(func(b): return b.tower and b.shell.grow(-0.5).has_point(at))

func _blocks_lift(b: Dictionary, box: AABB) -> bool:
	for lift: AABB in b.lifts:
		for level: float in b.floors:
			if box.intersects(AABB(Vector3(lift.position.x, level + 0.15, lift.end.z), Vector3(lift.size.x, 1.8, 1.3))):
				return true
	return false

## Bevels nobody can see make a box of forty triangles; this finds those.
func _nearly_box(piece: Dictionary, world: Transform3D) -> bool:
	if piece.tris.size() > 600:
		return false
	var box: AABB = piece.box
	var verts: PackedVector3Array = piece.arrays[Mesh.ARRAY_VERTEX]
	var slack := minf(0.09, box.size[box.size.min_axis_index()] * 0.3)
	for i: int in piece.tris:
		var v := world * verts[i]
		for a in 3:
			if minf(v[a] - box.position[a], box.end[a] - v[a]) > slack:
				return false
	return true

## A material of its own. Its pictures are kept beside it, compressed and no
## bigger than a phone needs, each once however many materials use it.
func _own(material: Material, art: WaterfrontArt, seen: Dictionary) -> Material:
	var copy: Material = material.duplicate()
	if copy is BaseMaterial3D:
		for slot in BaseMaterial3D.TEXTURE_MAX:
			var texture: Texture2D = copy.get_texture(slot)
			if texture == null:
				continue
			if not seen.has(texture):
				var image := texture.get_image()
				if image.is_compressed():
					image.decompress()
				image.clear_mipmaps()
				var most := maxi(image.get_width(), image.get_height())
				if most > 512:
					image.resize(maxi(1, image.get_width() * 512 / most), maxi(1, image.get_height() * 512 / most))
				seen[texture] = art.pictures.size()
				art.pictures.append(image.save_webp_to_buffer(true, 0.8))
			art.slots.append([art.materials.size(), slot, seen[texture]])
			copy.set_texture(slot, null)
	return copy

## Everything that is drawn, gathered by place and material.
func _make_art(meshes: Array, parts: Dictionary, cuts: Dictionary, owner_of: Dictionary, hidden: PackedStringArray) -> WaterfrontArt:
	var art := WaterfrontArt.new()
	var ids := {}
	var seen := {}
	var groups := {}
	var leaves := 0
	for node: MeshInstance3D in meshes:
		var name := String(node.name)
		if hidden.has(name):
			continue
		var items: Array = cuts.get(name, [])
		if items.is_empty():
			for piece: Dictionary in (parts[name] if parts.has(name) else pieces(node)):
				items.append({"piece": piece, "boxes": [piece.box], "cut": false, "open": false, "clipped": []})
		var world := node.global_transform
		var turn := world.basis.inverse().transposed()
		var inside: int = owner_of.get(name, -1)
		var kind := "base"
		if name.begins_with("VEG_"):
			kind = "veg"
		elif name.begins_with("DETAIL") or name.begins_with("NG_") or name.begins_with("P3_") or name.begins_with("OPT_"):
			kind = "detail"
		var lettering := name.containsn("text") or name.begins_with("SIGN")
		for item: Dictionary in items:
			var piece: Dictionary = item.piece
			var box: AABB = piece.box
			if piece.tris.is_empty() and not item.open and not item.cut:
				continue
			var most := box.size[box.size.max_axis_index()]
			if most < 0.12 and not lettering:
				continue
			# Half the leaves, each a little bigger, read as the same crown.
			var grow := 1.0
			if kind == "veg" and most < 2.5:
				leaves += 1
				if leaves % 2 == 0:
					continue
				grow = 1.35
			var material: Material = node.get_active_material(piece.surface)
			if not ids.has(material):
				ids[material] = art.materials.size()
				art.materials.append(_own(material, art, seen))
			var id: int = ids[material]
			var centre := box.get_center()
			var cell := Vector2i(floori(centre.x / CELL), floori(centre.z / CELL))
			var key := "in %d" % inside if inside >= 0 else "%s %d %d" % [kind, cell.x, cell.y]
			if not groups.has(key):
				groups[key] = {"kind": kind, "interior": buildings[inside].name if inside >= 0 else "", "boxes": {}, "tris": {}}
			var group: Dictionary = groups[key]
			var as_box: bool = item.cut or (not item.open and (piece.simple or (not lettering and kind != "veg" and _nearly_box(piece, world))))
			if as_box:
				var list: PackedFloat32Array = group.boxes.get(id, PackedFloat32Array())
				for part: AABB in item.boxes:
					list.append_array([part.position.x, part.position.y, part.position.z, part.size.x, part.size.y, part.size.z])
				group.boxes[id] = list
				continue
			var shaped: Array = group.tris.get(id, [PackedVector3Array(), PackedVector3Array(), PackedVector2Array()])
			var points: PackedVector3Array = shaped[0]
			var normals: PackedVector3Array = shaped[1]
			var uvs: PackedVector2Array = shaped[2]
			if item.open:
				for corner: Array in item.clipped:
					points.append(corner[0])
					normals.append(corner[1])
					uvs.append(corner[2])
			else:
				var a: Array = piece.arrays
				var source_uv = a[Mesh.ARRAY_TEX_UV]
				for i: int in piece.tris:
					var p: Vector3 = world * a[Mesh.ARRAY_VERTEX][i]
					points.append(centre + (p - centre) * grow)
					normals.append((turn * a[Mesh.ARRAY_NORMAL][i]).normalized())
					uvs.append(source_uv[i] if source_uv != null and not source_uv.is_empty() else Vector2.ZERO)
			group.tris[id] = [points, normals, uvs]
	for key: String in groups:
		var group: Dictionary = groups[key]
		group.key = key
		for id: int in group.tris:
			var shaped: Array = group.tris[id]
			var material: Material = art.materials[id]
			var textured: bool = art.slots.any(func(slot): return slot[0] == id and slot[1] == BaseMaterial3D.TEXTURE_ALBEDO)
			group.tris[id] = WaterfrontArt.pack(shaped[0], shaped[1], shaped[2] if textured else PackedVector2Array())
		art.groups.append(group)
	return art

func _run() -> void:
	scene = load(ART).instantiate()
	root.add_child(scene)
	await process_frame
	var names := {}
	var meshes: Array = scene.find_children("*", "MeshInstance3D", true, false)
	for node: MeshInstance3D in meshes:
		names[String(node.name)] = node
	for name: String in names:
		var tag := name.get_slice("_", 2)
		if (name.begins_with("BLD_Block") or name.begins_with("HERO_Tower")) and (tag == "" or tag.is_valid_int()) and name.get_slice_count("_") <= 3:
			var node: MeshInstance3D = names[name]
			buildings.append({"name": name, "shell": node.global_transform * node.get_aabb(), "floors": [], "lifts": [], "interior": PackedStringArray(), "stair": AABB(), "door": Vector3.ZERO, "tower": name.begins_with("HERO")})
	buildings.sort_custom(func(a, b): return a.name < b.name)

	var parts: Dictionary = {}
	var owner_of: Dictionary = {}
	for node: MeshInstance3D in meshes:
		var name := String(node.name)
		var soft := SOFT.any(func(s): return name.containsn(s))
		if soft:
			if name.begins_with("SHOP_SIGN") and _in_tower((node.global_transform * node.get_aabb()).get_center()):
				layout_hidden.append(name)
			continue
		parts[name] = pieces(node)
		if name.begins_with("INT_"):
			owner_of[name] = _building_of(name)

	# Floors, stair cores and lifts, from the interiors.
	var glass: Array = parts.get("DETAIL_entry_door_glass", [])
	for i in buildings.size():
		var b: Dictionary = buildings[i]
		var shell: AABB = b.shell
		var stair := AABB()
		var shafts: Array = []
		var floors := {}
		for name: String in owner_of:
			if owner_of[name] != i:
				continue
			b.interior.append(name)
			for piece: Dictionary in parts[name]:
				var box: AABB = piece.box
				if (name.ends_with("FloorPlates") or name.ends_with("Floor_Plates")) and box.size.x > 9.0:
					floors[snappedf(box.end.y, 0.01)] = true
				elif name.containsn("Stair") and not name.containsn("Shaft"):
					stair = box if stair.size == Vector3.ZERO else stair.merge(box)
				if b.tower and name.ends_with("Lift_And_Stair_Shafts") and box.size.y > 20.0:
					shafts.append(box)
				if not b.tower and name.ends_with("LiftCore") and box.size.y > 5.0 and box.size.x > 1.0:
					b.lifts.append(AABB(Vector3(box.position.x - 0.0, shell.position.y, box.end.z), Vector3(box.size.x, 1.0, 1.7)))
		var levels := floors.keys()
		levels.sort()
		b.floors = levels
		if levels.is_empty():
			continue
		if b.tower:
			# Side walls of the shafts come in pairs: two lifts, then the stairs.
			var sides := shafts.filter(func(s): return s.size.x < 0.3)
			sides.sort_custom(func(a, c): return a.position.x < c.position.x)
			var k := 0
			while k < sides.size() - 1:
				var wall: AABB = sides[k]
				var other: AABB = sides[k + 1]
				var inside := AABB(Vector3(wall.end.x, shell.position.y, wall.position.z), Vector3(other.position.x - wall.end.x, 1.0, wall.size.z))
				if wall.size.z > 4.0 and other.size.z > 4.0:
					stair = AABB(Vector3(inside.position.x, shell.position.y, inside.position.z), Vector3(CORE.x, 1.0, CORE.y))
					k += 2
				elif inside.size.x > 1.5 and inside.size.x < 2.4:
					b.lifts.append(AABB(inside.position, Vector3(inside.size.x, 1.0, 1.45)))
					k += 2
				else:
					k += 1
			b.stair = stair
		elif stair.size != Vector3.ZERO:
			var middle := stair.get_center().x
			var x := clampf(middle - CORE.x * 0.5, shell.position.x + 0.9, shell.end.x - 0.9 - CORE.x)
			b.stair = AABB(Vector3(x, shell.position.y, stair.position.z - 0.9), Vector3(CORE.x, 1.0, CORE.y))
		# The door: where the art has one, on the front face.
		var front := shell.end.z
		var at := Vector3(shell.get_center().x, levels[0], front)
		var nearest := 1e9
		for piece: Dictionary in glass:
			var box: AABB = piece.box
			var c := box.get_center()
			if c.x > shell.position.x and c.x < shell.end.x and absf(c.z - front) < nearest and absf(c.z - front) < 2.5 and c.y < levels[0] + 2.5:
				nearest = absf(c.z - front)
				at.x = c.x
		b.door = at

	# Cut the doorways, clear the stair cores, open the floors.
	var layout := WaterfrontLayout.new()
	layout.hidden.append_array(layout_hidden)
	var cuts := {}
	var solid := {}
	var solid_boxes := {}
	for name: String in parts:
		var inside: int = owner_of.get(name, -1)
		var stairs_art: bool = name.begins_with("INT_") and name.containsn("Stair") and not name.containsn("Shaft")
		var slab_art: bool = name.ends_with("FloorPlates") or name.ends_with("Floor_Plates")
		var changed := false
		var out: Array = []
		for piece: Dictionary in parts[name]:
			var box: AABB = piece.box
			var list := [box]
			var span := box.size
			var boxy: bool = piece.simple or minf(span.x, minf(span.y, span.z)) < 0.7
			var shell_art := name.begins_with("BLD_Block") or name.begins_with("HERO_Tower")
			var keep := piece.tris as PackedInt32Array
			# Street scenery strays into tower lobbies (a whole shop, a beam at
			# head height); what is inside one goes.
			if name.begins_with("LAGOS") and _in_tower(box.get_center()):
				changed = true
				piece.tris = PackedInt32Array()
				continue
			# Its own holes, to be cut out of a building's outer art.
			var openings: Array = []
			if stairs_art:
				changed = true
				continue
			# Furniture the art stood in front of a lift's doors goes.
			if inside >= 0 and not slab_art and span.y < 2.2 and maxf(span.x, span.z) < 3.0 and _blocks_lift(buildings[inside], box):
				changed = true
				piece.tris = PackedInt32Array()
				continue
			for i in buildings.size():
				var b: Dictionary = buildings[i]
				if b.floors.is_empty() or not box.intersects(b.shell.grow(6.0)):
					continue
				var holes: Array = []
				var door: Vector3 = b.door
				holes.append(AABB(Vector3(door.x - DOOR.x * 0.5, door.y, door.z - 2.2), Vector3(DOOR.x, DOOR.y, 7.6)))
				# Outside, the way up to the door is cleared down to the ground too.
				if not FLAT.any(func(f): return name.containsn(f)):
					holes.append(AABB(Vector3(door.x - DOOR.x * 0.5, 2.8, door.z + 0.35), Vector3(DOOR.x, door.y - 2.8, 5.0)))
				# A tower's side wing is framed off from its lobby by beams too low
				# to walk under.
				if b.tower and name.containsn("spandrel"):
					var shell: AABB = b.shell.grow(-0.8)
					holes.append(AABB(Vector3(shell.position.x, b.floors[0] + 0.05, shell.position.z), Vector3(shell.size.x, 2.3, shell.size.z)))
				var stair: AABB = b.stair
				if stair.size != Vector3.ZERO and (inside == i or inside < 0):
					var top: float = b.floors[-1]
					if slab_art:
						holes.append(AABB(Vector3(stair.position.x, b.floors[0] + 0.5, stair.position.z), Vector3(CORE.x, top + 1.0 - b.floors[0], CORE.y - 1.4)))
					elif (inside == i and not name.ends_with("Shafts")) or inside < 0:
						holes.append(AABB(Vector3(stair.position.x, b.floors[0] - 0.5, stair.position.z), Vector3(CORE.x, top + 3.5 - b.floors[0], CORE.y)))
				for lift: AABB in b.lifts:
					# Whatever is in a shaft, the building's own or not, is in the way.
					if inside == i or inside < 0:
						var shaft := AABB(Vector3(lift.position.x + 0.06, b.floors[0] - 0.3, lift.position.z), Vector3(lift.size.x - 0.12, b.floors[-1] + 3.0 - b.floors[0], lift.size.z + 0.3))
						# The lift replaces the drawn doors and anything left in the shaft.
						if slab_art or (not name.ends_with("Shafts") and not name.ends_with("LiftCore")) or name.ends_with("Landing_Doors") or (box.size.y < 2.4 and box.size.x < 1.2):
							holes.append(shaft)
				if shell_art:
					if name == b.name:
						openings.append_array(holes)
						for lift: AABB in b.lifts:
							for level: float in b.floors:
								openings.append(AABB(Vector3(lift.position.x, level + 0.02, lift.end.z), Vector3(lift.size.x, 2.2, 1.3)))
					continue
				if not boxy:
					# Anything shaped keeps its shape; only the triangles in the way go.
					for hole: AABB in holes:
						keep = outside(piece, keep, names[name].global_transform, hole)
					continue
				for hole: AABB in holes:
					var next: Array = []
					for part: AABB in list:
						next.append_array(subtract(part, hole))
					list = next
			var cut: bool = list.size() != 1 or list[0] != box
			var clipped: Array = []
			if not openings.is_empty() and openings.any(func(h): return box.intersects(h)):
				clipped = clip(piece, names[name].global_transform, openings)
				changed = true
			if keep.size() != piece.tris.size():
				changed = true
				piece.tris = keep
			changed = changed or cut
			out.append({"piece": piece, "boxes": list, "cut": cut, "clipped": clipped, "open": not openings.is_empty() and openings.any(func(h): return box.intersects(h))})
		if stairs_art:
			layout.hidden.append(name)
			continue
		# A few parked cars are drawn inside buildings; they go.
		if name.begins_with("VEH_"):
			var whole: AABB = names[name].global_transform * names[name].get_aabb()
			if buildings.any(func(b): return whole.intersects(b.shell.grow(-0.3))):
				layout.hidden.append(name)
				continue
		if changed:
			cuts[name] = out
		# Streets are one flat slab of ground; their own lips would only trip.
		if inside < 0 and FLAT.any(func(f): return name.containsn(f)):
			continue
		# Collision.
		for item: Dictionary in out:
			var piece: Dictionary = item.piece
			var span: Vector3 = piece.box.size
			# Trim, handles, mouldings: nothing a body would feel.
			var thin := int(span.x < 0.11) + int(span.y < 0.11) + int(span.z < 0.11)
			if maxf(span.x, maxf(span.y, span.z)) < 0.3 or (span.y < 0.04 and not slab_art) or (thin >= 2 and not slab_art):
				continue
			var key: String
			if inside >= 0:
				key = buildings[inside].name
			else:
				var c: Vector3 = piece.box.get_center()
				key = "street_%d_%d" % [floori(c.x / 80.0), floori(c.z / 80.0)]
			var soup: PackedVector3Array = solid.get(key, PackedVector3Array())
			# Bevelled beams and piers are as good as their boxes.
			var bar := minf(span.x, minf(span.y, span.z)) < 0.7 and name.begins_with("DETAIL")
			if item.open:
				for corner: Array in item.clipped:
					soup.append(corner[0])
			elif piece.simple or item.cut or bar or (piece.tris.size() > 120 and maxf(span.x, maxf(span.y, span.z)) < 4.0):
				var kept: PackedFloat32Array = solid_boxes.get(key, PackedFloat32Array())
				for part: AABB in item.boxes:
					kept.append_array([part.position.x, part.position.y, part.position.z, part.size.x, part.size.y, part.size.z])
				solid_boxes[key] = kept
			else:
				var verts: PackedVector3Array = piece.arrays[Mesh.ARRAY_VERTEX]
				var world: Transform3D = names[name].global_transform
				for i: int in piece.tris:
					soup.append(world * verts[i])
			solid[key] = soup
	layout.collision = solid

	layout.boxes = solid_boxes
	var art := _make_art(meshes, parts, cuts, owner_of, layout.hidden)
	print("art saved ", ResourceSaver.save(art, ART_OUT, ResourceSaver.FLAG_COMPRESS))
	for b: Dictionary in buildings:
		layout.buildings.append(b)
	# Where there is land to stand on.
	var land := AABB()
	for name: String in names:
		if name.containsn("Terrain") or name.containsn("Dock") or name.containsn("Asphalt") or name.containsn("Quay"):
			var node: MeshInstance3D = names[name]
			var box: AABB = node.global_transform * node.get_aabb()
			if box.position.y < 3.5:
				land = box if land.size == Vector3.ZERO else land.merge(box)
				print("  land piece ", name, " ", box)
	layout.land = land
	var error := ResourceSaver.save(layout, OUT, ResourceSaver.FLAG_COMPRESS)
	var total := 0
	for key: String in solid:
		total += solid[key].size() / 3
	print("saved ", error, ": ", buildings.size(), " buildings, ", total, " collision triangles, ", cuts.size(), " meshes recut, ", layout.hidden.size(), " hidden")
	for b: Dictionary in buildings:
		if b.name in ["BLD_Block", "BLD_Block_003", "BLD_Block_001", "HERO_Tower", "HERO_Tower_003"]:
			print(b.name, " floors ", b.floors.size(), " ", b.floors.slice(0, 3), " door ", b.door, " stair ", b.stair.position, " lifts ", b.lifts)
	quit()
