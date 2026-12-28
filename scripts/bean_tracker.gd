class_name BeanTracker
extends Control

## Points an arrow at the Bean when it is off-screen so the runner always knows
## which way the threat is coming from.

@export var target: Node3D
@export var player: Node3D

const MARGIN := 48.0

var _arrow: Polygon2D

func _ready() -> void:
	_arrow = Polygon2D.new()
	_arrow.color = Color(1.0, 0.35, 0.2, 0.9)
	_arrow.polygon = PackedVector2Array([
		Vector2(0, -18), Vector2(14, 14), Vector2(0, 6), Vector2(-14, 14)
	])
	add_child(_arrow)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(_delta: float) -> void:
	if target == null or player == null or not is_instance_valid(target) or not is_instance_valid(player):
		_arrow.visible = false
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		_arrow.visible = false
		return
	var screen := camera.unproject_position(target.global_position)
	var size := get_viewport_rect().size
	var on_screen := screen.x > MARGIN and screen.x < size.x - MARGIN and screen.y > MARGIN and screen.y < size.y - MARGIN and not camera.is_position_behind(target.global_position)
	if on_screen:
		_arrow.visible = false
		return
	_arrow.visible = true
	var center := size * 0.5
	var dir := (screen - center).normalized()
	if camera.is_position_behind(target.global_position):
		dir = -dir
	var edge := center + dir * minf(size.x, size.y) * 0.42
	edge.x = clampf(edge.x, MARGIN, size.x - MARGIN)
	edge.y = clampf(edge.y, MARGIN, size.y - MARGIN)
	_arrow.position = edge
	_arrow.rotation = dir.angle() + PI * 0.5
