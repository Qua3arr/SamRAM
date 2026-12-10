extends Node2D
class_name Sam

signal walk_requested

# Stable physical silhouette in Sam's local coordinates (including rig scale).
# The larger mouse-passthrough polygon is only for drawing/input, not collisions.
# Keep this rectangle stable across poses to avoid a jittering floor or walls.
@export var body_bounds: Rect2 = Rect2(-34.0, -91.0, 68.0, 182.0)
const INPUT_HALF_SIZE: Vector2 = Vector2(82.0, 110.0)

@onready var rig = $VisualRig
@onready var state_machine: SamStateMachine = $StateMachine
@onready var speech_bubble: SamSpeechBubble = $SpeechBubble

func _ready() -> void:
	DesktopManager.note_written.connect(_on_note_written)
	state_machine.set_state(SamStateMachine.State.IDLE)


func get_body_bounds_in_window() -> Rect2:
	# Rotated poses use sampled skinned outlines; upright locomotion keeps
	# the stable body bounds so walking never jitters against the floor.
	if is_instance_valid(rig) and rig.has_rotated_bounds():
		var posed: Rect2 = rig.get_pose_bounds()
		if posed.has_area():
			return posed
	return Rect2(position + body_bounds.position * scale, body_bounds.size * scale)


func get_input_half_size() -> Vector2:
	return INPUT_HALF_SIZE * scale


func get_character_scale() -> float:
	return scale.x


func set_character_size_percent(percent: int) -> void:
	# Scale the parent, not the rig: its authored transforms, bone lengths,
	# attachment coordinates and facing sign must remain unchanged.
	scale = Vector2.ONE * (float(clampi(percent, 50, 200)) / 100.0)


func clamp_window_position(point: Vector2, screen: Rect2i) -> Vector2:
	var bounds: Rect2 = get_body_bounds_in_window()
	var minimum: Vector2 = Vector2(screen.position) - bounds.position
	var maximum: Vector2 = Vector2(screen.end) - bounds.end
	return Vector2(
		clampf(point.x, minimum.x, maxf(minimum.x, maximum.x)),
		clampf(point.y, minimum.y, maxf(minimum.y, maximum.y))
	)


func play_animation(animation_name: StringName) -> void:
	rig.play_pose(animation_name)

func finish_walk() -> void:
	if state_machine.current_state == SamStateMachine.State.INFRA_WALK and not DatacenterManager.pending.is_empty() and not RamManager.real_mode and bool(SettingsManager.values["movement_enabled"]) and StatisticsManager.auto_infrastructure:
		state_machine.set_state(SamStateMachine.State.BUILD_SERVER)
	else:
		state_machine.set_state(SamStateMachine.State.IDLE)

func set_flight_velocity(value: Vector2) -> void:
	rig.set_flight_velocity(value)

func set_visual_paused(value: bool) -> void:
	rig.set_visual_paused(value)

func set_movement_speed(pixels_per_second: float, delta: float) -> void:
	# A larger character covers more distance per stride.
	rig.set_movement_speed(pixels_per_second / get_character_scale(), delta)

func set_direction(direction: float) -> void:
	if absf(direction) > 2.0:
		rig.set_facing(direction)

func set_talking(value: bool) -> void:
	if is_instance_valid(rig):
		rig.set_talking(value)


func _on_state_machine_state_changed(new_state: int) -> void:
	rig.set_celebrating(new_state == SamStateMachine.State.AGI_CELEBRATE)
	match new_state:
		SamStateMachine.State.IDLE:
			play_animation("Idle")
		SamStateMachine.State.AGI_CELEBRATE:
			play_animation("Idle")

		SamStateMachine.State.WALK, SamStateMachine.State.INFRA_WALK:
			play_animation("Walk")
			walk_requested.emit()

		SamStateMachine.State.WINDOW_FIND:
			play_animation("FindFolder")

		SamStateMachine.State.WINDOW_WALK:
			play_animation("Walk")

		SamStateMachine.State.WINDOW_SIT:
			play_animation("WindowSit")

		SamStateMachine.State.SLEEP:
			play_animation("Sleep")
		
		SamStateMachine.State.DRAGGED:
			play_animation("Dragged")
			
		SamStateMachine.State.THROWN:
			play_animation("Thrown")

		SamStateMachine.State.LANDED:
			play_animation("Landed")
		
		SamStateMachine.State.EAT_RAM:
			play_animation("EatRAM")

		SamStateMachine.State.ANGRY:
			play_animation("Angry")
			
		SamStateMachine.State.WRITE_NOTE:
			play_animation("WriteNote")

		SamStateMachine.State.RANDOM_EVENT:
			play_animation("RandomEvent")

		SamStateMachine.State.CHASE_CURSOR:
			play_animation("ChaseCursor")

		SamStateMachine.State.RUN_AWAY:
			play_animation("RunAway")

		SamStateMachine.State.GRAB_CURSOR:
			play_animation("GrabCursor")

		SamStateMachine.State.FIND_FOLDER:
			play_animation("FindFolder")

		SamStateMachine.State.WALK_TO_FOLDER:
			play_animation("WalkToFolder")

		SamStateMachine.State.OPEN_FOLDER, SamStateMachine.State.BUILD_SERVER:
			play_animation("OpenFolder")

	speech_bubble.react_to_state(new_state)


func start_drag() -> void:
	rig.begin_drag(rig.get_local_mouse_position())
	state_machine.set_state(SamStateMachine.State.DRAGGED)

func get_grab_anchor_in_window() -> Vector2:
	return rig.get_grab_anchor_in_window()

func cancel_grab() -> void:
	if is_instance_valid(rig):
		rig.cancel_grab()

func finish_drag() -> void:
	state_machine.set_state(SamStateMachine.State.IDLE)
	

func start_throw() -> void:
	state_machine.set_state(SamStateMachine.State.THROWN)

func finish_throw() -> void:
	state_machine.set_state(SamStateMachine.State.LANDED)


func _on_note_written(_path: String) -> void:
	speech_bubble.say_auto("Check your desktop!")
