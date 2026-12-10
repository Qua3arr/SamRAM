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

var is_throwing: bool = false

var velocity: Vector2 = Vector2.ZERO
var drag_velocity: Vector2 = Vector2.ZERO

var last_mouse_position: Vector2 = Vector2.ZERO

var flight_screen: Rect2i

@onready var context_menu: SamContextMenu = $ContextMenu
@onready var action_timer: Timer = $Sam/ActionTimer

var behavior_paused: bool = false
var sam_hidden: bool = false
var window_minimized: bool = false
var _menu_navigation_pending: bool = false
var _guide: Window
var _ram_indicator: Window
const BASE_PET_WINDOW_SIZE: int = 288
var _applied_character_size: int = 0
var _sleep_support_active: bool = false
var _sleep_floor_y: float = 0.0
var _sleep_center_x: float = 0.0
var _last_input_rect: Rect2i = Rect2i()
var _rotated_input: bool = false
var _last_multi_monitor: bool = false
var _last_activity_mode: int = 2

@onready var settings_window: SamSettingsWindow = $SettingsWindow
@onready var statistics_window: SamStatisticsWindow = $StatisticsWindow
@onready var achievements_window: SamAchievementsWindow = $AchievementsWindow
@onready var about_window: SamAboutWindow = $AboutWindow
@onready var ramind_window: SamRAMindWindow = $RAMindWindow
@onready var achievement_toast: SamAchievementToast = $AchievementToast
@onready var cursor_controller: SamCursorController = $CursorController
@onready var desktop_controller: SamDesktopController = $DesktopController
@onready var window_controller = $WindowController
@onready var tray_controller: SamTrayController = $TrayController

func _ready() -> void:
	if not SystemManager.instance_allowed:
		hide()
		set_process(false)
		set_process_input(false)
		return
	var window = get_window()

	window.transparent_bg = true
	window.borderless = true
	window.always_on_top = true
	window.unresizable = true
	# The pet is scaled explicitly; prevent automatic viewport stretching.
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED

	sam.position = get_viewport_rect().size / 2.0
	sam.rig.pose_updated.connect(_on_pose_updated)
	
	setup_mouse_passthrough()

	current_position = Vector2(window.position)
	target = current_position
	
	StatisticsManager.progress_replaced.connect(_on_progress_replaced)
	AchievementManager.achievements_unlocked.connect(_on_achievements_unlocked)
	AchievementManager.notifications_changed.connect(achievement_toast.set_notifications)
	SettingsManager.settings_changed.connect(apply_settings)
	apply_settings()
	DatacenterManager.attach(self)
	_ram_indicator = preload("res://UI/ram_indicator.gd").new()
	add_child(_ram_indicator)
	var hide_index: int = context_menu.get_item_index(SamContextMenu.Action.TOGGLE_VISIBILITY)
	if hide_index >= 0:
		context_menu.set_item_disabled(hide_index, not tray_controller.available)
	tray_controller.refresh(sam_hidden or window_minimized, behavior_paused)
	_guide = preload("res://UI/welcome_window.gd").new()
	add_child(_guide)
	_guide.visibility_changed.connect(_on_settings_window_visibility_changed)
	RamManager.real_mode_stopped.connect(_on_ram_session_ended)
	ramind_window.training_completed.connect(_on_training_completed)
	AgiManager.milestone_reached.connect(_on_agi_milestone)
	if not bool(SettingsManager.values.get("welcome_seen", false)) and DisplayServer.get_name() != "headless":
		_guide.call_deferred("open_guide")


func _on_ram_session_ended(reason: String) -> void:
	if not sam_hidden and not window_minimized:
		achievement_toast.show_event("RAM session", reason)


func _on_training_completed(real: bool) -> void:
	if not sam_hidden and not window_minimized:
		achievement_toast.show_event("RAMind", "RAMind training complete." if real else "Virtual training complete.")


func _on_agi_milestone(percent: int) -> void:
	if percent == 100:
		DatacenterManager.refresh_display()
		return
	if not sam_hidden and not window_minimized:
		achievement_toast.show_event("AGI research", "AGI milestone: %d%%", percent)


func _try_agi_finale() -> void:
	if AgiManager.progress() < 100.0 or int(StatisticsManager.values["agi_complete_announced"]) != 0:
		return
	if RamManager.real_mode or is_dragging or is_throwing or is_moving or sam.state_machine.current_state != SamStateMachine.State.IDLE:
		return
	StatisticsManager.values["agi_complete_announced"] = 1
	StatisticsManager.save_progress()
	sam.state_machine.set_state(SamStateMachine.State.AGI_CELEBRATE)
	sam.speech_bubble.say("AGI achieved! Your RAM made history.")
	AudioManager.play_effect("agi_complete", "notifications")
	achievement_toast.show_event("AGI research", "AGI achieved! The adventure continues.")
	DatacenterManager.refresh_display()

func _guide_open() -> bool:
	return is_instance_valid(_guide) and _guide.visible


func _process(delta: float) -> void:
	# Check the actual native window mode, not focus or Node2D visibility.
	# Minimized Windows windows can report off-screen positions.
	var minimized_changed: bool = _sync_window_minimized()
	if sam_hidden or window_minimized or behavior_paused:
		if RamManager.real_mode:
			RamManager.configure_mode(false, RamManager.real_limit_mb)
		ramind_window.stop_training()
	_update_frame_budget()
	if minimized_changed or window_minimized:
		_update_ram_indicator(false)
		AudioManager.set_blocked(true)
		DatacenterManager.set_display(false, false)
		sam.set_visual_paused(window_minimized or _behavior_blocked())
		return
	var blocked: bool = _behavior_blocked()
	if not blocked and bool(SettingsManager.values["performance_monitor"]):
		statistics_window.capture_pet_performance()
	AudioManager.set_blocked(blocked)
	DatacenterManager.set_display(not sam_hidden, bool(SettingsManager.values["always_on_top"]))
	sam.set_visual_paused(blocked)
	if not blocked:
		DatacenterManager.tick(delta)
		AgiManager.tick(delta)
		_try_agi_finale()
		if sam.state_machine.current_state in [SamStateMachine.State.INFRA_WALK, SamStateMachine.State.BUILD_SERVER] and (RamManager.real_mode or not StatisticsManager.auto_infrastructure or DatacenterManager.pending.is_empty() or not bool(SettingsManager.values["movement_enabled"])):
			stop_movement()
			sam.state_machine.set_state(SamStateMachine.State.IDLE)
	if not _behavior_blocked() and not is_dragging and not is_throwing and sam.rig.current_pose == &"Sleep" and not _sleep_support_active:
		_sleep_support_active = true
		_sleep_floor_y = float(get_window().position.y) + sam.get_body_bounds_in_window().end.y
		_sleep_center_x = float(get_window().position.x) + sam.position.x
	# Paused utility windows and hidden pets need no motion/audio sampling.
	# Controllers are cancelled when entering a blocked state.
	if blocked:
		_update_ram_indicator(false)
		AudioManager.tick(0.0, sam.state_machine.current_state, sam.rig.current_pose, 0.0, 0.0, 0.0, true, false)
		return
	var before: Vector2i = get_window().position
	var manual_before: bool = is_dragging or is_throwing
	var distance: float = 0.0
	_update_behavior(delta)
	# Count only autonomous movement, not drag/throw distance.
	if not manual_before and not is_dragging and not is_throwing:
		distance = Vector2(before).distance_to(Vector2(get_window().position))
		StatisticsManager.record_distance(distance)
		if not _behavior_blocked():
			sam.set_movement_speed(distance / maxf(delta, 0.001), delta)
	var anim_player: AnimationPlayer = sam.rig.player
	var pose: StringName = sam.rig.current_pose
	var anim_time: float = anim_player.current_animation_position if anim_player.is_playing() else 0.0
	var anim_length: float = anim_player.current_animation_length if anim_player.is_playing() else 0.0
	var moved: float = distance if not manual_before and not is_dragging and not is_throwing else 0.0
	AudioManager.tick(delta, sam.state_machine.current_state, pose, anim_time, anim_length, moved, _behavior_blocked(), sam.speech_bubble.visible)
	_update_ram_indicator(not _behavior_blocked() and not is_dragging and not is_throwing)


func _update_ram_indicator(allowed: bool) -> void:
	if is_instance_valid(_ram_indicator):
		_ram_indicator.call("update_indicator", sam, allowed)


func _update_behavior(delta: float) -> void:
	var blocked: bool = _behavior_blocked()
	var allowed: bool = not blocked and not is_dragging and not is_throwing and not _sleep_support_active and sam.state_machine.current_state != SamStateMachine.State.AGI_CELEBRATE
	if window_controller.update(delta, allowed):
		desktop_controller.update(delta, false)
		cursor_controller.update(delta, false)
		is_moving = false
		current_position = Vector2(get_window().position)
		target = current_position
		return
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

	var old_position: Vector2 = current_position
	var bounds: Rect2 = sam.get_body_bounds_in_window()
	var area: Rect2i = ScreenManager.current_area(get_window(), bounds)
	if ScreenManager.enabled():
		current_position = ScreenManager.walk_step(current_position, target, speed * delta, bounds, area)
		sam.set_direction(current_position.x - old_position.x)
		if current_position.distance_to(old_position) < 0.0001 and current_position.distance_to(target) >= 1.0:
			target = current_position
	else:
		current_position = current_position.move_toward(target, speed * delta)

	_set_native_position(Vector2i(current_position.round()))

	if current_position.distance_to(target) < 1.0:
		is_moving = false
		if sam.state_machine.current_state == SamStateMachine.State.INFRA_WALK:
			sam.set_direction(DatacenterManager.project_center().x - (current_position.x + sam.position.x))
		sam.finish_walk()


func _on_sam_walk_requested() -> void:
	_sleep_support_active = false
	var window = get_window()
	var screen = ScreenManager.current_area(window, sam.get_body_bounds_in_window())

	current_position = Vector2(window.position)
	var direction = Vector2.RIGHT.rotated(randf_range(0.0, TAU))
	var distance = randf_range(min_walk_distance,max_walk_distance)

	if sam.state_machine.current_state == SamStateMachine.State.INFRA_WALK:
		var rack_center: Vector2 = DatacenterManager.project_center()
		# Walk beside the rack, keeping feet on its support line.
		var bounds: Rect2 = sam.get_body_bounds_in_window()
		var beside := Vector2(rack_center.x - float(DatacenterManager.RACK_SIZE.x) * 0.5 - bounds.size.x * 0.5 - 8.0, rack_center.y + float(DatacenterManager.RACK_SIZE.y) * 0.5)
		target = sam.clamp_window_position(beside - Vector2(bounds.get_center().x, bounds.end.y), screen)
	else:
		var desired: Vector2 = current_position + direction * distance
		# Occasionally choose a distant reachable monitor rather than waiting for a random step across a seam.
		if ScreenManager.enabled() and randf() < 0.18:
			var other: Array[Rect2] = []
			for area in ScreenManager.areas():
				if Rect2i(area) != screen:
					other.append(area)
			if not other.is_empty():
				var area: Rect2 = other.pick_random()
				desired = area.get_center() - sam.get_body_bounds_in_window().get_center()
		target = ScreenManager.destination(current_position, desired, sam.get_body_bounds_in_window(), screen)

	sam.set_direction(target.x - current_position.x)

	is_moving = true


func setup_mouse_passthrough() -> void:
	var window: Window = get_window()
	if sam_hidden:
		window.mouse_passthrough_polygon = PackedVector2Array()
		window.mouse_passthrough = true
		_last_input_rect = Rect2i()
		return
	var center: Vector2 = sam.position
	var half_size: Vector2 = sam.get_input_half_size()
	var rect := Rect2(center - half_size, half_size * 2.0)
	_rotated_input = sam.rig.has_rotated_bounds()
	if _rotated_input:
		# During suspension and lying down, follow the rotated silhouette instead
		# of clipping it to the old upright rectangle. Include emotion symbols.
		rect = sam.get_body_bounds_in_window().grow(26.0 * sam.get_character_scale())
		# Include active effect sprites, notably upright Zzz above a lying head.
		for effect in [sam.rig.fx_zzz, sam.rig.fx_sweat, sam.rig.fx_angry]:
			if effect.visible:
				var effect_rect: Rect2 = effect.global_transform * effect.get_rect()
				rect = rect.merge(effect_rect)
	rect = rect.intersection(Rect2(Vector2.ZERO, Vector2(window.size)))
	var next_rect := Rect2i(Vector2i(rect.position.floor()), Vector2i(rect.end.ceil() - rect.position.floor()))
	if window.mouse_passthrough:
		window.mouse_passthrough = false
	if next_rect == _last_input_rect:
		return
	_last_input_rect = next_rect
	var a: Vector2 = Vector2(next_rect.position)
	var b: Vector2 = Vector2(next_rect.end)
	window.mouse_passthrough_polygon = PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)])

func _set_native_position(point: Vector2i) -> void:
	var window: Window = get_window()
	if window.position != point:
		window.position = point


func _on_pose_updated() -> void:
	if sam_hidden or window_minimized or _behavior_blocked():
		return
	var window: Window = get_window()
	if is_dragging:
		var mouse: Vector2 = Vector2(DisplayServer.mouse_get_position())
		_set_native_position(Vector2i((mouse - sam.get_grab_anchor_in_window()).round()))
		current_position = Vector2(window.position)
	elif _sleep_support_active and not is_throwing:
		# Keep the same support line while lying down or rising; don't pin a
		# standing rectangle to the screen floor after the pose has rotated.
		var bounds: Rect2 = sam.get_body_bounds_in_window()
		var desired := Vector2(_sleep_center_x - sam.position.x, _sleep_floor_y - bounds.end.y)
		var screen: Rect2i = ScreenManager.current_area(window, sam.get_body_bounds_in_window())
		_set_native_position(Vector2i(sam.clamp_window_position(desired, screen).round()))
		current_position = Vector2(window.position)
		target = current_position
		if not sam.rig.is_sleep_transition() and not sam.rig.has_rotated_bounds():
			_sleep_support_active = false
	elif is_throwing and (sam.rig.has_rotated_bounds() or _rotated_input):
		# Recheck after the current pose, since throw integration ran before
		# the rig animation this frame. Keep the physics accumulator in sync.
		current_position = ScreenManager.clamp_position(current_position, sam.get_body_bounds_in_window(), flight_screen)
		_set_native_position(Vector2i(current_position.round()))
	elif not is_throwing and not is_moving and (sam.rig.has_rotated_bounds() or _rotated_input):
		# Release with throw disabled: keep the recovering pose on-screen.
		var screen: Rect2i = ScreenManager.current_area(window, sam.get_body_bounds_in_window())
		_set_native_position(Vector2i(sam.clamp_window_position(Vector2(window.position), screen).round()))
		current_position = Vector2(window.position)
	if sam.rig.has_rotated_bounds() or _rotated_input:
		setup_mouse_passthrough()


func _input(event: InputEvent) -> void:
	if sam_hidden or window_minimized or _menu_navigation_pending or not event is InputEventMouseButton:
		return

	if context_menu.visible or settings_window.visible or statistics_window.visible or achievements_window.visible or about_window.visible or ramind_window.visible or _guide_open():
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
				_open_context_menu()
				get_viewport().set_input_as_handled()


func start_drag() -> void:
	if is_dragging:
		return
	_sleep_support_active = false
	window_controller.cancel()
	desktop_controller.cancel()
	cursor_controller.cancel()
	is_dragging = true
	is_moving = false
	is_throwing = false
	
	velocity = Vector2.ZERO
	drag_velocity = Vector2.ZERO
	
	last_mouse_position = Vector2(DisplayServer.mouse_get_position())
	
	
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
	flight_screen = ScreenManager.current_area(get_window(), sam.get_body_bounds_in_window())

	sam.start_throw()
	sam.set_flight_velocity(velocity)


func update_drag(delta: float) -> void:
	if not (DisplayServer.mouse_get_button_state()& MOUSE_BUTTON_MASK_LEFT):
		finish_drag()
		return

	var mouse_position = Vector2(DisplayServer.mouse_get_position())
	var mouse_velocity = (mouse_position - last_mouse_position) / maxf(delta, 0.001)
	drag_velocity = drag_velocity.lerp(mouse_velocity,1.0 - exp(-20.0 * delta))
	last_mouse_position = mouse_position
	# The rig evaluates the spring and limb angles after this callback.
	# _on_pose_updated moves the native window to the NEW bone anchor.
	current_position = Vector2(get_window().position)
	
func update_throw(delta: float) -> void:
	var window = get_window()

	velocity.y += gravity * delta
	sam.set_flight_velocity(velocity)
	if ScreenManager.enabled():
		_update_multi_throw(delta)
		return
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
			AudioManager.impact(velocity.y)
			if velocity.y > min_bounce_speed:
				velocity.y *= -bounce
			else:
				velocity.y = 0.0

		if velocity.y == 0.0:
			velocity.x = move_toward(velocity.x, 0.0, ground_friction * delta)

	_set_native_position(Vector2i(current_position.round()))

	if current_position.y >= max_y:
		if absf(velocity.x) < 20.0 and velocity.y == 0.0:
			finish_throw()

func _update_multi_throw(delta: float) -> void:
	var bounds: Rect2 = get_character_rect()
	current_position = ScreenManager.clamp_position(current_position, bounds, flight_screen)
	var old: Vector2 = current_position
	current_position = ScreenManager.axis_step(old, velocity.x * delta, 0, bounds, flight_screen)
	if absf(current_position.x - old.x - velocity.x * delta) > 0.01:
		velocity.x *= -wall_bounce
	old = current_position
	current_position = ScreenManager.axis_step(old, velocity.y * delta, 1, bounds, flight_screen)
	if absf(current_position.y - old.y - velocity.y * delta) > 0.01:
		if velocity.y > 0.0:
			AudioManager.impact(velocity.y)
			velocity.y = -velocity.y * bounce if velocity.y > min_bounce_speed else 0.0
		elif velocity.y < 0.0:
			velocity.y *= -bounce
	var supported: bool = ScreenManager.axis_step(current_position, 0.5, 1, bounds, flight_screen).y <= current_position.y + 0.01
	if supported and is_zero_approx(velocity.y):
		velocity.x = move_toward(velocity.x, 0.0, ground_friction * delta)
	_set_native_position(Vector2i(current_position.round()))
	if supported and is_zero_approx(velocity.y) and absf(velocity.x) < 20.0:
		finish_throw()

# Autonomous dismount uses the existing throw integration, but is not a user throw.
func start_window_drop() -> void:
	if not bool(SettingsManager.values["throw_enabled"]):
		sam.state_machine.set_state(SamStateMachine.State.IDLE)
		return
	_sleep_support_active = false
	is_moving = false
	is_dragging = false
	is_throwing = true
	current_position = Vector2(get_window().position)
	flight_screen = ScreenManager.current_area(get_window(), sam.get_body_bounds_in_window())
	velocity = Vector2(70.0 * sam.rig.facing, -95.0)
	sam.start_throw()
	sam.set_flight_velocity(velocity)

func finish_throw() -> void:
	is_throwing = false
	is_moving = false

	velocity = Vector2.ZERO
	drag_velocity = Vector2.ZERO

	target = current_position
	if sam.rig.has_rotated_bounds():
		_sleep_support_active = true
		_sleep_floor_y = float(get_window().position.y) + sam.get_body_bounds_in_window().end.y
		_sleep_center_x = float(get_window().position.x) + sam.position.x
	sam.finish_throw()

func get_character_rect() -> Rect2:
	# Screen collisions use the stable body silhouette, not the input region.
	return sam.get_body_bounds_in_window()


func _on_context_menu_action_requested(action: int) -> void:
	if statistics_window.has_active_dialog() and action != SamContextMenu.Action.EXIT:
		return
	_sync_window_minimized()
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

		SamContextMenu.Action.TOGGLE_VISIBILITY:
			if window_minimized:
				get_window().mode = Window.MODE_WINDOWED
				if sam_hidden:
					_set_sam_hidden(false)
				_sync_window_minimized()
			else:
				_set_sam_hidden(not sam_hidden)

		SamContextMenu.Action.STOP_REAL:
			if RamManager.real_mode:
				RamManager.configure_mode(false, RamManager.real_limit_mb)

		SamContextMenu.Action.EXIT:
			stop_movement()
			if RamManager.real_mode:
				RamManager.configure_mode(false, RamManager.real_limit_mb)
			StatisticsManager.save_progress()
			get_tree().quit()
			return
		
		SamContextMenu.Action.RELEASE_RAM:
			RamManager.confiscate_ram()
			if not is_throwing and not is_dragging and not behavior_paused and not sam_hidden and not window_minimized:
				stop_movement()
				sam.state_machine.set_state(SamStateMachine.State.ANGRY)
		
		SamContextMenu.Action.TALK:
			if not is_throwing and not is_dragging and not sam_hidden and not window_minimized:
				sam.speech_bubble.say_random()
				
		SamContextMenu.Action.SETTINGS:
			_open_utility_window.call_deferred(settings_window)

		SamContextMenu.Action.STATISTICS:
			_open_utility_window.call_deferred(statistics_window)

		SamContextMenu.Action.ACHIEVEMENTS:
			_open_utility_window.call_deferred(achievements_window)

		SamContextMenu.Action.RAMIND:
			_open_utility_window.call_deferred(ramind_window)

		SamContextMenu.Action.ABOUT:
			_open_utility_window.call_deferred(about_window)
		SamContextMenu.Action.HELP:
			_open_utility_window.call_deferred(_guide)
		
	_on_context_menu_visibility_changed()
	tray_controller.refresh(sam_hidden or window_minimized, behavior_paused)


func _on_context_menu_visibility_changed() -> void:
	action_timer.paused = _behavior_blocked()
	if context_menu.visible:
		window_controller.cancel()
		desktop_controller.cancel()
		cursor_controller.cancel()
		sam.speech_bubble._on_speech_timer_timeout()


func stop_movement() -> void:
	if sam.state_machine.current_state in [SamStateMachine.State.INFRA_WALK, SamStateMachine.State.BUILD_SERVER]:
		sam.state_machine.set_state(SamStateMachine.State.IDLE)
	sam.cancel_grab()
	window_controller.cancel()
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
	action_timer.paused = _behavior_blocked()

	if context_menu.visible or settings_window.visible or statistics_window.visible or achievements_window.visible or about_window.visible or ramind_window.visible or _guide_open():
		window_controller.cancel()
		desktop_controller.cancel()
		cursor_controller.cancel()
		sam.speech_bubble._on_speech_timer_timeout()

func _apply_character_size() -> void:
	var percent: int = int(SettingsManager.values["character_size_percent"])
	if percent == _applied_character_size:
		return
	var window: Window = get_window()
	# A minimized native window may report an off-screen position. Apply the
	# saved size when restored instead of moving a minimized window.
	if window_minimized or window.mode == Window.MODE_MINIMIZED:
		return
	var screen: Rect2i = ScreenManager.current_area(window, sam.get_body_bounds_in_window())
	var old_bounds: Rect2 = sam.get_body_bounds_in_window()
	var feet: Vector2 = Vector2(window.position) + Vector2(old_bounds.get_center().x, old_bounds.end.y)
	_sleep_support_active = false
	var was_moving: bool = is_moving or is_dragging or is_throwing
	stop_movement()
	if was_moving:
		sam.state_machine.set_state(SamStateMachine.State.IDLE)
	# Keep the world-space foot position, including when standing on the floor.
	var side: int = roundi(float(BASE_PET_WINDOW_SIZE) * float(percent) / 100.0)
	window.size = Vector2i(side, side)
	sam.position = Vector2(window.size) * 0.5
	sam.set_character_size_percent(percent)
	sam.rig._update_pose_bounds()
	var new_bounds: Rect2 = sam.get_body_bounds_in_window()
	var desired: Vector2 = feet - Vector2(new_bounds.get_center().x, new_bounds.end.y)
	_set_native_position(Vector2i(sam.clamp_window_position(desired, screen).round()))
	current_position = Vector2(window.position)
	target = current_position
	_applied_character_size = percent
	setup_mouse_passthrough()
	if sam.speech_bubble.visible:
		sam.speech_bubble.update_position()


func apply_settings() -> void:
	var data = SettingsManager.values
	speed = float(data["movement_speed"])
	_apply_character_size()
	if _last_multi_monitor != bool(data["multi_monitor"]):
		_sleep_support_active = false
		_last_multi_monitor = bool(data["multi_monitor"])
		stop_movement()
		sam.state_machine.set_state(SamStateMachine.State.IDLE)
		if not window_minimized:
			var bounds: Rect2 = sam.get_body_bounds_in_window()
			var area: Rect2i = ScreenManager.current_area(get_window(), bounds)
			_set_native_position(Vector2i(ScreenManager.clamp_position(Vector2(get_window().position), bounds, area).round()))
			current_position = Vector2(get_window().position)
			target = current_position

	if _last_activity_mode != int(data["activity_mode"]):
		_last_activity_mode = int(data["activity_mode"])
		if sam.state_machine.current_state == SamStateMachine.State.IDLE:
			sam.state_machine.set_state(SamStateMachine.State.IDLE)

	_update_frame_budget()
	_apply_taskbar_preference()
	
	get_window().always_on_top = not sam_hidden and bool(data["always_on_top"])
	sam.speech_bubble.always_on_top = bool(data["always_on_top"])

	if not data["speech_enabled"] or SettingsManager.activity_rate("speech") <= 0.0:
		sam.speech_bubble._on_speech_timer_timeout()

	if not data["movement_enabled"] and is_moving:
		stop_movement()
		sam.finish_walk()

	if not data["throw_enabled"] and is_throwing:
		stop_movement()
		sam.finish_drag()


# The main scene alone controls the frame limit; preview scenes keep project defaults.
func _update_frame_budget() -> void:
	var cap: int = int(SettingsManager.values["max_fps"])
	var utility_open: bool = _menu_navigation_pending or context_menu.visible or settings_window.visible or statistics_window.visible or achievements_window.visible or about_window.visible or ramind_window.visible or _guide_open()
	if not utility_open and not is_dragging and not is_throwing:
		if (sam_hidden or window_minimized) and bool(SettingsManager.values["low_usage_hidden"]):
			cap = mini(cap, 10)
		elif bool(SettingsManager.values["adaptive_fps"]) and not sam.speech_bubble.visible and not achievement_toast.visible and not RamManager.real_mode:
			if behavior_paused:
				cap = mini(cap, 10)
			elif sam.rig.current_pose == &"Sleep" and sam.rig.is_sleep_transition() and not is_moving:
				cap = mini(cap, 15)
			elif sam.state_machine.current_state == SamStateMachine.State.IDLE and not is_moving:
				cap = mini(cap, 20)
	if Engine.max_fps != cap:
		Engine.max_fps = cap


func _apply_taskbar_preference() -> void:
	# Godot's no-focus flag excludes this native overlay from the taskbar.
	# Never do so without the existing tray as an alternative means of exit.
	var hide_icon: bool = bool(SettingsManager.values["hide_taskbar_icon"]) and tray_controller.available and SystemManager.can_hide_taskbar()
	var window: Window = get_window()
	if window.unfocusable != hide_icon:
		window.unfocusable = hide_icon
	if hide_icon:
		# Real cursor movement requires the pet to have focus. Do not bypass
		# that safety condition or silently restore the session permission.
		SettingsManager.cursor_grab_enabled = false
		cursor_controller.cancel()


func _behavior_blocked() -> bool:
	return _menu_navigation_pending or window_minimized or sam_hidden or behavior_paused or context_menu.visible or settings_window.visible or statistics_window.visible or achievements_window.visible or about_window.visible or ramind_window.visible or _guide_open()


func _sync_window_minimized() -> bool:
	var minimized_now: bool = DisplayServer.window_get_mode(get_window().get_window_id()) == DisplayServer.WINDOW_MODE_MINIMIZED
	if minimized_now == window_minimized:
		return false
	window_minimized = minimized_now
	if window_minimized:
		# Stop all pet actions and separate floating windows on taskbar minimize.
		stop_movement()
		sam.state_machine.set_state(SamStateMachine.State.IDLE)
		sam.speech_bubble._on_speech_timer_timeout()
		achievement_toast.clear_notifications()
		if context_menu.visible:
			context_menu.hide()
		if RamManager.real_mode:
			RamManager.configure_mode(false, RamManager.real_limit_mb)
		StatisticsManager.save_progress()
	else:
		# Resync movement after the OS restores the native window.
		current_position = Vector2(get_window().position)
		target = current_position
		_apply_character_size()
	_on_context_menu_visibility_changed()
	tray_controller.refresh(sam_hidden or window_minimized, behavior_paused)
	return true


func _set_sam_hidden(hidden: bool) -> void:
	if not tray_controller.available or sam_hidden == hidden:
		return
	sam_hidden = hidden
	var window: Window = get_window()
	if hidden:
		stop_movement()
		sam.state_machine.set_state(SamStateMachine.State.IDLE)
		sam.speech_bubble._on_speech_timer_timeout()
		achievement_toast.clear_notifications()
		# Leave the root native window alive so its utility windows still work.
		# Its contents are invisible and the entire window passes mouse clicks through.
		sam.hide()
		window.mouse_passthrough_polygon = PackedVector2Array()
		window.mouse_passthrough = true
		_last_input_rect = Rect2i()
		window.always_on_top = false
		if RamManager.real_mode:
			RamManager.configure_mode(false, RamManager.real_limit_mb)
		StatisticsManager.save_progress()
	else:
		sam.show()
		setup_mouse_passthrough()
		window.always_on_top = bool(SettingsManager.values["always_on_top"])
		# Respect an existing explicit Pause; hiding is an independent state.
		current_position = Vector2(window.position)
		target = current_position
	_on_context_menu_visibility_changed()
	tray_controller.refresh(sam_hidden or window_minimized, behavior_paused)


func _on_achievements_unlocked(titles: PackedStringArray) -> void:
	if not sam_hidden and not window_minimized:
		achievement_toast.show_unlocks(titles)
		AudioManager.notify_achievement()


func can_start_ramind() -> bool:
	return SystemManager.instance_allowed and not sam_hidden and not window_minimized and not behavior_paused and not settings_window.visible and not _guide_open() and not RamManager.real_mode


func _open_utility_window(window: Window) -> void:
	if _guide_open() and window != _guide:
		_guide.grab_focus()
		return
	if window.visible:
		window.grab_focus()
		return
	# Avoid overlapping utility windows. A visible settings dialog is not
	# discarded by a tray click: the user must apply or cancel it first.
	if settings_window.visible and window != settings_window:
		settings_window.grab_focus()
		return
	if window != ramind_window and ramind_window.is_busy():
		ramind_window.stop_training()
		if ramind_window.is_busy():
			return # Wait for the worker to release resources before opening another utility.
	if ramind_window.visible and window != ramind_window:
		ramind_window.hide()
	if statistics_window.visible:
		if statistics_window.has_active_dialog():
			return
		statistics_window.hide()
	if achievements_window.visible:
		achievements_window.hide()
	if about_window.visible:
		about_window.hide()
	if window == settings_window:
		settings_window.open_settings()
	elif window == statistics_window:
		statistics_window.open_statistics()
	elif window == achievements_window:
		achievements_window.open_achievements()
	elif window == about_window:
		about_window.open_about()
	elif window == ramind_window:
		ramind_window.open_lab()
	elif window == _guide:
		_guide.call("open_guide")


func _open_context_menu() -> void:
	var hidden: bool = sam_hidden or window_minimized
	context_menu.set_text_by_id(SamContextMenu.Action.TOGGLE_VISIBILITY, LocaleManager.text("Show Sam") if hidden else LocaleManager.text("Hide Sam"))
	var index: int = context_menu.get_item_index(SamContextMenu.Action.TOGGLE_VISIBILITY)
	if index >= 0:
		context_menu.set_item_icon(index, preload("res://Assets/Icons/eye.svg") if hidden else preload("res://Assets/Icons/hide.svg"))
	context_menu.open_menu(behavior_paused)


func _on_utility_back_requested() -> void:
	if _menu_navigation_pending:
		return
	_menu_navigation_pending = true
	# Keep behavior paused across the dialog-to-popup transition.
	action_timer.paused = true
	for utility: Window in [settings_window, statistics_window, achievements_window, about_window, ramind_window]:
		if utility.visible:
			utility.hide()
	# A minimized parent cannot reliably own a native popup. Back is an explicit
	# user action, so restore the native window without overriding Hide/Pause.
	if window_minimized:
		get_window().mode = Window.MODE_WINDOWED
		_sync_window_minimized()
	# Wait for the closed native dialog to release focus before showing the menu.
	await get_tree().process_frame
	if not settings_window.visible and not statistics_window.visible and not achievements_window.visible and not about_window.visible and not ramind_window.visible and not _guide_open() and not window_minimized:
		_open_context_menu()
	_menu_navigation_pending = false
	_on_context_menu_visibility_changed()


func _on_progress_replaced() -> void:
	# Stop actions from the old timeline before syncing restored balances.
	stop_movement()
	sam.state_machine.set_state(SamStateMachine.State.IDLE)
	sam.speech_bubble._on_speech_timer_timeout()
	achievement_toast.clear_notifications()
	RamManager.restore_virtual_progress()
	EventManager.reset_transient_progress()
	AgiManager.reset_transient_progress()
	DatacenterManager.rebuild_after_progress_change()
	AchievementManager.refresh_after_progress_change()
	statistics_window.refresh()
	achievements_window.refresh()
	action_timer.paused = _behavior_blocked()
