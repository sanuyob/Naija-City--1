extends Resource
class_name WaterfrontLayout
## Made by tools/build_waterfront.gd from the waterfront art.

## Triangle soups for static collision, one per building and per street cell.
@export var collision: Dictionary = {}
## Art meshes that had openings cut in them: node name -> Array of ArrayMesh
## surfaces replaced, to be given the original materials.
@export var recut: Dictionary = {}
## Art nodes that are replaced outright (stairs, floor slabs).
@export var hidden: PackedStringArray = []
## Per building: name, shell, door, floors, stair, lifts, interior.
@export var buildings: Array = []
## Bounds of the ground the district stands on.
@export var land: AABB
