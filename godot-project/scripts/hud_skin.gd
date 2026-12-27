extends Node
## Glass HUD skin. Draws over the game's own controls; input and actions are unchanged.

const BLUE := Color(0.15, 0.6, 1.0)
const GREEN := Color(0.3, 0.85, 0.3)
const ORANGE := Color(1.0, 0.62, 0.1)
const RED := Color(1.0, 0.2, 0.18)
const PURPLE := Color(0.6, 0.35, 1.0)
const CYAN := Color(0.1, 0.85, 0.9)
## id: [offset from bottom-right, radius, colour]
const LAYOUT := {
	"fire": [Vector2(-122, -124), 90, RED], "jump": [Vector2(-90, -302), 64, GREEN],
	"sprint": [Vector2(-300, -92), 66, GREEN], "reload": [Vector2(-454, -80), 58, BLUE],
	"melee": [Vector2(-252, -250), 58, ORANGE], "slide": [Vector2(-410, -222), 56, CYAN],
	"drone": [Vector2(-70, -446), 52, PURPLE], "map": [Vector2(-200, -404), 52, CYAN],
	"grab": [Vector2(-374, -358), 52, CYAN], "aim": [Vector2(-526, -330), 50, RED],
	"view": [Vector2(-520, -460), 40, BLUE], "block": [Vector2(-566, -190), 52, BLUE],
	"car": [Vector2(-590, -74), 50, CYAN], "kick": [Vector2(-378, -474), 56, ORANGE],
	"clinch": [Vector2(-684, -188), 52, PURPLE], "style": [Vector2(-816, -70), 40, BLUE],
	"disarm": [Vector2(-282, -548), 48, RED], "gfx": [Vector2(-330, -668), 28, BLUE],
}
const BLUR := "shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
void fragment() {
	float d = distance(UV, vec2(0.5));
	COLOR = vec4(textureLod(screen, SCREEN_UV, 2.5).rgb, 1.0 - smoothstep(0.48, 0.5, d));
}"

var hud: UrbanHUD
var skin: Control
var _glass := {}
var _press := {}
var _material: ShaderMaterial
var _stamina := 1.0
var _boss_y := 100.0

func _ready() -> void:
	process_priority = 110
	var shader := Shader.new()
	shader.code = BLUR
	_material = ShaderMaterial.new()
	_material.shader = shader

func _process(delta: float) -> void:
	if not is_instance_valid(hud):
		var scene := get_tree().current_scene
		var found = scene.get("hud") if scene != null else null
		if found == null or found.controls == null:
			return
		hud = found
		_glass.clear()
		skin = Control.new()
		skin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		skin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		skin.draw.connect(_draw)
		hud.add_child(skin)
	hud._canvas.visible = false
	var controls := hud.controls
	controls.self_modulate.a = 0.0
	for id in controls.buttons:
		var button: Dictionary = controls.buttons[id]
		if LAYOUT.has(id):
			button.from = LAYOUT[id][0]
			button.radius = float(LAYOUT[id][1])
		_press[id] = lerpf(_press.get(id, 0.0), 1.0 if button.down > 0 else 0.0, 1.0 - exp(-22.0 * delta))
		if not _glass.has(id):
			var pane := ColorRect.new()
			pane.material = _material
			pane.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hud.add_child(pane)
			hud.move_child(pane, skin.get_index())
			_glass[id] = pane
		var glass: ColorRect = _glass[id]
		glass.visible = controls.is_shown(id) and not Quality.low
		glass.size = Vector2.ONE * button.radius * 2.0
		glass.position = controls.centre_of(id) - glass.size * 0.5
	var running := hud.player.sprint_toggle and Vector2(hud.player.velocity.x, hud.player.velocity.z).length() > 5.0
	_stamina = clampf(_stamina + delta * (-0.12 if running else 0.25), 0.0, 1.0)
	skin.queue_redraw()

func _text(at: Vector2, value: String, size: int, colour := Color.WHITE, width := -1.0) -> void:
	var font := ThemeDB.fallback_font
	var align := HORIZONTAL_ALIGNMENT_CENTER if width > 0.0 else HORIZONTAL_ALIGNMENT_LEFT
	skin.draw_string_outline(font, at, value, align, width, size, 4, Color(0, 0, 0, 0.65))
	skin.draw_string(font, at, value, align, width, size, colour)

func _panel(rect: Rect2, edge := Color(1, 1, 1, 0.22), fill := Color(0.03, 0.08, 0.13, 0.55)) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(2)
	box.set_corner_radius_all(int(minf(14.0, rect.size.y * 0.5)))
	skin.draw_style_box(box, rect)

func _bar(at: Vector2, fraction: float, colour: Color, label: String) -> void:
	_panel(Rect2(at, Vector2(250, 24)))
	if fraction > 0.02:
		_panel(Rect2(at, Vector2(250 * fraction, 24)), colour.lightened(0.35), colour)
	_text(at + Vector2(10, 18), label, 16)

func _icon(id: String, c: Vector2, s: float) -> void:
	var lines := {
		"fire": [[-0.5, 0.5, 0.2, -0.2, 0.55, -0.55, 0.45, -0.05, -0.25, 0.65, -0.5, 0.5]],
		"jump": [[-0.5, 0.0, 0.0, -0.5, 0.5, 0.0], [-0.5, 0.45, 0.0, -0.05, 0.5, 0.45]],
		"sprint": [[-0.5, -0.45, 0.0, 0.0, -0.5, 0.45], [0.05, -0.45, 0.55, 0.0, 0.05, 0.45]],
		"slide": [[-0.6, 0.35, 0.6, 0.35], [-0.4, -0.4, 0.0, 0.1, 0.55, 0.05]],
		"reload": [[0.45, -0.2, 0.15, -0.5, -0.3, -0.4, -0.5, 0.0, -0.3, 0.4, 0.15, 0.5, 0.45, 0.2], [0.5, -0.55, 0.45, -0.2, 0.1, -0.2]],
		"melee": [[-0.5, -0.2, -0.25, -0.45, 0.45, -0.45, 0.5, 0.25, 0.2, 0.5, -0.35, 0.4, -0.5, -0.2], [-0.5, 0.0, 0.5, 0.0]],
		"drone": [[-0.6, -0.4, -0.2, -0.4], [0.2, -0.4, 0.6, -0.4], [-0.4, -0.4, -0.15, 0.05, 0.15, 0.05, 0.4, -0.4], [-0.2, 0.05, 0.0, 0.4, 0.2, 0.05]],
		"map": [[0.0, 0.55, -0.4, -0.1, -0.3, -0.45, 0.0, -0.55, 0.3, -0.45, 0.4, -0.1, 0.0, 0.55]],
	}
	for line in lines.get(id, []):
		var points := PackedVector2Array()
		for i in range(0, line.size(), 2):
			points.append(c + Vector2(line[i], line[i + 1]) * s)
		skin.draw_polyline(points, Color.WHITE, 4.0, true)

func _ring(at: Vector2, radius: float, colour: Color, lit: float) -> void:
	for i in 3:
		skin.draw_arc(at, radius + 2.0 + i * 3.0, 0, TAU, 48, Color(colour, (0.22 - i * 0.06) * (1.0 + lit * 2.0)), 4.0, true)
	skin.draw_circle(at, radius, Color(colour.darkened(0.45), 0.34 + lit * 0.4))
	skin.draw_arc(at, radius, 0, TAU, 64, Color(colour.lightened(0.3), 0.95), 2.5, true)
	skin.draw_arc(at, radius - 7.0, PI * 1.1, PI * 1.9, 32, Color(1, 1, 1, 0.2), 3.0, true)

func _stick(base: Vector2, knob: Vector2, held: bool) -> void:
	_ring(base, 120.0, BLUE, 0.0)
	_ring(knob, 50.0, BLUE, 1.0 if held else 0.4)

## Returns true when picture art replaces the drawn glass button.
func _button_art(_id: String, _at: Vector2, _radius: float, _lit: float) -> bool:
	return false

func _draw() -> void:
	var controls := hud.controls
	var player := hud.player
	var screen := skin.size
	var centre := screen * 0.5
	if controls.visible:
		if not controls.groups.has("victory") and not controls.groups.has("driving"):
			var base := controls._stick_origin if controls._stick_finger >= 0 else Vector2(182, screen.y - 176)
			_stick(base, base + controls.stick * TouchControls.STICK_RADIUS * 0.75, controls._stick_finger >= 0)
		for id in controls.buttons:
			var button: Dictionary = controls.buttons[id]
			if not controls.groups.has(button.group):
				continue
			var at := controls.centre_of(id)
			var down: float = _press.get(id, 0.0)
			var radius: float = controls.radius_of(id) * (1.0 - 0.08 * down)
			var colour: Color = LAYOUT[id][2] if LAYOUT.has(id) else button.colour.lightened(0.2)
			if _button_art(id, at, radius, maxf(down, 0.6 if button.lit else 0.0)):
				continue
			_ring(at, radius, colour, maxf(down, 0.6 if button.lit else 0.0))
			var iconic: bool = id in ["fire", "jump", "sprint", "slide", "reload", "melee", "drone", "map"]
			if iconic:
				_icon(id, at - Vector2(0, radius * 0.16), radius * 0.6)
			var label: String = button.label.replace("\n", " ")
			_text(at + Vector2(-radius, radius * 0.66 if iconic else 6.0), label, 18 if radius > 55.0 else 15, Color.WHITE, radius * 2.0)
	if screen.y > screen.x:
		_text(Vector2(0, 200), "ROTATE YOUR PHONE TO LANDSCAPE", 40, ORANGE, screen.x)
	if hud._toast_time > 0.0:
		_text(Vector2(0, screen.y * 0.27), hud._toast, 32, Color(1.0, 0.84, 0.4, minf(1.0, hud._toast_time * 3.0)), screen.x)
	if hud._hurt_time > 0.0:
		for i in 6:
			skin.draw_rect(Rect2(Vector2.ONE * i * 12.0, screen - Vector2.ONE * i * 24.0), Color(0.9, 0.05, 0.02, hud._hurt_time * (0.55 - i * 0.08)), false, 12.0)
	# Vehicle and drone modes use their own separate instrument panels.
	if hud.drone.deployed or player.is_driving:
		return
	_bar(Vector2(22, 20), player.health / float(player.max_health), Color(0.9, 0.16, 0.2), "HP  %d / %d" % [player.health, player.max_health])
	_bar(Vector2(22, 50), _stamina, Color(0.08, 0.55, 0.9), "STAMINA")
	_panel(Rect2(22, 86, 270, 78))
	_text(Vector2(36, 110), "MAIN MISSION", 17, ORANGE)
	_text(Vector2(36, 134), "Clear the district", 19)
	_text(Vector2(36, 156), "Hostiles left: %d" % hud.alive_count(), 15)
	_compass(centre.x, player.look_yaw)
	_minimap(Rect2(screen.x - 228, 82, 210, 140))
	for enemy in hud.enemies:
		if is_instance_valid(enemy) and enemy.is_boss and enemy.health > 0:
			_text(Vector2(0, _boss_y), "WARLORD - DISTRICT BOSS", 15, Color(1.0, 0.65, 0.52), screen.x)
			_panel(Rect2(centre.x - 160, _boss_y + 6, 320, 10))
			skin.draw_rect(Rect2(centre.x - 158, _boss_y + 8, 316.0 * enemy.health / enemy.maximum_health, 6), RED)
	_panel(Rect2(centre.x - 110, screen.y - 66, 220, 48))
	if player.is_driving:
		_text(Vector2(centre.x - 110, screen.y - 34), "%d km/h  CAR %d%%" % [roundi(hud.vehicle.get_speed_kph()), roundi(hud.vehicle.get_condition())], 22, Color.WHITE, 220)
		return
	_text(Vector2(centre.x - 110, screen.y - 32), hud.ammo_text(), 28, RED if player.ammo <= 6 else Color.WHITE, 220)
	if not player.is_alive:
		_text(Vector2(0, centre.y), "OPERATOR DOWN", 46, RED, screen.x)
		return
	var gap := 9.0 + Vector2(player.velocity.x, player.velocity.z).length() * 1.4 + (6.0 if player.fire_down else 0.0)
	for axis in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		skin.draw_line(centre + axis * gap, centre + axis * (gap + 11.0), Color.WHITE, 2.5)
	skin.draw_circle(centre, 2.0, Color.WHITE)
	if hud._hit_time > 0.0:
		var head := hud.hit_region == "head"
		var mark := ORANGE if head else Color.WHITE
		if hud.hit_killed:
			mark = RED
		var reach := 30.0 if head or hud.hit_killed else 22.0
		for axis in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			skin.draw_line(centre + axis * 9.0, centre + axis * reach, mark, 6.0 if head else 4.0)
		var words := "HEADSHOT " if head else ""
		if hud.hit_killed:
			words += "DOWN "
		if hud.hit_amount > 0:
			_text(centre + Vector2(26, -22), "%s-%d" % [words, hud.hit_amount], 22 if head else 18, mark)
	_enemy_bars()

## A bar over each raider recently hurt, read straight from its health.
func _enemy_bars() -> void:
	var camera := hud.player.camera
	for enemy in hud.enemies:
		if not is_instance_valid(enemy) or enemy.is_boss or enemy.health <= 0 or enemy.hurt_time <= 0.0:
			continue
		var above: Vector3 = enemy.global_position + Vector3.UP * 2.1
		if camera.is_position_behind(above):
			continue
		var at := camera.unproject_position(above)
		var sight := PhysicsRayQueryParameters3D.create(camera.global_position, enemy.chest_position(), Projectile.WORLD)
		if not camera.get_world_3d().direct_space_state.intersect_ray(sight).is_empty():
			continue
		skin.draw_rect(Rect2(at - Vector2(33, 4), Vector2(66, 8)), Color(0, 0, 0, 0.65))
		skin.draw_rect(Rect2(at - Vector2(32, 3), Vector2(64.0 * enemy.health / enemy.maximum_health, 6)), RED)

func _compass(x: float, yaw: float) -> void:
	_panel(Rect2(x - 180, 14, 360, 34))
	var names := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	for i in 8:
		var off := wrapf(i * PI / 4.0 + yaw, -PI, PI) * 150.0
		if absf(off) < 160.0:
			_text(Vector2(x + off - 20, 38), names[i], 19, ORANGE if i == 0 else Color.WHITE, 40)
	_text(Vector2(x - 150, 72), "Alimosho, Lagos", 18, Color.WHITE, 300)

func _minimap(rect: Rect2) -> void:
	_panel(rect, Color(CYAN, 0.8))
	var me := hud.player.global_position
	var mid := rect.get_center()
	var inner := rect.grow(-5)
	for block in hud.holo_map.blocks:
		var size := Vector2(block.size.x, block.size.z) * 2.6
		var at := mid + Vector2(block.position.x - me.x, block.position.z - me.z) * 2.6
		var shape := Rect2(at - size * 0.5, size).intersection(inner)
		if shape.has_area():
			skin.draw_rect(shape, Color(0.65, 0.75, 0.8, 0.55))
	for enemy in hud.enemies:
		if is_instance_valid(enemy) and enemy.health > 0 and enemy.tagged_time > 0.0:
			var dot := mid + Vector2(enemy.global_position.x - me.x, enemy.global_position.z - me.z) * 2.6
			if inner.has_point(dot):
				skin.draw_circle(dot, 5.0, RED)
	var turn := -hud.player.look_yaw
	skin.draw_colored_polygon(PackedVector2Array([mid + Vector2(0, -12).rotated(turn), mid + Vector2(8, 9).rotated(turn), mid + Vector2(-8, 9).rotated(turn)]), BLUE.lightened(0.3))
