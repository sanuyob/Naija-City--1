extends CanvasLayer
class_name MissionResult
## The card at the end of a mission: the stars and what each was for.

var heading := ""
var title := ""
var footer := ""
var stars := 0
var lines: Array = []

var _card: Control
var _age := 0.0

func _ready() -> void:
	layer = 5
	_card = Control.new()
	_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.draw.connect(_draw_card)
	add_child(_card)

func _process(delta: float) -> void:
	_age += delta
	_card.queue_redraw()

## A tap anywhere puts it away, once there has been time to read it.
func _input(event: InputEvent) -> void:
	var tap: bool = (event is InputEventScreenTouch or event is InputEventMouseButton or event is InputEventKey) and event.is_pressed()
	if tap and _age > 2.0:
		get_viewport().set_input_as_handled()
		queue_free()

func _write(y: float, text: String, size: int, colour: Color, x := 0.0, width := -1.0) -> void:
	var font := ThemeDB.fallback_font
	var wide := _card.size.x if width < 0.0 else width
	_card.draw_string_outline(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_CENTER if width < 0.0 else HORIZONTAL_ALIGNMENT_LEFT, wide, size, 5, Color(0, 0, 0, 0.8))
	_card.draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_CENTER if width < 0.0 else HORIZONTAL_ALIGNMENT_LEFT, wide, size, colour)

func _draw_card() -> void:
	var screen := _card.size
	var middle := screen.x * 0.5
	var tall := minf(screen.y - 40.0, 560.0)
	var top := (screen.y - tall) * 0.5
	var card := Rect2(middle - 330.0, top, 660.0, tall)
	_card.draw_rect(card, Color(0.02, 0.05, 0.07, 0.92))
	_card.draw_rect(card, Color(1.0, 0.78, 0.25), false, 3.0)
	_write(top + 52, heading, 38, Color(1.0, 0.85, 0.4))
	_write(top + 86, title, 22, Color(0.85, 0.93, 1.0))
	# The stars arrive one by one.
	for i in 5:
		var at := Vector2(middle + (i - 2) * 92.0, top + 148)
		var lit := i < stars and _age > 0.25 * (i + 1)
		var points := PackedVector2Array()
		for p in 10:
			points.append(at + Vector2.UP.rotated(p * PI / 5.0) * (42.0 if p % 2 == 0 else 18.0))
		_card.draw_colored_polygon(points, Color(1.0, 0.8, 0.15) if lit else Color(0.18, 0.2, 0.24))
		points.append(points[0])
		_card.draw_polyline(points, Color(1.0, 0.9, 0.6) if lit else Color(0.35, 0.38, 0.45), 2.0)
	for i in lines.size():
		var won: bool = lines[i][1]
		_write(top + 240 + i * 42, ("+  " if won else "-  ") + String(lines[i][0]), 20, Color(0.55, 0.95, 0.6) if won else Color(0.75, 0.55, 0.55), card.position.x + 60, 580)
	_write(top + tall - 52, footer, 20, Color(0.9, 0.95, 1.0))
	if _age > 2.0:
		_write(top + tall - 20, "TAP TO CONTINUE", 18, Color(1.0, 0.85, 0.4))
