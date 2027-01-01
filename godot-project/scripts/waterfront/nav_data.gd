extends Resource
class_name WaterfrontNav
## Where people can walk: one mesh a building (every floor and its stairs) and
## one a street tile. Doors are not in them; a link joins the two while open.

const CELL := 0.17
const CELL_HEIGHT := 0.1
const TILE := 40.8

@export var buildings: Dictionary = {}
@export var streets: Dictionary = {}
