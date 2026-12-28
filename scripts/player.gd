class_name Player
extends CharacterBody3D

## First-person runner. WASD/arrows move relative to view; captured mouse controls
## view yaw/pitch. The local character mesh stays hidden from its own camera.

signal look_settings_changed(sensitivity: float, fov: float)

const MAX_SPEED := 12.0
const ACCELERATION := 110.0
const DECELERATION := 140.0
const TURN_RATE := 15.0
const JUMP_VELOCITY := 9.0
const GRAVITY := 24.0
const SENSITIVITY_DEFAULT := 0.12
const FOV_DEFAULT := 85.0
# How long a press just before landing is still remembered.
const JUMP_BUFFER := 0.12
const STAND_HEIGHT := 2.4
const CROUCH_HEIGHT := 1.5
const CROUCH_EYE_HEIGHT := 0.6
const CROUCH_SPEED := 0.5
const SLIDE_TIME := 0.75
const SLIDE_BOOST := 1.7
const SLIDE_COOLDOWN := 0.6
const SLIDE_MIN_SPEED := 3.0
const PITCH_LIMIT := 78.0
const EYE_HEIGHT := 1.55
const SHAKE_DECAY := 5.0
const SHAKE_METRES := 0.12

@onready var model: Node3D = $Model
@onready var camera: Camera3D = $Camera3D

var input_enabled: bool = true
var look_enabled: bool = false
var sensitivity: float = SENSITIVITY_DEFAULT
var view_fov: float = FOV_DEFAULT

var _yaw: float = 0.0
var _move_yaw: float = 0.0
var _pitch: float = -0.08
var _shake: float = 0.0
var _touch_move: Vector2 = Vector2.ZERO
var _right_mouse_look: bool = false
var _jump_buffer: float = 0.0
var _air_jump_used: bool = false
# Set by the power-ups.
var double_jump_enabled: bool = false
var speed_factor: float = 1.0
# Set by the mod menu.
var mod_speed: float = 1.0
var mod_jump: float = 1.0

var crouching: bool = false
var _crouch_wanted: bool = false
var _slide_left: float = 0.0
var _slide_cooldown: float = 0.0
var _slide_direction := Vector3.ZERO
var _eye: float = EYE_HEIGHT
var _capsule: CapsuleShape3D
@onready var _collision: CollisionShape3D = $CollisionShape3D

func _ready() -> void:
	model.visible = false
	# A private copy, because crouching resizes it.
	_capsule = _collision.shape.duplicate()
	_collision.shape = _capsule
	if not InputMap.has_action("crouch"):
		InputMap.add_action("crouch")
		for key: Key in [KEY_C, KEY_CTRL]:
			var key_event := InputEventKey.new()
			key_event.physical_keycode = key
			InputMap.action_add_event("crouch", key_event)
	camera.position = Vector3(0.0, EYE_HEIGHT, 0.0)
	camera.fov = view_fov
	floor_snap_length = 0.25
	floor_max_angle = deg_to_rad(50.0)
	# Begin just above the floor so the capsule's lower hemisphere can settle
	# onto the collision plane on its first physics tick.
	if global_position.y < 1.2:
		global_position.y = 1.2
	_apply_view_rotation()

func _physics_process(delta: float) -> void:
	var stick := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if input_enabled and InputMap.has_action("jump") and Input.is_action_just_pressed("jump"):
		jump()
	if input_enabled and Input.is_action_just_pressed("crouch"):
		press_crouch()
	_slide_cooldown = maxf(0.0, _slide_cooldown - delta)
	_slide_left = maxf(0.0, _slide_left - delta)
	_set_low(_crouch_wanted or _slide_left > 0.0)
	var jumped_this_tick := false
	if is_on_floor():
		_air_jump_used = false
	if input_enabled and _jump_buffer > 0.0:
		var air_jump := not is_on_floor() and double_jump_enabled and not _air_jump_used
		if (is_on_floor() or air_jump) and _can_stand():
			# Jumping out of a crouch or slide stands you up.
			_crouch_wanted = false
			_slide_left = 0.0
			_set_low(false)
			velocity.y = JUMP_VELOCITY * sqrt(mod_jump)
			_jump_buffer = 0.0
			_air_jump_used = air_jump
			jumped_this_tick = true
	_jump_buffer = maxf(0.0, _jump_buffer - delta)
	if _touch_move.length_squared() > 0.001:
		stick = _touch_move
	var forward := Vector3(-sin(_move_yaw), 0.0, -cos(_move_yaw))
	var right := Vector3(cos(_move_yaw), 0.0, -sin(_move_yaw))
	var direction := (right * stick.x + forward * -stick.y).limit_length(1.0)
	if not input_enabled:
		direction = Vector3.ZERO
	var current_planar := Vector3(velocity.x, 0.0, velocity.z)
	var max_speed := MAX_SPEED * speed_factor * mod_speed * (CROUCH_SPEED if crouching else 1.0)
	var acceleration := ACCELERATION * speed_factor * mod_speed
	var target_planar := direction * max_speed
	if direction != Vector3.ZERO and current_planar.length() > 0.1:
		var speed := current_planar.length()
		var current_direction := current_planar / speed
		var turn_amount := TURN_RATE * delta
		var steered_direction := current_direction.slerp(direction, clampf(turn_amount, 0.0, 1.0)).normalized()
		var target_speed := minf(max_speed, speed + acceleration * delta)
		current_planar = steered_direction * target_speed
		current_planar = current_planar.move_toward(target_planar, acceleration * delta * 0.35)
	else:
		current_planar = current_planar.move_toward(target_planar, (acceleration if direction != Vector3.ZERO else DECELERATION * speed_factor * mod_speed) * delta)
	if _slide_left > 0.0:
		var boost := lerpf(1.0, SLIDE_BOOST, _slide_left / SLIDE_TIME)
		current_planar = _slide_direction * MAX_SPEED * speed_factor * mod_speed * boost
	velocity.x = current_planar.x
	velocity.z = current_planar.z
	# Apply gravity every airborne frame, including the upward part of a jump.
	# Previously gravity was only applied once vertical speed became negative,
	# which meant a positive jump velocity never slowed down.
	if not (is_on_floor() and velocity.y <= 0.0 and not jumped_this_tick):
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = 0.0
	move_and_slide()

## Slides when running (or holding movement), otherwise toggles crouch.
func press_crouch() -> void:
	if not input_enabled:
		return
	if _slide_left > 0.0:
		_slide_left = 0.0
	elif can_slide():
		_slide_direction = _slide_start_direction()
		_slide_left = SLIDE_TIME
		_slide_cooldown = SLIDE_TIME + SLIDE_COOLDOWN
		_crouch_wanted = false
	else:
		_crouch_wanted = not _crouch_wanted

func can_slide() -> bool:
	if not is_on_floor() or _slide_cooldown > 0.0:
		return false
	var planar_speed := Vector2(velocity.x, velocity.z).length()
	# Prefer velocity, but also treat active movement input as "moving" so the
	# slide/crouch button does not flicker to crouch while accelerating or
	# when the stick is held and speed is still building.
	if planar_speed > SLIDE_MIN_SPEED:
		return true
	return _has_movement_input()

func _has_movement_input() -> bool:
	if _touch_move.length_squared() > 0.04:
		return true
	var stick := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	return stick.length_squared() > 0.04

func _slide_start_direction() -> Vector3:
	var planar := Vector3(velocity.x, 0.0, velocity.z)
	if planar.length() > SLIDE_MIN_SPEED * 0.5:
		return planar.normalized()
	# Velocity still low — slide in the direction the player is trying to go.
	var stick := _touch_move
	if stick.length_squared() < 0.001:
		stick = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if stick.length_squared() > 0.001:
		var forward := Vector3(-sin(_move_yaw), 0.0, -cos(_move_yaw))
		var right := Vector3(cos(_move_yaw), 0.0, -sin(_move_yaw))
		var direction := (right * stick.x + forward * -stick.y).limit_length(1.0)
		if direction.length_squared() > 0.001:
			return direction.normalized()
	# Fallback: face direction.
	return Vector3(-sin(_move_yaw), 0.0, -cos(_move_yaw))

func crouch_button_text() -> String:
	if _slide_left > 0.0:
		return "SLIDING"
	if can_slide():
		return "SLIDE"
	return "STAND" if crouching else "CROUCH"

## The point the Bean has to be able to see.
func head_position() -> Vector3:
	var height := CROUCH_HEIGHT if crouching else STAND_HEIGHT
	return global_position + Vector3.UP * (height - STAND_HEIGHT * 0.5 - 0.5)

# The feet stay put while the capsule shrinks or grows.
func _set_low(low: bool) -> void:
	if low == crouching or (not low and not _can_stand()):
		return
	crouching = low
	var height := CROUCH_HEIGHT if low else STAND_HEIGHT
	_capsule.height = height
	_collision.position.y = (height - STAND_HEIGHT) * 0.5

func _can_stand() -> bool:
	if not crouching:
		return true
	var shape := CapsuleShape3D.new()
	shape.radius = _capsule.radius - 0.05
	shape.height = STAND_HEIGHT - 0.1
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP * 0.1)
	query.collision_mask = 9
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func _process(delta: float) -> void:
	_eye = move_toward(_eye, CROUCH_EYE_HEIGHT if crouching else EYE_HEIGHT, 6.0 * delta)
	var camera_position := global_position + Vector3.UP * _eye + Vector3.UP * clampf(velocity.y * 0.025, -0.25, 0.25)
	camera.position = Vector3(0.0, EYE_HEIGHT, 0.0)
	if _shake > 0.0:
		_shake = maxf(_shake - SHAKE_DECAY * delta, 0.0)
		var amount := _shake * _shake * SHAKE_METRES
		camera_position += Vector3(randf_range(-amount, amount), randf_range(-amount, amount), randf_range(-amount, amount))
	camera.global_position = camera_position

func _unhandled_input(event: InputEvent) -> void:
	if not look_enabled or not input_enabled:
		return
	var mouse_button := event as InputEventMouseButton
	if mouse_button != null and mouse_button.button_index == MOUSE_BUTTON_RIGHT:
		_right_mouse_look = mouse_button.pressed
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _right_mouse_look else Input.MOUSE_MODE_VISIBLE
		return
	var motion := event as InputEventMouseMotion
	if motion != null:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_apply_look_delta(motion.relative)

func _apply_look_delta(delta_pixels: Vector2) -> void:
	_yaw -= deg_to_rad(delta_pixels.x * sensitivity)
	_pitch -= deg_to_rad(delta_pixels.y * sensitivity)
	_pitch = clampf(_pitch, deg_to_rad(-PITCH_LIMIT), deg_to_rad(PITCH_LIMIT))
	_apply_view_rotation()

func get_horizontal_forward() -> Vector3:
	return Vector3(-sin(_yaw), 0.0, -cos(_yaw)).normalized()

func set_touch_movement(direction: Vector2) -> void:
	_touch_move = direction.limit_length(1.0)

func jump() -> void:
	if input_enabled:
		# Only ask here. _physics_process decides whether a jump is allowed.
		_jump_buffer = JUMP_BUFFER

func handle_touch_look(delta_pixels: Vector2) -> void:
	if look_enabled and input_enabled:
		_apply_look_delta(delta_pixels)

func _apply_view_rotation() -> void:
	camera.rotation = Vector3(_pitch, _yaw, 0.0)
	# Keep movement aligned with the horizontal direction the camera faces.
	# Looking left/right therefore rotates the joystick's forward direction too.
	_move_yaw = _yaw

func set_look_enabled(enabled: bool) -> void:
	look_enabled = enabled
	_right_mouse_look = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func set_sensitivity(value: float) -> void:
	sensitivity = clampf(value, 0.02, 0.5)
	look_settings_changed.emit(sensitivity, view_fov)

func set_fov(value: float) -> void:
	view_fov = clampf(value, 60.0, 110.0)
	camera.fov = view_fov
	look_settings_changed.emit(sensitivity, view_fov)

func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)

func freeze() -> void:
	input_enabled = false
	_touch_move = Vector2.ZERO
	set_look_enabled(false)
	velocity = Vector3.ZERO
	set_physics_process(false)

func unfreeze() -> void:
	input_enabled = true
	_jump_buffer = 0.0
	_air_jump_used = false
	_crouch_wanted = false
	_slide_left = 0.0
	_slide_cooldown = 0.0
	_set_low(false)
	set_physics_process(true)
