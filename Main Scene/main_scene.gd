extends Node2D

@export_group("Physics")

@export var gravity: float = 1500.0
@export_range(0.0, 1.0, 0.05) var bounce: float = 0.45
@export_range(0.0, 1.0, 0.05) var wall_bounce: float = 0.65
@export var ground_friction: float = 1400.0
@export var throw_multiplier: float = 1.2
@export var max_throw_speed: float = 2500.0
@export var min_bounce_speed: float = 110.0

@export_group("Sam Behavior")
@export var speed: float = 120.0
@export var min_walk_distance: float = 100.0
@export var max_walk_distance: float = 500.0

var target: Vector2
var current_position: Vector2
var is_moving: bool = false

@onready var sam: Sam = $Sam

var is_dragging: bool = false
var drag_offset: Vector2i = Vector2i.ZERO

var is_throwing: bool = false

var velocity: Vector2 = Vector2.ZERO
var drag_velocity: Vector2 = Vector2.ZERO

var last_mouse_position: Vector2 = Vector2.ZERO

var flight_screen: Rect2i

@onready var context_menu: SamContextMenu = $ContextMenu
@onready var action_timer: Timer = $Sam/ActionTimer

var behavior_paused: bool = false

@onready var settings_window: SamSettingsWindow = $SettingsWindow
@onready var statistics_window: SamStatisticsWindow = $StatisticsWindow
@onready var achievements_window: SamAchievementsWindow = $AchievementsWindow
@onready var achievement_toast: SamAchievementToast = $AchievementToast
@onready var cursor_controller: SamCursorController = $CursorController
@onready var desktop_controller: SamDesktopController = $DesktopController

func _ready() -> void:
	var window = get_window()

	window.transparent_bg = true
	window.borderless = true
	window.always_on_top = true
	window.unresizable = true

	sam.position = get_viewport_rect().size / 2.0
	
	setup_mouse_passthrough()

	current_position = Vector2(window.position)
	target = current_position
	
	AchievementManager.achievements_unlocked.connect(achievement_toast.show_unlocks)
	AchievementManager.notifications_changed.connect(achievement_toast.set_notifications)
	SettingsManager.settings_changed.connect(apply_settings)
	apply_settings()


func _process(delta: float) -> void:
	var before: Vector2i = get_window().position
	var manual_before: bool = is_dragging or is_throwing
	_update_behavior(delta)
	# Count only autonomous movement, not drag/throw distance.
	if not manual_before and not is_dragging and not is_throwing:
		StatisticsManager.record_distance(Vector2(before).distance_to(Vector2(get_window().position)))


func _update_behavior(delta: float) -> void:
	var blocked: bool = context_menu.visible or settings_window.visible or statistics_window.visible or achievements_window.visible or behavior_paused
	var allowed: bool = not blocked and not is_dragging and not is_throwing
	if desktop_controller.update(delta, allowed):
		cursor_controller.update(delta, false)
		is_moving = false
		current_position = Vector2(get_window().position)
		target = current_position
		return
	if cursor_controller.update(delta, allowed):
		is_moving = false
		current_position = Vector2(get_window().position)
		target = current_position
		return
	if blocked:
		return
	
	if is_dragging:
		update_drag(delta)
		return
		
	if is_throwing:
		var remaining = minf(delta, 0.1)
		while remaining > 0.0001 and is_throwing:
			var step = minf(remaining, 1.0 / 60.0)
			update_throw(step)
			remaining -= step
		return
	
	if not is_moving:
		return

	current_position = current_position.move_toward(target, speed * delta)

	get_window().position = Vector2i(current_position)

	if current_position.distance_to(target) < 1.0:
		is_moving = false
		sam.finish_walk()


func _on_sam_walk_requested() -> void:
	var window = get_window()
	var screen = DisplayServer.screen_get_usable_rect(window.current_screen)

	current_position = Vector2(window.position)
	var direction = Vector2.RIGHT.rotated(randf_range(0.0, TAU))
	var distance = randf_range(min_walk_distance,max_walk_distance)

	var character_rect = get_character_rect()
	target = current_position + direction * distance
	target.x = clampf(target.x, screen.position.x - character_rect.position.x, screen.end.x - character_rect.end.x)
	target.y = clampf(target.y, screen.position.y - character_rect.position.y, screen.end.y - character_rect.end.y)

	sam.set_direction(target.x - current_position.x)

	is_moving = true


func setup_mouse_passthrough() -> void:
	var center = sam.position
	var half_size = Vector2(64, 64)

	get_window().mouse_passthrough = false

	get_window().mouse_passthrough_polygon = PackedVector2Array([
		center + Vector2(-half_size.x, -half_size.y),
		center + Vector2(half_size.x, -half_size.y),
		center + Vector2(half_size.x, half_size.y),
		center + Vector2(-half_size.x, half_size.y)
	])


func _input(event: InputEvent) -> void:
	if not event is InputEventMouseButton:
		return

	if context_menu.visible or settings_window.visible or statistics_window.visible or achievements_window.visible:
		return

	match event.button_index:
		MOUSE_BUTTON_LEFT:
			if behavior_paused:
				return

			if event.pressed:
				start_drag()
			elif is_dragging:
				finish_drag()

		MOUSE_BUTTON_RIGHT:
			if not event.pressed and not is_dragging:
				context_menu.open_menu(behavior_paused)
				get_viewport().set_input_as_handled()


func start_drag() -> void:
	if is_dragging:
		return
	desktop_controller.cancel()
	cursor_controller.cancel()
	is_dragging = true
	is_moving = false
	is_throwing = false
	
	velocity = Vector2.ZERO
	drag_velocity = Vector2.ZERO
	
	last_mouse_position = Vector2(DisplayServer.mouse_get_position())
	
	drag_offset = (DisplayServer.mouse_get_position() - get_window().position)
	
	sam.start_drag()


func finish_drag() -> void:
	if not is_dragging:
		return

	if not SettingsManager.values["throw_enabled"]:
		stop_movement()
		sam.finish_drag()
		return

	is_dragging = false
	is_throwing = true
	StatisticsManager.increment("throws")

	current_position = Vector2(get_window().position)
	velocity = drag_velocity * throw_multiplier
	velocity = velocity.limit_length(max_throw_speed)
	flight_screen = DisplayServer.screen_get_usable_rect(get_window().current_screen)

	sam.start_throw()


func update_drag(delta: float) -> void:
	if not (DisplayServer.mouse_get_button_state()& MOUSE_BUTTON_MASK_LEFT):
		finish_drag()
		return

	var mouse_position = Vector2(DisplayServer.mouse_get_position())
	var mouse_velocity = (mouse_position - last_mouse_position) / maxf(delta, 0.001)
	drag_velocity = drag_velocity.lerp(mouse_velocity,1.0 - exp(-20.0 * delta))
	last_mouse_position = mouse_position
	get_window().position = (Vector2i(mouse_position) - drag_offset)
	current_position = Vector2(get_window().position)
	
func update_throw(delta: float) -> void:
	var window = get_window()

	velocity.y += gravity * delta
	current_position += velocity * delta

	var character_rect = get_character_rect()

	var min_x = (flight_screen.position.x - character_rect.position.x)
	var min_y = (flight_screen.position.y - character_rect.position.y)
	var max_x = maxf(min_x, flight_screen.end.x - character_rect.end.x)
	var max_y = maxf(min_y, flight_screen.end.y - character_rect.end.y)

	if current_position.x < min_x:
		current_position.x = min_x
		if velocity.x < 0:
			velocity.x *= -wall_bounce

	if current_position.x > max_x:
		current_position.x = max_x
		if velocity.x > 0:
			velocity.x *= -wall_bounce

	if current_position.y < min_y:
		current_position.y = min_y
		if velocity.y < 0:
			velocity.y *= -bounce

	if current_position.y >= max_y:
		current_position.y = max_y
		if velocity.y > 0:
			if velocity.y > min_bounce_speed:
				velocity.y *= -bounce
			else:
				velocity.y = 0.0

		if velocity.y == 0.0:
			velocity.x = move_toward(velocity.x, 0.0, ground_friction * delta)

	window.position = Vector2i(current_position.round())

	if current_position.y >= max_y:
		if absf(velocity.x) < 20.0 and velocity.y == 0.0:
			finish_throw()

func finish_throw() -> void:
	is_throwing = false
	is_moving = false

	velocity = Vector2.ZERO
	drag_velocity = Vector2.ZERO

	target = current_position

	sam.finish_throw()

func get_character_rect() -> Rect2:
	var polygon = get_window().mouse_passthrough_polygon

	if polygon.is_empty():
		return Rect2(Vector2.ZERO, Vector2(get_window().size))

	var rect = Rect2(polygon[0], Vector2.ZERO)

	for point in polygon:
		rect = rect.expand(point)

	return rect


func _on_context_menu_action_requested(action: int) -> void:
	match action:
		SamContextMenu.Action.SLEEP:
			stop_movement()
			behavior_paused = false
			sam.state_machine.set_state(SamStateMachine.State.SLEEP)

		SamContextMenu.Action.WAKE_UP:
			stop_movement()
			behavior_paused = false
			sam.state_machine.set_state(SamStateMachine.State.IDLE)

		SamContextMenu.Action.PAUSE:
			behavior_paused = not behavior_paused
			stop_movement()

			sam.state_machine.set_state(SamStateMachine.State.IDLE)

		SamContextMenu.Action.STOP_REAL:
			RamManager.configure_mode(false, RamManager.real_limit_mb)

		SamContextMenu.Action.EXIT:
			get_tree().quit()
		
		SamContextMenu.Action.RELEASE_RAM:
			RamManager.confiscate_ram()
			if not is_throwing and not is_dragging and not behavior_paused:
				stop_movement()
				sam.state_machine.set_state(SamStateMachine.State.ANGRY)
		
		SamContextMenu.Action.TALK:
			if not is_throwing and not is_dragging:
				sam.speech_bubble.say_random()
				
		SamContextMenu.Action.SETTINGS:
			settings_window.open_settings.call_deferred()

		SamContextMenu.Action.STATISTICS:
			statistics_window.open_statistics.call_deferred()

		SamContextMenu.Action.ACHIEVEMENTS:
			achievements_window.open_achievements.call_deferred()
		
	_on_context_menu_visibility_changed()


func _on_context_menu_visibility_changed() -> void:
	action_timer.paused = (context_menu.visible or settings_window.visible or statistics_window.visible or achievements_window.visible or behavior_paused)
	if context_menu.visible:
		desktop_controller.cancel()
		cursor_controller.cancel()
		sam.speech_bubble._on_speech_timer_timeout()


func stop_movement() -> void:
	desktop_controller.cancel()
	cursor_controller.cancel()
	is_moving = false
	is_dragging = false
	is_throwing = false

	velocity = Vector2.ZERO
	drag_velocity = Vector2.ZERO

	current_position = Vector2(get_window().position)
	target = current_position


func _on_settings_window_visibility_changed() -> void:
	action_timer.paused = (
		context_menu.visible
		or settings_window.visible
		or statistics_window.visible
		or achievements_window.visible
		or behavior_paused
	)

	if context_menu.visible or settings_window.visible or statistics_window.visible or achievements_window.visible:
		desktop_controller.cancel()
		cursor_controller.cancel()
		sam.speech_bubble._on_speech_timer_timeout()

func apply_settings() -> void:
	var data = SettingsManager.values
	speed = float(data["movement_speed"])

	Engine.max_fps = int(data["max_fps"])
	
	get_window().always_on_top = bool(data["always_on_top"])
	sam.speech_bubble.always_on_top = bool(data["always_on_top"])

	if not data["speech_enabled"]:
		sam.speech_bubble._on_speech_timer_timeout()

	if not data["movement_enabled"] and is_moving:
		stop_movement()
		sam.finish_walk()

	if not data["throw_enabled"] and is_throwing:
		stop_movement()
		sam.finish_drag()
