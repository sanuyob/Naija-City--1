extends RefCounted
class_name Travel
## Going between Alimosho and the waterfront: where to, and what comes along.

const ART := "res://assets/environment/LagosWaterfront_v41.glb"
const LAYOUT := "res://data/waterfront/layout.res"
const NAV := "res://data/waterfront/nav.res"
const HOME := "res://scenes/main.tscn"
const WATERFRONT := "res://scenes/waterfront.tscn"

static var destination := ""
static var carried := {}

## The district is only offered where its art has been installed.
static func open() -> bool:
	return ResourceLoader.exists(ART) and ResourceLoader.exists(LAYOUT)

static func go(player: UrbanPlayer, scene: String) -> void:
	carried = {"health": player.health, "ammo": player.ammo, "reserve": player.reserve_ammo}
	destination = scene
	player.get_tree().change_scene_to_file.call_deferred("res://scenes/boot.tscn")

static func arrive(player: UrbanPlayer) -> void:
	destination = ""
	if carried.is_empty():
		return
	player.health = maxi(carried.health, 1)
	player.ammo = carried.ammo
	player.reserve_ammo = carried.reserve
	carried = {}
	player.health_changed.emit(player.health, player.max_health)
	player.ammo_changed.emit(player.ammo, player.reserve_ammo)
