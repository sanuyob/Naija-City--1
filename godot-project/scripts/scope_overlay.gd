extends Control
## The view through the scope: dark surround and a fine reticle. Sits under the
## buttons, so they stay usable.

var player: UrbanPlayer

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	if player == null or not is_instance_valid(player) or not player.scoped:
		return
	var centre := size * 0.5
	var radius := size.y * 0.43
	var width := size.length()
	draw_arc(centre, radius + width * 0.5, 0.0, TAU, 96, Color(0.0, 0.0, 0.0, 0.94), width)
	draw_arc(centre, radius, 0.0, TAU, 96, Color(0.04, 0.05, 0.06), 9.0, true)
	draw_arc(centre, radius - 7.0, 0.0, TAU, 96, Color(0.5, 0.9, 1.0, 0.25), 2.0, true)
	for axis: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
		var far := radius * (0.55 if axis == Vector2.UP else 0.98)
		draw_line(centre + axis * 14.0, centre + axis * far, Color(0, 0, 0, 0.85), 2.0)
		draw_line(centre + axis * far * 0.5, centre + axis * far, Color(0, 0, 0, 0.85), 5.0)
	draw_circle(centre, 3.0, Color(0, 0, 0, 0.8))
	draw_circle(centre, 2.0, Color(1.0, 0.2, 0.15))
