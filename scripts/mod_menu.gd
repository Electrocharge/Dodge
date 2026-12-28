extends Control

## Cheat panel. Nothing here is ever saved. Closing resets nothing on purpose so
## a run that touched mods stays marked modded for the scoreboard.

signal changed(speed: float, jump: float)

var _speed: float = 1.0
var _jump: float = 1.0

func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(320, 220)
	add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	var title := Label.new()
	title.text = "MOD MENU"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	_speed = 1.0
	_jump = 1.0
	var speed_row := _slider_row(v, "Speed", 0.5, 3.0, 1.0)
	speed_row.value_changed.connect(func(v: float) -> void:
		_speed = v
		changed.emit(_speed, _jump)
	)
	var jump_row := _slider_row(v, "Jump", 0.5, 3.0, 1.0)
	jump_row.value_changed.connect(func(v: float) -> void:
		_jump = v
		changed.emit(_speed, _jump)
	)
	var close := Button.new()
	close.text = "Close"
	close.pressed.connect(func() -> void: visible = false)
	v.add_child(close)

func _slider_row(parent: Control, title: String, low: float, high: float, start: float) -> HSlider:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := Label.new()
	label.text = title
	label.custom_minimum_size.x = 70
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = 0.1
	slider.value = start
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(slider)
	var number := Label.new()
	number.text = str(start)
	number.custom_minimum_size.x = 40
	row.add_child(number)
	slider.value_changed.connect(func(v: float) -> void: number.text = str(snappedf(v, 0.1)))
	return slider
