extends Control
## Puts a loading screen up before the district is built, so a phone never
## sits on a frozen engine splash while the world is being assembled.

const GAME := "res://scenes/main.tscn"

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var back := ColorRect.new()
	back.color = Color(0.03, 0.05, 0.08)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 14)
	add_child(box)
	_label(box, "URBAN STRIKE", 64, Color(1.0, 0.72, 0.22))
	_label(box, "LAGOS WATERFRONT" if Travel.destination == Travel.WATERFRONT else "ALIMOSHO, LAGOS", 24, Color(0.7, 0.86, 0.95))
	_label(box, "Building the district…", 22, Color(1, 1, 1, 0.7))
	# Two drawn frames guarantee the screen is visible before the heavy work.
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().change_scene_to_file(Travel.destination if Travel.destination != "" else GAME)

func _label(box: VBoxContainer, text: String, font_size: int, colour: Color) -> void:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	box.add_child(label)
