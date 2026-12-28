extends Control
class_name CombatFeedback
## What the screen shows for a confirmed hit: a brief marker round the
## crosshair, a damage number by the target and a health bar over it. Fed only
## by damage that was really applied, never by the trigger.

const MARK_SECONDS := 0.12
const KILL_MARK_SECONDS := 0.22
const NUMBER_SECONDS := 0.75
## Hits on one raider this close together add into one number.
const MERGE_SECONDS := 0.3
const NUMBER_LIMIT := 6

var hud: UrbanHUD
## {target, point, amount, head, killed, age}
var numbers: Array[Dictionary] = []
var mark_left := 0.0
var mark_length := MARK_SECONDS
var mark_head := false
var mark_kill := false
var _sounds: Array[AudioStreamPlayer] = []
var _next_sound := 0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in 4:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_sounds.append(player)

func confirm(region: String, amount: int, killed: bool, target: Node3D, point: Vector3) -> void:
	var head := region == "head"
	# A kill is not cut short by the shot that follows it.
	if not (mark_kill and mark_left > 0.0) or killed:
		mark_head = head
		mark_kill = killed
		mark_length = KILL_MARK_SECONDS if killed else MARK_SECONDS
		mark_left = mark_length
	var voice := _sounds[_next_sound]
	_next_sound = (_next_sound + 1) % _sounds.size()
	voice.stream = Effects.stream("kill" if killed else "crit" if head else "hit")
	voice.volume_db = -4.0 if killed else -8.0
	voice.play()
	for entry: Dictionary in numbers:
		if entry.target == target and entry.age < MERGE_SECONDS and entry.head == head:
			entry.amount += amount
			entry.point = point
			entry.killed = entry.killed or killed
			entry.age = 0.0
			return
	if numbers.size() >= NUMBER_LIMIT:
		numbers.pop_front()
	numbers.append({"target": target, "point": point, "amount": amount, "head": head, "killed": killed, "age": 0.0})

func _process(delta: float) -> void:
	mark_left = maxf(0.0, mark_left - delta)
	for i in range(numbers.size() - 1, -1, -1):
		numbers[i].age += delta
		if numbers[i].age >= NUMBER_SECONDS:
			numbers.remove_at(i)
	queue_redraw()

## Whether a raider's bar should show: recently hurt, alive and in view.
func bar_position(enemy: RaiderAI) -> Variant:
	if enemy.health <= 0 or enemy.hurt_time <= 0.0:
		return null
	var camera := hud.player.camera
	var head := enemy.visual.joint("HeadTop_End")
	if camera.is_position_behind(head):
		return null
	var at := camera.unproject_position(head + Vector3.UP * 0.22)
	if not Rect2(Vector2.ZERO, size).has_point(at):
		return null
	var space := camera.get_world_3d().direct_space_state
	for point: Vector3 in [enemy.chest_position(), head]:
		var sight := PhysicsRayQueryParameters3D.create(camera.global_position, point, Projectile.WORLD | Projectile.CAR)
		if space.intersect_ray(sight).is_empty():
			return at
	return null

func _draw() -> void:
	if hud == null or not is_instance_valid(hud.player) or hud.player.is_driving or hud.drone.deployed:
		return
	var camera := hud.player.camera
	var centre := size * 0.5
	for enemy in hud.enemies:
		if not is_instance_valid(enemy):
			continue
		var at: Variant = bar_position(enemy)
		if at == null:
			continue
		var bar := Rect2(at - Vector2(29, 4), Vector2(58, 7))
		draw_rect(bar.grow(1.5), Color(0, 0, 0, 0.75))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * enemy.health / enemy.maximum_health, bar.size.y)), Color(0.95, 0.2, 0.18))
	var font := ThemeDB.fallback_font
	for entry: Dictionary in numbers:
		if camera.is_position_behind(entry.point):
			continue
		var at := camera.unproject_position(entry.point) + Vector2(26.0, -10.0 - 34.0 * entry.age / NUMBER_SECONDS)
		# Never over the crosshair.
		if at.distance_to(centre) < 36.0:
			at.x = centre.x + 36.0
		var fade := clampf((NUMBER_SECONDS - entry.age) / 0.25, 0.0, 1.0)
		var colour := Color(1.0, 0.27, 0.2) if entry.killed else Color(1.0, 0.82, 0.15) if entry.head else Color.WHITE
		var font_size := 27 if entry.head else 20
		var words := str(entry.amount) + ("!" if entry.head else "")
		draw_string_outline(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 7, Color(0, 0, 0, 0.85 * fade))
		draw_string(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(colour, fade))
	if mark_left <= 0.0:
		return
	var alpha := clampf(mark_left / mark_length * 1.6, 0.0, 1.0)
	var mark := Color(1.0, 0.2, 0.15) if mark_kill else Color(1.0, 0.78, 0.1) if mark_head else Color.WHITE
	var reach := 24.0 if mark_kill else 19.0
	for axis: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		var from: Vector2 = centre + axis.normalized() * 10.0
		var to: Vector2 = centre + axis.normalized() * reach
		# A dark edge keeps it readable against a bright street.
		draw_line(from, to, Color(0, 0, 0, 0.8 * alpha), 6.0 if mark_kill else 5.0, true)
		draw_line(from, to, Color(mark, alpha), 3.5 if mark_kill else 2.5, true)
