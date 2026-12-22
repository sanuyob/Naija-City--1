extends Control
class_name UrbanVirtualJoystick

var value: Vector2 = Vector2.ZERO
var _active_touch: int = -1
var _radius: float = 62.0

func _ready() -> void:
	custom_minimum_size = Vector2(144, 144)
	mouse_filter = Control.MOUSE_FILTER_STOP
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and _active_touch == -1:
			_active_touch = event.index
			_update_value(event.position)
		elif not event.pressed and event.index == _active_touch:
			_active_touch = -1
			value = Vector2.ZERO
			queue_redraw()
	elif event is InputEventScreenDrag and event.index == _active_touch:
		_update_value(event.position)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_active_touch = 0
				_update_value(event.position)
			else:
				_active_touch = -1
				value = Vector2.ZERO
				queue_redraw()
	elif event is InputEventMouseMotion and _active_touch == 0 and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_update_value(event.position)

func _update_value(point: Vector2) -> void:
	var center := size * 0.5
	var delta := point - center
	var max_radius: float = min(size.x, size.y) * 0.36
	value = (delta / max_radius).limit_length(1.0)
	queue_redraw()

func _draw() -> void:
	var center := size * 0.5
	var base_radius: float = minf(size.x, size.y) * 0.43
	draw_circle(center, base_radius, Color(0.025, 0.07, 0.09, 0.62))
	draw_arc(center, base_radius, 0.0, TAU, 64, Color(0.7, 0.88, 0.9, 0.55), 2.0, true)
	draw_circle(center + value * _radius * 0.72, _radius * 0.35, Color(0.55, 0.82, 0.84, 0.82))
	draw_arc(center + value * _radius * 0.72, _radius * 0.35, 0.0, TAU, 48, Color(0.92, 1.0, 1.0, 0.75), 2.0, true)