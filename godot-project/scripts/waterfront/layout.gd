extends Resource
class_name WaterfrontLayout
## Made by tools/build_waterfront.gd from the waterfront art.

## Triangle soups for static collision, one per building and per street cell.
@export var collision: Dictionary = {}
## Art nodes that are replaced outright (stairs, floor slabs).
@export var hidden: PackedStringArray = []
## Per building: name, shell, door, floors, stair, lifts, interior.
@export var buildings: Array = []
## Bounds of the ground the district stands on.
@export var land: AABB
## Collision that is plain boxes: {key: PackedFloat32Array of corner and size}.
@export var boxes: Dictionary = {}

## Every collision triangle filed under a key, boxes and all.
func faces(key: String) -> PackedVector3Array:
	var out: PackedVector3Array = collision.get(key, PackedVector3Array()).duplicate()
	var list: PackedFloat32Array = boxes.get(key, PackedFloat32Array())
	for b in list.size() / 6:
		var low := Vector3(list[b * 6], list[b * 6 + 1], list[b * 6 + 2])
		var size := Vector3(list[b * 6 + 3], list[b * 6 + 4], list[b * 6 + 5])
		for face: Array in WaterfrontArt.FACES:
			var middle: Vector3 = low + size * 0.5 + face[0] * size * 0.5
			var u: Vector3 = face[1] * size * 0.5
			var w: Vector3 = face[2] * size * 0.5
			var a := middle - u - w
			var b2 := middle + u - w
			var c := middle + u + w
			var d := middle - u + w
			out.append_array([a, c, b2, a, d, c])
	return out

func keys() -> Array:
	var found := collision.duplicate()
	found.merge(boxes)
	return found.keys()
