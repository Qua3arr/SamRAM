extends Node2D

signal pose_updated
const BODY_SAMPLES = preload("res://Sam/sam_body_samples.gd")

@onready var player: AnimationPlayer = $AnimationPlayer
@onready var base_position: Vector2 = position
@onready var base_scale: Vector2 = scale.abs()

@onready var root_bone: Bone2D = $Skeleton2D/Root
@onready var hips_bone: Bone2D = $Skeleton2D/Root/Hips
@onready var foot_l: Bone2D = $Skeleton2D/Root/Hips/ThighL/ShinL/FootL
@onready var foot_r: Bone2D = $Skeleton2D/Root/Hips/ThighR/ShinR/FootR
@onready var head_bone: Bone2D = $Skeleton2D/Root/Chest/Head
@onready var chest_bone: Bone2D = $Skeleton2D/Root/Chest
@onready var upper_l: Bone2D = $Skeleton2D/Root/Chest/UpperL
@onready var fore_l: Bone2D = $Skeleton2D/Root/Chest/UpperL/ForeL
@onready var hand_l: Bone2D = $Skeleton2D/Root/Chest/UpperL/ForeL/HandL
@onready var upper_r: Bone2D = $Skeleton2D/Root/Chest/UpperR
@onready var fore_r: Bone2D = $Skeleton2D/Root/Chest/UpperR/ForeR
@onready var hand_r: Bone2D = $Skeleton2D/Root/Chest/UpperR/ForeR/HandR
@onready var thigh_l: Bone2D = $Skeleton2D/Root/Hips/ThighL
@onready var shin_l: Bone2D = $Skeleton2D/Root/Hips/ThighL/ShinL
@onready var thigh_r: Bone2D = $Skeleton2D/Root/Hips/ThighR
@onready var shin_r: Bone2D = $Skeleton2D/Root/Hips/ThighR/ShinR

@onready var head_sprite: Polygon2D = $Head
@onready var face_material: ShaderMaterial = head_sprite.material

@onready var prop_ram: Sprite2D = $Skeleton2D/Root/Chest/UpperL/ForeL/HandL/RamStick
@onready var prop_paper: Sprite2D = $Skeleton2D/Root/Chest/UpperR/ForeR/HandR/Paper
@onready var prop_pencil: Sprite2D = $Skeleton2D/Root/Chest/UpperL/ForeL/HandL/Pencil
@onready var fx_zzz: Sprite2D = $Skeleton2D/Root/Chest/Head/FXZzz
@onready var fx_angry: Sprite2D = $Skeleton2D/Root/Chest/Head/FXAngry
@onready var fx_sweat: Sprite2D = $Skeleton2D/Root/Chest/Head/FXSweat
@onready var prop_ram_base_scale: Vector2 = prop_ram.scale
@onready var prop_ram_base_position: Vector2 = prop_ram.position
@onready var prop_paper_base_scale: Vector2 = prop_paper.scale
@onready var prop_paper_base_position: Vector2 = prop_paper.position
@onready var prop_pencil_base_scale: Vector2 = prop_pencil.scale
@onready var prop_pencil_base_position: Vector2 = prop_pencil.position
@onready var fx_zzz_base_position: Vector2 = fx_zzz.position
@onready var fx_angry_base_position: Vector2 = fx_angry.position
@onready var fx_angry_base_scale: Vector2 = fx_angry.scale
@onready var fx_sweat_base_position: Vector2 = fx_sweat.position

var facing: float = 1.0
var drag_active: bool = false
var grabbed_bone: Bone2D
var grabbed_local: Vector2 = Vector2.ZERO
var angular_velocity: float = 0.0
var limb_offsets: Dictionary = {}
var limb_velocities: Dictionary = {}
var _body_samples
var _pose_bounds: Rect2 = Rect2()
var _rotated_bounds: bool = false
var _sleep_mix: float = 0.0
var _preview_pin: bool = false
var _preview_mode: bool = false
var _preview_target: Vector2 = Vector2.ZERO
var tilt: float = 0.0
var last_mouse: Vector2 = Vector2.ZERO
var flight_velocity: Vector2 = Vector2.ZERO
var drag_velocity: Vector2 = Vector2.ZERO
var current_pose: StringName = &""
var visual_paused: bool = false
var playback_rate: float = 1.0
var talking: bool = false
var talk_phase: float = 0.0
var _talk_amount: float = 0.0
var _sent_look_offset: Vector2 = Vector2.ZERO
var look_offset: Vector2 = Vector2.ZERO
var procedural_sway: Vector2 = Vector2.ZERO
var sway_velocity: Vector2 = Vector2.ZERO
var _base_rotations: Dictionary = {}
var preview_drag: bool = false
var preview_mouse: Vector2 = Vector2.ZERO
var idle_variant: StringName = &""
var idle_variant_time: float = 0.0
var idle_variant_duration: float = 0.0
var idle_cooldown: float = 1.4
var idle_side: float = 1.0
var state_fx_time: float = 0.0
var celebrating: bool = false
var celebration_time: float = 0.0

func set_celebrating(active: bool) -> void:
	celebrating = active
	celebration_time = 0.0
	if active:
		_reset_idle_variation()

const LOCOMOTION: Array[StringName] = [&"Walk", &"WalkToFolder", &"ChaseCursor", &"RunAway"]
const REFERENCE_SPEEDS: Dictionary = {&"Walk": 120.0, &"WalkToFolder": 160.0, &"ChaseCursor": 190.0, &"RunAway": 240.0}

func _ready() -> void:
	_body_samples = BODY_SAMPLES.new($Skeleton2D)
	_hide_helpers()
	face_material.set_shader_parameter("talk_amount", 0.0)

func play_pose(animation_name: StringName, blend_time: float = 0.22, force_replay: bool = false) -> void:
	if not player.has_animation(animation_name):
		push_warning("Missing Sam animation: " + str(animation_name))
		animation_name = &"Idle"
	if not force_replay and current_pose == animation_name and player.assigned_animation == animation_name:
		return
	_restore_authored_rotations()
	var was_walking: bool = current_pose in LOCOMOTION
	var is_walking: bool = animation_name in LOCOMOTION
	var phase: float = 0.0
	if was_walking and is_walking and player.is_playing() and player.current_animation_length > 0.0:
		phase = fposmod(player.current_animation_position / player.current_animation_length, 1.0)
	current_pose = animation_name
	state_fx_time = 0.0
	_reset_idle_variation()
	if force_replay:
		drag_active = false
		_preview_pin = false
		grabbed_bone = null
		limb_offsets.clear()
		limb_velocities.clear()
		angular_velocity = 0.0
		tilt = 0.0
		_sleep_mix = 0.0
		transform = Transform2D(0.0, Vector2(facing * base_scale.x, base_scale.y), 0.0, base_position)
		idle_cooldown = 1.4
		procedural_sway = Vector2.ZERO
		sway_velocity = Vector2.ZERO
		player.stop(true)
		phase = 0.0
	playback_rate = 1.0
	player.speed_scale = 0.0 if visual_paused else playback_rate
	if animation_name == &"Thrown" or animation_name == &"Landed":
		blend_time = minf(blend_time, 0.10)
	player.play(animation_name, blend_time)
	if was_walking and is_walking and not force_replay:
		player.seek(phase * player.get_animation(animation_name).length, false)
	if animation_name != &"Dragged":
		drag_active = false
		_preview_pin = false
		grabbed_bone = null
	if animation_name != &"Thrown":
		flight_velocity = Vector2.ZERO
	# Update attachments only after the new animation has evaluated.
	_hide_helpers()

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
		if visual_paused:
			if current_pose == &"Sleep":
				tilt = -facing * PI * 0.5 * smoothstep(0.0, 1.0, _sleep_mix)
			transform = Transform2D(tilt, Vector2(facing * base_scale.x, base_scale.y), 0.0, base_position)
			_update_props_and_effects(0.0)
			_update_pose_bounds()
			_apply_preview_floor()

# Choose the closest visible body region in the current pose. Near hand/foot
# win ties; head is a separate rigid part. Selection does not depend on scale.
func _segment_distance(point: Vector2, start: Vector2, end: Vector2) -> float:
	var axis: Vector2 = end - start
	return point.distance_to(start + axis * clampf((point - start).dot(axis) / maxf(axis.length_squared(), 0.001), 0.0, 1.0))

func _pick_bone(point: Vector2) -> Bone2D:
	var head_point: Vector2 = head_bone.to_local(to_global(point))
	if ((head_point - Vector2(-1.0, -22.0)) / Vector2(20.0, 25.0)).length_squared() <= 1.05:
		return head_bone
	var candidates: Array = [
		[hand_l, Vector2(0, 0), Vector2(0, 8), 3.8],
		[foot_l, Vector2(0, 0), Vector2(2, 8), 5.0],
		[fore_l, Vector2.ZERO, hand_l.position, 4.5],
		[upper_l, Vector2.ZERO, fore_l.position, 5.5],
		[shin_l, Vector2.ZERO, foot_l.position, 5.2],
		[thigh_l, Vector2.ZERO, shin_l.position, 6.5],
		[chest_bone, Vector2(0, 2), Vector2(0, 23), 11.0],
		[hips_bone, Vector2(-4, 0), Vector2(5, 0), 6.5],
		[hand_r, Vector2.ZERO, Vector2(0, 8), 3.8],
		[foot_r, Vector2.ZERO, Vector2(5, 7), 5.0],
		[fore_r, Vector2.ZERO, hand_r.position, 4.5],
		[upper_r, Vector2.ZERO, fore_r.position, 5.5],
		[shin_r, Vector2.ZERO, foot_r.position, 5.2],
		[thigh_r, Vector2.ZERO, shin_r.position, 6.5]]
	var best: Bone2D = chest_bone
	var best_score: float = INF
	for candidate in candidates:
		var bone: Bone2D = candidate[0]
		var local: Vector2 = bone.to_local(to_global(point))
		var score: float = _segment_distance(local, candidate[1], candidate[2]) / float(candidate[3])
		if score < best_score:
			best_score = score
			best = bone
	return best

func begin_drag(point: Vector2) -> void:
	grabbed_bone = _pick_bone(point)
	grabbed_local = grabbed_bone.to_local(to_global(point))
	last_mouse = Vector2(DisplayServer.mouse_get_position())
	drag_velocity = Vector2.ZERO
	_sleep_mix = 0.0
	angular_velocity = 0.0
	limb_offsets.clear()
	limb_velocities.clear()
	drag_active = true

func get_grab_anchor_in_window() -> Vector2:
	if is_instance_valid(grabbed_bone):
		return grabbed_bone.to_global(grabbed_local)
	return global_position

func get_grab_label() -> String:
	return str(grabbed_bone.name) if is_instance_valid(grabbed_bone) else ""

func has_rotated_bounds() -> bool:
	return _rotated_bounds

func get_pose_bounds() -> Rect2:
	return _pose_bounds

func is_sleep_transition() -> bool:
	return current_pose == &"Sleep" or _sleep_mix > 0.001

func cancel_grab() -> void:
	drag_active = false
	_preview_pin = false
	grabbed_bone = null

func _held_chain(bone: Bone2D) -> bool:
	return is_instance_valid(grabbed_bone) and (bone == grabbed_bone or bone.is_ancestor_of(grabbed_bone))

func _hang_angle() -> float:
	if not is_instance_valid(grabbed_bone):
		return 0.0
	# Centre of mass is above the hips (the head is deliberately large).
	var center: Vector2 = _bone_point(root_bone, Vector2(0.0, -17.0))
	var offset: Vector2 = center - _bone_point(grabbed_bone, grabbed_local)
	offset.x *= facing
	if grabbed_bone == chest_bone or grabbed_bone == hips_bone or offset.length() < 7.0:
		return clampf(offset.x * 0.025, -0.25, 0.25)
	return offset.angle_to(Vector2.DOWN)

func _spring_angle(delta: float, goal: float) -> void:
	var remaining: float = minf(delta, 0.10)
	while remaining > 0.00001:
		var step: float = minf(remaining, 1.0 / 120.0)
		angular_velocity += angle_difference(tilt, goal) * 34.0 * step
		angular_velocity *= exp(-5.4 * step)
		angular_velocity = clampf(angular_velocity, -8.0, 8.0)
		tilt += angular_velocity * step
		remaining -= step
	# Keep angles bounded without discontinuity in the actual transform.
	tilt = wrapf(tilt, -PI, PI)

func _limb_spring(bone: Bone2D, target: float, delta: float, limit: float) -> void:
	var value: float = float(limb_offsets.get(bone, 0.0))
	var speed: float = float(limb_velocities.get(bone, 0.0))
	var remaining: float = minf(delta, 0.10)
	while remaining > 0.00001:
		var step: float = minf(remaining, 1.0 / 120.0)
		speed += (target - value) * 48.0 * step
		speed *= exp(-8.0 * step)
		value = clampf(value + speed * step, -limit, limit)
		remaining -= step
	limb_offsets[bone] = value
	limb_velocities[bone] = speed
	_offset_bone(bone, value)

func _gravity_limb(bone: Bone2D, child: Bone2D, delta: float, limit: float, bias: float) -> void:
	var direction: Vector2 = _bone_point(child, Vector2.ZERO) - _bone_point(bone, Vector2.ZERO)
	var down: Vector2 = Vector2(-drag_velocity.x * 0.00025, 1.0).normalized().rotated(-tilt)
	down.x *= facing
	var goal: float = clampf(angle_difference(direction.angle(), down.angle()) + bias, -limit, limit)
	if _held_chain(bone):
		# The held limb is slightly extended instead of folding against the body.
		goal = 0.0
		if bone == upper_l:
			goal = 0.72
		elif bone == upper_r:
			goal = -0.72
	_limb_spring(bone, goal, delta, limit)

func _apply_drag_limbs(delta: float) -> void:
	if drag_active:
		_gravity_limb(upper_l, fore_l, delta, 1.05, 0.08)
		_gravity_limb(fore_l, hand_l, delta, 0.65, 0.0)
		_gravity_limb(upper_r, fore_r, delta, 1.05, -0.08)
		_gravity_limb(fore_r, hand_r, delta, 0.65, 0.0)
		_gravity_limb(thigh_l, shin_l, delta, 0.62, 0.05)
		_gravity_limb(shin_l, foot_l, delta, 0.52, 0.0)
		_gravity_limb(thigh_r, shin_r, delta, 0.62, -0.05)
		_gravity_limb(shin_r, foot_r, delta, 0.52, 0.0)
	else:
		# Release the added pose smoothly, while the normal flight/idle animation plays.
		for bone in limb_offsets.keys():
			_limb_spring(bone, 0.0, delta, 1.05)
			if absf(float(limb_offsets[bone])) < 0.001 and absf(float(limb_velocities[bone])) < 0.01:
				limb_offsets.erase(bone)
				limb_velocities.erase(bone)

func set_flight_velocity(value: Vector2) -> void:
	flight_velocity = value

func set_visual_paused(value: bool) -> void:
	if visual_paused == value:
		return
	visual_paused = value
	set_process(not value)
	player.speed_scale = 0.0 if value else playback_rate

func set_talking(value: bool) -> void:
	talking = value
	if not talking and _talk_amount != 0.0:
		_talk_amount = 0.0
		face_material.set_shader_parameter("talk_amount", 0.0)

func _process(delta: float) -> void:
	if visual_paused:
		return
	_restore_authored_rotations()
	player.advance(delta)
	state_fx_time += delta * playback_rate
	if celebrating:
		celebration_time += delta
	var sleeping: bool = current_pose == &"Sleep"
	_sleep_mix = move_toward(_sleep_mix, 1.0 if sleeping else 0.0, delta * playback_rate / 0.65)
	var target: float = 0.0
	if drag_active:
		var mouse: Vector2 = Vector2(DisplayServer.mouse_get_position())
		var speed: Vector2 = (mouse - last_mouse) / maxf(delta, 0.001)
		last_mouse = mouse
		drag_velocity = drag_velocity.lerp(speed.limit_length(3200.0), 1.0 - exp(-14.0 * delta))
	elif current_pose == &"Thrown":
		target = clampf(flight_velocity.x * 0.00010, -0.14, 0.14)
	else:
		drag_velocity = drag_velocity.lerp(Vector2.ZERO, 1.0 - exp(-8.0 * delta))
	_update_talking(delta)
	if not celebrating:
		_update_idle_variation(delta)
	_update_secondary_motion(delta)
	_apply_procedural_offsets(delta)
	_apply_drag_limbs(delta)
	if drag_active:
		target = _hang_angle() + clampf(-drag_velocity.x * 0.00028, -0.45, 0.45)
		_spring_angle(delta, target)
	elif _sleep_mix > 0.0:
		# A single lie-down / wake-up transition, never reset by the breathing loop.
		target = -facing * PI * 0.5 * smoothstep(0.0, 1.0, _sleep_mix)
		tilt = lerp_angle(tilt, target, 1.0 - exp(-16.0 * delta))
		angular_velocity = 0.0
	else:
		tilt = lerp_angle(tilt, target, 1.0 - exp(-9.0 * delta))
		angular_velocity = 0.0
	if not drag_active and absf(tilt) < 0.002:
		tilt = 0.0
	var next_origin: Vector2 = base_position
	if _preview_mode and not is_sleep_transition() and not _preview_pin:
		next_origin = position.lerp(base_position, 1.0 - exp(-10.0 * delta))
	transform = Transform2D(tilt, Vector2(facing * base_scale.x, base_scale.y), 0.0, next_origin)
	if _preview_pin and drag_active and is_instance_valid(grabbed_bone):
		# Only the preview moves the rig itself. The desktop moves its native window.
		global_position += _preview_target - get_grab_anchor_in_window()
	_update_eye_tracking(delta)
	_update_props_and_effects(delta)
	_update_pose_bounds()
	_apply_preview_floor()
	pose_updated.emit()

func _update_pose_bounds() -> void:
	_rotated_bounds = drag_active or _sleep_mix > 0.0 or absf(tilt) > 0.12
	if _rotated_bounds:
		_pose_bounds = _body_samples.get_bounds()
	else:
		_pose_bounds = Rect2()

func set_preview_mode(value: bool) -> void:
	_preview_mode = value

func _apply_preview_floor() -> void:
	if not _preview_mode or _preview_pin or not is_sleep_transition() or not _pose_bounds.has_area():
		return
	# The preview has no desktop window to move, so keep the foot/support
	# plane in preview coordinates instead.
	var floor_y: float = base_position.y + 60.672 * base_scale.y
	var shift: float = floor_y - _pose_bounds.end.y
	position.y += shift
	_pose_bounds.position.y += shift

func _hide_helpers() -> void:
	for node in [prop_ram, prop_paper, prop_pencil, fx_zzz, fx_angry, fx_sweat]:
		node.visible = false

func _update_talking(delta: float) -> void:
	var target_amount: float = 0.0
	if talking and current_pose not in [&"Sleep", &"EatRAM", &"Dragged", &"Thrown"]:
		talk_phase += delta * 14.0
		# Full open/closed phases with short interpolation between them.
		target_amount = smoothstep(-0.45, 0.45, sin(talk_phase) + 0.18 * sin(talk_phase * 2.1))
	var next_amount: float = lerpf(_talk_amount, target_amount, 1.0 - exp(-12.0 * delta))
	if absf(next_amount) < 0.001 and target_amount == 0.0:
		next_amount = 0.0
	if next_amount != _talk_amount:
		_talk_amount = next_amount
		face_material.set_shader_parameter("talk_amount", _talk_amount)

func _update_eye_tracking(delta: float) -> void:
	var desired := Vector2.ZERO
	if current_pose != &"Sleep":
		var window := get_window()
		var mouse_in_window: Vector2 = Vector2(DisplayServer.mouse_get_position() - window.position)
		# Head-local coordinates already account for direction, scale and tilt.
		var to_mouse: Vector2 = head_bone.to_local(mouse_in_window) - Vector2(6.0, -22.0)
		desired = Vector2(clampf(to_mouse.x / 95.0, -1.0, 1.0), clampf(to_mouse.y / 75.0, -1.0, 1.0))
		# In profile, eyes should track strongly forward and only a little backward.
		# This keeps the look natural while still showing a visible reverse glance.
		if desired.x < 0.0:
			desired.x *= 0.42
		if idle_variant == &"LookAround":
			desired.x += idle_side * 0.45
	look_offset = look_offset.lerp(desired * Vector2(4.3, 2.7), 1.0 - exp(-8.0 * delta))
	if _sent_look_offset.distance_squared_to(look_offset) >= 0.0004:
		_sent_look_offset = look_offset
		face_material.set_shader_parameter("look_offset", look_offset)

func _update_idle_variation(delta: float) -> void:
	if current_pose != &"Idle" or talking:
		_reset_idle_variation()
		return
	if idle_variant == &"":
		idle_cooldown -= delta
		if idle_cooldown <= 0.0:
			idle_side = -1.0 if randf() < 0.5 else 1.0
			var options: Array[StringName] = [&"Stretch", &"LookAround", &"HeadScratch"]
			idle_variant = options[randi_range(0, options.size() - 1)]
			match idle_variant:
				&"Stretch": idle_variant_duration = 1.35
				&"LookAround": idle_variant_duration = 1.8
				&"HeadScratch": idle_variant_duration = 1.45
			idle_variant_time = 0.0
	else:
		idle_variant_time += delta
		if idle_variant_time >= idle_variant_duration:
			_reset_idle_variation()
			idle_cooldown = randf_range(3.2, 6.0)

func _reset_idle_variation() -> void:
	idle_variant = &""
	idle_variant_time = 0.0
	idle_variant_duration = 0.0

func _update_secondary_motion(delta: float) -> void:
	var source := Vector2.ZERO
	if drag_active:
		source = drag_velocity
	elif current_pose == &"Dragged" and preview_drag:
		var mouse: Vector2 = Vector2(DisplayServer.mouse_get_position())
		source = (mouse - preview_mouse) / maxf(delta, 0.001)
		preview_mouse = mouse
	elif current_pose == &"Thrown":
		source = flight_velocity
	var target := Vector2(clampf(-source.x * facing * 0.0012, -0.9, 0.9), clampf(-source.y * 0.0009, -0.8, 0.8))
	# Stable damped spring, bounded even if a frame stalls.
	if target == Vector2.ZERO and procedural_sway.length_squared() < 0.000001 and sway_velocity.length_squared() < 0.000001:
		procedural_sway = Vector2.ZERO
		sway_velocity = Vector2.ZERO
		return
	var remaining: float = minf(delta, 0.10)
	while remaining > 0.00001:
		var step: float = minf(remaining, 1.0 / 120.0)
		sway_velocity += (target - procedural_sway) * 55.0 * step
		sway_velocity *= exp(-8.5 * step)
		procedural_sway += sway_velocity * step
		procedural_sway = procedural_sway.clamp(Vector2(-1.0, -1.0), Vector2(1.0, 1.0))
		remaining -= step

func set_preview_drag(value: bool) -> void:
	preview_drag = value
	preview_mouse = Vector2(DisplayServer.mouse_get_position())

func begin_preview_grab(point: Vector2) -> void:
	begin_drag(point)
	_preview_pin = true
	_preview_target = get_grab_anchor_in_window()

func update_preview_grab(point: Vector2) -> void:
	_preview_target = point

func end_preview_grab() -> void:
	cancel_grab()

func refresh_preview() -> void:
	_restore_authored_rotations()
	player.advance(0.0)
	state_fx_time = player.current_animation_position
	_update_props_and_effects(0.0)
	_update_pose_bounds()
	_apply_preview_floor()

func seek_preview(time: float) -> void:
	_restore_authored_rotations()
	player.seek(time, true)
	state_fx_time = time
	if current_pose == &"Sleep":
		_sleep_mix = clampf(time / 0.65, 0.0, 1.0)
		tilt = -facing * PI * 0.5 * smoothstep(0.0, 1.0, _sleep_mix)
		transform = Transform2D(tilt, Vector2(facing * base_scale.x, base_scale.y), 0.0, base_position)
	_update_props_and_effects(0.0)
	_update_pose_bounds()
	_apply_preview_floor()

func _bone_point(bone: Bone2D, offset: Vector2) -> Vector2:
	return to_local(bone.to_global(offset))

func _bone_angle_in_rig(bone: Bone2D) -> float:
	return (_bone_point(bone, Vector2.RIGHT) - _bone_point(bone, Vector2.ZERO)).angle()

func _update_props_and_effects(_delta: float) -> void:
	var anim_time: float = 0.0
	if current_pose != &"" and player.has_animation(current_pose):
		var animation: Animation = player.get_animation(current_pose)
		anim_time = player.current_animation_position if player.is_playing() else minf(state_fx_time, animation.length)
	var eat_ram: bool = current_pose == &"EatRAM"
	var write_note: bool = current_pose == &"WriteNote"
	# RAM is below the near arm, with fingers overlapping the board.
	var eaten: float = smoothstep(0.78, 1.35, anim_time)
	prop_ram.visible = eat_ram and anim_time < 1.35
	if prop_ram.visible:
		var grip: Vector2 = _bone_point(hand_l, Vector2(0.0, 5.0))
		var mouth: Vector2 = _bone_point(head_bone, Vector2(9.5, -12.3))
		var carry_angle: float = _bone_angle_in_rig(hand_l) + PI * 0.5
		var aim_angle: float = (mouth - grip).angle()
		var angle: float = lerp_angle(carry_angle, aim_angle, smoothstep(0.15, 0.56, anim_time))
		var factor: float = 1.28 * (1.0 - eaten)
		var center: Vector2 = grip - Vector2.RIGHT.rotated(angle) * (2.0 * factor)
		prop_ram.position = hand_l.to_local(to_global(center))
		prop_ram.rotation = angle - _bone_angle_in_rig(hand_l)
		prop_ram.scale = prop_ram_base_scale * maxf(0.06, factor)
	# Both wrists have authored IK keyframes for this sheet and pencil.
	# Use actual hand transforms, so attachments stay in place even during blending and mirroring.
	var writing: bool = write_note and anim_time >= 0.25 and anim_time < 1.70
	prop_paper.visible = writing
	prop_pencil.visible = writing
	if writing:
		var chest_angle: float = _bone_angle_in_rig(chest_bone)
		var paper_angle: float = chest_angle - 0.12
		var support_grip: Vector2 = _bone_point(hand_r, Vector2(0.0, 5.0))
		var paper_center: Vector2 = support_grip - Vector2(8.0, 0.0).rotated(paper_angle)
		prop_paper.position = hand_r.to_local(to_global(paper_center))
		prop_paper.rotation = paper_angle - _bone_angle_in_rig(hand_r)
		var pen_angle: float = chest_angle + 0.85
		var writing_grip: Vector2 = _bone_point(hand_l, Vector2(0.0, 5.0))
		# Keep the original writing tip at 8.01 rig units from the palm.
		# The added length extends backwards, outside the fingers.
		var center_offset: float = 8.01 - 54.0 * prop_pencil_base_scale.x
		var pen_center: Vector2 = writing_grip + Vector2(center_offset, 0.0).rotated(pen_angle)
		prop_pencil.position = hand_l.to_local(to_global(pen_center))
		prop_pencil.rotation = pen_angle - _bone_angle_in_rig(hand_l)
		var alpha: float = smoothstep(0.25, 0.34, anim_time) * (1.0 - smoothstep(1.60, 1.70, anim_time))
		prop_paper.modulate.a = alpha
		prop_pencil.modulate.a = alpha
	# Small effects stay outside the face and fit the native window.
	fx_zzz.visible = current_pose == &"Sleep" and _sleep_mix > 0.55
	fx_angry.visible = current_pose == &"Angry"
	fx_sweat.visible = current_pose in [&"Dragged", &"Thrown", &"RunAway"]
	if fx_zzz.visible:
		var unit: float = head_bone.global_transform.x.length()
		var head_center: Vector2 = head_bone.to_global(Vector2(0.0, -22.0))
		var effect_center: Vector2 = head_center + Vector2(4.0 + 1.5 * sin(anim_time * 2.0), -25.0 - 4.0 * sin(anim_time * 2.6)) * unit
		var effect_transform := Transform2D(0.0, Vector2.ONE * (unit * 0.13), 0.0, effect_center)
		fx_zzz.transform = head_bone.global_transform.affine_inverse() * effect_transform
		fx_zzz.modulate.a = 0.80 + 0.20 * sin(anim_time * 2.4)
		fx_zzz.flip_h = false
	if fx_angry.visible:
		fx_angry.position = fx_angry_base_position + Vector2(0.7 * sin(anim_time * 12.0), 0.7 * sin(anim_time * 8.0))
		fx_angry.scale = fx_angry_base_scale * (1.0 + 0.10 * sin(anim_time * 14.0))
	if fx_sweat.visible:
		fx_sweat.position = fx_sweat_base_position + Vector2(0.8 * sin(anim_time * 11.0), 0.8 * sin(anim_time * 7.0))
		fx_sweat.rotation = deg_to_rad(12.0 + 6.0 * sin(anim_time * 9.0))

func _restore_authored_rotations() -> void:
	# Restore the captured value rather than subtracting deltas from angles.
	# This works on finished, paused and looping animations alike.
	for bone in _base_rotations:
		bone.rotation = float(_base_rotations[bone])
	_base_rotations.clear()

func _offset_bone(bone: Bone2D, offset: float) -> void:
	if is_zero_approx(offset):
		return
	if not _base_rotations.has(bone):
		_base_rotations[bone] = bone.rotation
	bone.rotation += offset

func _apply_procedural_offsets(_delta: float) -> void:
	var head_add := 0.0
	var chest_add := 0.0
	var upper_l_add := 0.0
	var fore_l_add := 0.0
	var hand_l_add := 0.0
	var upper_r_add := 0.0
	var fore_r_add := 0.0
	var hand_r_add := 0.0
	var thigh_l_add := 0.0
	var shin_l_add := 0.0
	var thigh_r_add := 0.0
	var shin_r_add := 0.0

	# Extra secondary motion while dragging/flying.
	if (current_pose == &"Dragged" and not drag_active) or current_pose == &"Thrown" or current_pose == &"Landed":
		upper_l_add += 0.18 * procedural_sway.y + 0.10 * procedural_sway.x
		fore_l_add += 0.30 * procedural_sway.y + 0.12 * procedural_sway.x
		upper_r_add += 0.16 * procedural_sway.y - 0.06 * procedural_sway.x
		fore_r_add += 0.28 * procedural_sway.y - 0.10 * procedural_sway.x
		thigh_l_add += -0.10 * procedural_sway.y - 0.06 * procedural_sway.x
		shin_l_add += -0.18 * procedural_sway.y
		thigh_r_add += -0.12 * procedural_sway.y + 0.08 * procedural_sway.x
		shin_r_add += -0.16 * procedural_sway.y
		head_add += -0.05 * procedural_sway.x

	# Idle variety.
	if idle_variant != &"":
		var t := clampf(idle_variant_time / maxf(idle_variant_duration, 0.001), 0.0, 1.0)
		var f := sin(t * PI)
		match idle_variant:
			&"Stretch":
				chest_add += -0.10 * f
				head_add += -0.06 * f
				upper_l_add += 0.75 * f
				fore_l_add += 0.20 * f
				hand_l_add += 0.08 * f
				upper_r_add += -0.70 * f
				fore_r_add += -0.18 * f
				hand_r_add += -0.05 * f
			&"LookAround":
				var wave := sin(t * PI)
				head_add += 0.22 * idle_side * wave
				chest_add += 0.07 * idle_side * wave
			&"HeadScratch":
				head_add += 0.08 * f
				chest_add += 0.04 * f
				upper_r_add += -1.65 * f
				fore_r_add += -0.85 * f
				hand_r_add += (-0.12 + 0.10 * sin(idle_variant_time * 19.0)) * f

	if celebrating:
		# A short double-arm victory cheer, blended in and out.
		var envelope: float = smoothstep(0.0, 0.45, celebration_time) * (1.0 - smoothstep(3.3, 4.0, celebration_time))
		var wave: float = sin(celebration_time * 7.0) * 0.16
		upper_l_add += (1.45 + wave) * envelope
		upper_r_add -= (1.45 - wave) * envelope
		fore_l_add += 0.52 * envelope
		fore_r_add -= 0.52 * envelope
		chest_add += 0.07 * sin(celebration_time * 3.5) * envelope
		head_add -= 0.13 * envelope
	_offset_bone(head_bone, head_add)
	_offset_bone(chest_bone, chest_add)
	_offset_bone(upper_l, upper_l_add)
	_offset_bone(fore_l, fore_l_add)
	_offset_bone(hand_l, hand_l_add)
	_offset_bone(upper_r, upper_r_add)
	_offset_bone(fore_r, fore_r_add)
	_offset_bone(hand_r, hand_r_add)
	_offset_bone(thigh_l, thigh_l_add)
	_offset_bone(shin_l, shin_l_add)
	_offset_bone(thigh_r, thigh_r_add)
	_offset_bone(shin_r, shin_r_add)
