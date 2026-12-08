extends Node2D

@onready var player: AnimationPlayer = $AnimationPlayer
@onready var base_position: Vector2 = position
@onready var base_scale: Vector2 = scale.abs()

var facing: float = 1.0
var drag_active: bool = false
var grab_point: Vector2 = Vector2.ZERO
var grab_anchor: Vector2 = Vector2.ZERO
var tilt: float = 0.0
var last_mouse: Vector2 = Vector2.ZERO
var flight_velocity: Vector2 = Vector2.ZERO
var current_pose: StringName = &""
var visual_paused: bool = false
var playback_rate: float = 1.0
const LOCOMOTION: Array[StringName] = [&"Walk", &"WalkToFolder", &"ChaseCursor", &"RunAway"]
const REFERENCE_SPEEDS: Dictionary = {&"Walk": 120.0, &"WalkToFolder": 160.0, &"ChaseCursor": 190.0, &"RunAway": 240.0}

func play_pose(animation_name: StringName, blend_time: float = 0.22, force_replay: bool = false) -> void:
	if not player.has_animation(animation_name):
		push_warning("Missing Sam animation: " + str(animation_name))
		animation_name = &"Idle"
	# A finished one-shot keeps its final pose. Repeated state notifications
	# must not restart it (or reset the phase of a walk cycle).
	if not force_replay and current_pose == animation_name and player.assigned_animation == animation_name:
		return
	var was_walking: bool = current_pose in LOCOMOTION
	var is_walking: bool = animation_name in LOCOMOTION
	var phase: float = 0.0
	if was_walking and is_walking and player.is_playing() and player.current_animation_length > 0.0:
		phase = fposmod(player.current_animation_position / player.current_animation_length, 1.0)
	current_pose = animation_name
	if force_replay:
		player.stop(true)
		phase = 0.0
	playback_rate = 1.0
	player.speed_scale = 0.0 if visual_paused else playback_rate
	# Impact and flight reactions must begin before the short physical event ends.
	if animation_name == &"Thrown" or animation_name == &"Landed":
		blend_time = minf(blend_time, 0.10)
	player.play(animation_name, blend_time)
	if was_walking and is_walking and not force_replay:
		player.seek(phase * player.get_animation(animation_name).length, false)
	if animation_name != &"Dragged":
		drag_active = false
	if animation_name != &"Thrown":
		flight_velocity = Vector2.ZERO

func set_movement_speed(pixels_per_second: float, delta: float) -> void:
	if current_pose not in LOCOMOTION or visual_paused:
		return
	var reference: float = float(REFERENCE_SPEEDS[current_pose])
	var rate: float = clampf(pixels_per_second / reference, 0.45, 1.65)
	playback_rate = lerpf(playback_rate, rate, 1.0 - exp(-7.0 * delta))
	player.speed_scale = playback_rate

func set_preview_rate(rate: float) -> void:
	playback_rate = clampf(rate, 0.1, 2.0)
	player.speed_scale = 0.0 if visual_paused else playback_rate

func set_facing(direction: float) -> void:
	if absf(direction) > 0.01 and not drag_active:
		facing = -1.0 if direction < 0.0 else 1.0

func begin_drag(point: Vector2) -> void:
	grab_point = point
	# The rig is scaled and may already face left. Capture the point in
	# parent space before applying any spring rotation.
	grab_anchor = transform * point - base_position
	last_mouse = Vector2(DisplayServer.mouse_get_position())
	drag_active = true

func set_flight_velocity(value: Vector2) -> void:
	flight_velocity = value

func set_visual_paused(value: bool) -> void:
	if visual_paused == value:
		return
	visual_paused = value
	# Keep the pose instead of resetting animation time while a menu is open.
	player.speed_scale = 0.0 if value else playback_rate

func _process(delta: float) -> void:
	if visual_paused:
		return
	var target: float = 0.0
	if drag_active:
		var mouse: Vector2 = Vector2(DisplayServer.mouse_get_position())
		var speed: Vector2 = (mouse - last_mouse) / maxf(delta, 0.001)
		last_mouse = mouse
		target = clampf(-speed.x * 0.00022, -0.10, 0.10)
	elif current_pose == &"Thrown":
		# Body lean follows actual flight; limb motion is authored in AnimationPlayer.
		target = clampf(flight_velocity.x * 0.00010, -0.10, 0.10)
	tilt = lerpf(tilt, target, 1.0 - exp(-10.0 * delta))
	var pose := Transform2D(tilt, Vector2(facing * base_scale.x, base_scale.y), 0.0, Vector2.ZERO)
	if drag_active:
		pose.origin = base_position + grab_anchor - pose * grab_point
	else:
		pose.origin = position.lerp(base_position, 1.0 - exp(-14.0 * delta))
	transform = pose
