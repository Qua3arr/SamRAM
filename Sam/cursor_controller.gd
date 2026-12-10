extends Node
class_name SamCursorController

@export var idle_before_grab: float = 3.0
@export var chase_radius: float = 320.0
@export var chase_speed: float = 190.0
@export var escape_speed: float = 240.0

const State = SamStateMachine.State
const GRAB_DURATION: float = 0.6
const GRAB_DISTANCE: float = 60.0
const GRAB_COOLDOWN: float = 60.0

@onready var sam: Sam = $"../Sam"

var last_mouse: Vector2i
var idle_time: float = 0.0
var next_check: float = 1.0
var cooldown: float = 0.0
var grab_cooldown: float = 0.0
var elapsed: float = 0.0
var position_float: Vector2
var escape_target: Vector2
var wants_grab: bool = false
var chase_timeout: float = 6.0
var expected_mouse: Vector2i
var grab_start: Vector2i
var grab_window_start: Vector2i
var grab_offset: Vector2i
var _grab_counted: bool = false


func _ready() -> void:
	last_mouse = DisplayServer.mouse_get_position()


func is_active() -> bool:
	return sam.state_machine.current_state in [State.CHASE_CURSOR, State.RUN_AWAY, State.GRAB_CURSOR]


func cancel(reset_idle: bool = true) -> void:
	wants_grab = false
	if reset_idle:
		idle_time = 0.0
	cooldown = maxf(cooldown, 8.0)
	last_mouse = DisplayServer.mouse_get_position()
	if is_active():
		sam.speech_bubble._on_speech_timer_timeout()
		sam.state_machine.set_state(State.IDLE)


# MainScene calls this before its regular movement/physics.
# True means this component owns window movement for this frame.
func update(delta: float, allowed: bool) -> bool:
	var mouse: Vector2i = DisplayServer.mouse_get_position()
	var previous_mouse: Vector2i = last_mouse
	last_mouse = mouse
	var buttons_down: bool = DisplayServer.mouse_get_button_state() != 0
	var state = sam.state_machine.current_state
	var active: bool = is_active()
	var activity: float = SettingsManager.activity_rate("desktop")

	if not allowed or activity <= 0.0 or not SettingsManager.values["cursor_interactions_enabled"] or not SettingsManager.values["movement_enabled"]:
		if active:
			cancel()
		idle_time = 0.0
		return false

	if buttons_down or Input.is_physical_key_pressed(KEY_ESCAPE):
		if active:
			cancel()
		idle_time = 0.0
		return active

	cooldown = maxf(0.0, cooldown - delta)
	grab_cooldown = maxf(0.0, grab_cooldown - delta)
	if state != State.GRAB_CURSOR:
		if mouse != previous_mouse:
			idle_time = 0.0
		else:
			idle_time += delta

	if active:
		elapsed += delta
		match state:
			State.CHASE_CURSOR:
				update_chase(delta, mouse)
			State.RUN_AWAY:
				if elapsed > 1.5 or move_window(escape_target, escape_speed, delta):
					cancel()
			State.GRAB_CURSOR:
				update_grab(mouse)
		return true

	if state != State.IDLE and state != State.WALK:
		return false
	if cooldown > 0.0:
		return false

	next_check -= delta * activity
	if next_check > 0.0:
		return false
	next_check = 1.0

	var center: Vector2 = get_center()
	var distance: float = center.distance_to(Vector2(mouse))
	var screen: Rect2i = ScreenManager.current_area(get_window(), sam.get_body_bounds_in_window())
	if not screen.has_point(mouse) and not ScreenManager.enabled():
		return false

	if idle_time >= idle_before_grab and grab_cooldown <= 0.0 and can_attempt_grab():
		begin_chase(true)
		return true

	# Scale personal space with the pet, not the desktop itself.
	var factor: float = sam.get_character_scale()
	# Dodge only if the pointer is moving closer, not when it is already on Sam.
	if distance > 75.0 * factor and distance < 145.0 * factor and mouse != previous_mouse and distance + 2.0 < center.distance_to(Vector2(previous_mouse)) and randf() < 0.30:
		begin_escape(mouse)
		return true

	if state == State.IDLE and distance > 85.0 * factor and distance <= chase_radius and randf() < 0.25:
		begin_chase(false)
		return true

	return false


func get_center() -> Vector2:
	return Vector2(get_window().position) + sam.position


func clamp_window(point: Vector2) -> Vector2:
	var window: Window = get_window()
	var screen: Rect2i = ScreenManager.current_area(window, sam.get_body_bounds_in_window())
	return ScreenManager.destination(Vector2(window.position), point, sam.get_body_bounds_in_window(), screen)


func move_window(destination: Vector2, speed: float, delta: float) -> bool:
	destination = clamp_window(destination)
	var old: Vector2 = position_float
	if ScreenManager.enabled():
		position_float = ScreenManager.walk_step(position_float, destination, speed * delta, sam.get_body_bounds_in_window(), ScreenManager.current_area(get_window(), sam.get_body_bounds_in_window()))
	else:
		position_float = position_float.move_toward(destination, speed * delta)
	sam.set_direction((position_float - old).x if ScreenManager.enabled() else destination.x - old.x)
	get_window().position = Vector2i(position_float.round())
	return position_float.distance_to(destination) < 1.0


func begin_chase(for_grab: bool) -> void:
	wants_grab = for_grab
	elapsed = 0.0
	position_float = Vector2(get_window().position)
	chase_timeout = 6.0
	if ScreenManager.enabled():
		chase_timeout = maxf(6.0, minf(18.0, get_center().distance_to(Vector2(last_mouse)) / maxf(chase_speed, 1.0) * 2.0 + 3.0))
	if for_grab:
		grab_cooldown = GRAB_COOLDOWN
		chase_timeout = maxf(chase_timeout, get_center().distance_to(Vector2(last_mouse)) / maxf(chase_speed, 1.0) + 3.0)
		print("[Cursor] Approaching idle cursor")
	sam.state_machine.set_state(State.CHASE_CURSOR)


func update_chase(delta: float, mouse: Vector2i) -> void:
	if wants_grab and (idle_time < idle_before_grab or not can_attempt_grab()):
		cancel()
		return
	if elapsed > chase_timeout:
		cancel(wants_grab)
		return
	var screen: Rect2i = ScreenManager.current_area(get_window(), sam.get_body_bounds_in_window())
	if not screen.has_point(mouse) and not ScreenManager.enabled():
		cancel()
		return
	var offset: Vector2 = get_center() - Vector2(mouse)
	if offset.length_squared() < 1.0:
		offset = Vector2.LEFT
	# Stay outside the clickable rectangle instead of covering the pointer.
	var direction: Vector2 = offset.normalized()
	# Keep the pointer outside the enlarged pet's input polygon.
	var half: Vector2 = sam.get_input_half_size()
	var polygon: PackedVector2Array = get_window().mouse_passthrough_polygon
	if not polygon.is_empty():
		var bounds := Rect2(polygon[0], Vector2.ZERO)
		for vertex in polygon:
			bounds = bounds.expand(vertex)
		half = bounds.size * 0.5
	var margin: float = minf((half.x + 14.0) / maxf(absf(direction.x), 0.001), (half.y + 14.0) / maxf(absf(direction.y), 0.001))
	var destination: Vector2 = Vector2(mouse) + direction * margin - sam.position
	if move_window(destination, chase_speed, delta):
		if wants_grab and get_center().distance_to(Vector2(mouse)) <= margin + 2.0:
			if can_grab():
				begin_grab(mouse)
			else:
				cancel()
				sam.speech_bubble.say_auto("Almost got you!")
				print("[Cursor] Reached cursor; real move skipped (no focus)")
		else:
			cancel(wants_grab)


func begin_escape(mouse: Vector2i) -> void:
	elapsed = 0.0
	position_float = Vector2(get_window().position)
	var direction: Vector2 = (get_center() - Vector2(mouse)).normalized()
	escape_target = clamp_window(position_float + direction * 210.0)
	sam.state_machine.set_state(State.RUN_AWAY)


func can_attempt_grab() -> bool:
	return SettingsManager.cursor_grab_enabled and not get_window().unfocusable and OS.get_name() == "Windows" and DisplayServer.has_feature(DisplayServer.FEATURE_MOUSE_WARP)


func can_grab() -> bool:
	return can_attempt_grab() and get_window().has_focus()


func begin_grab(mouse: Vector2i) -> void:
	if not can_grab():
		cancel()
		return
	var window: Window = get_window()
	var screen: Rect2i = ScreenManager.current_area(window, sam.get_body_bounds_in_window())
	if not screen.has_point(mouse):
		cancel()
		return
	var start: Vector2 = Vector2(window.position)
	var left: float = minf(GRAB_DISTANCE, minf(float(mouse.x - screen.position.x), start.x - sam.clamp_window_position(start + Vector2(-GRAB_DISTANCE, 0), screen).x))
	var right: float = minf(GRAB_DISTANCE, minf(float(screen.end.x - 1 - mouse.x), sam.clamp_window_position(start + Vector2(GRAB_DISTANCE, 0), screen).x - start.x))
	var displacement: float = right if right >= left else -left
	if absf(displacement) < 12.0:
		cancel()
		return
	_grab_counted = false
	grab_start = mouse
	expected_mouse = mouse
	grab_window_start = window.position
	grab_offset = Vector2i(int(displacement), 0)
	elapsed = 0.0
	sam.set_direction(displacement)
	sam.state_machine.set_state(State.GRAB_CURSOR)
	print("[Cursor] Grab started")


func update_grab(mouse: Vector2i) -> void:
	# Never fight the user's mouse movement, grab input, click or steal focus.
	if not can_grab() or mouse != expected_mouse or elapsed > 1.0:
		cancel()
		return
	var progress: float = clampf(elapsed / GRAB_DURATION, 0.0, 1.0)
	var displacement: Vector2i = Vector2i((Vector2(grab_offset) * progress).round())
	var desired: Vector2i = grab_start + displacement
	var window: Window = get_window()
	if desired != expected_mouse:
		# DisplayServer.warp_mouse is relative to the focused game window.
		DisplayServer.warp_mouse(desired - window.position)
		if DisplayServer.mouse_get_position() != desired:
			cancel()
			return
		if not _grab_counted:
			StatisticsManager.increment("cursor_grabs")
			_grab_counted = true
		expected_mouse = desired
		last_mouse = desired
		window.position = grab_window_start + displacement
	if progress >= 1.0:
		cancel()
