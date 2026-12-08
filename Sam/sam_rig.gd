extends Node2D

@onready var player: AnimationPlayer = $AnimationPlayer
@onready var base_position: Vector2 = position
@onready var base_scale: Vector2 = scale.abs()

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
var grab_point: Vector2 = Vector2.ZERO
var grab_anchor: Vector2 = Vector2.ZERO
var tilt: float = 0.0
var last_mouse: Vector2 = Vector2.ZERO
var flight_velocity: Vector2 = Vector2.ZERO
var drag_velocity: Vector2 = Vector2.ZERO
var current_pose: StringName = &""
var visual_paused: bool = false
var playback_rate: float = 1.0
var talking: bool = false
var talk_phase: float = 0.0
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

const LOCOMOTION: Array[StringName] = [&"Walk", &"WalkToFolder", &"ChaseCursor", &"RunAway"]
const REFERENCE_SPEEDS: Dictionary = {&"Walk": 120.0, &"WalkToFolder": 160.0, &"ChaseCursor": 190.0, &"RunAway": 240.0}

func _ready() -> void:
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
			transform = Transform2D(tilt, Vector2(facing * base_scale.x, base_scale.y), 0.0, position)
			_update_props_and_effects(0.0)

func begin_drag(point: Vector2) -> void:
	grab_point = point
	grab_anchor = transform * point - base_position
	last_mouse = Vector2(DisplayServer.mouse_get_position())
	drag_velocity = Vector2.ZERO
	drag_active = true

func set_flight_velocity(value: Vector2) -> void:
	flight_velocity = value

func set_visual_paused(value: bool) -> void:
	if visual_paused == value:
		return
	visual_paused = value
	player.speed_scale = 0.0 if value else playback_rate

func set_talking(value: bool) -> void:
	talking = value
	if not talking:
		face_material.set_shader_parameter("talk_amount", 0.0)

func _process(delta: float) -> void:
	if visual_paused:
		return
	# Remove the previous additive pose BEFORE evaluating the animation.
	# Manual callback mode prevents an AnimationPlayer update from racing this code.
	_restore_authored_rotations()
	player.advance(delta)
	state_fx_time += delta * playback_rate
	var target: float = 0.0
	if drag_active:
		var mouse: Vector2 = Vector2(DisplayServer.mouse_get_position())
		var speed: Vector2 = (mouse - last_mouse) / maxf(delta, 0.001)
		last_mouse = mouse
		drag_velocity = speed
		target = clampf(-speed.x * 0.00022, -0.10, 0.10)
	elif current_pose == &"Thrown":
		target = clampf(flight_velocity.x * 0.00010, -0.10, 0.10)
	else:
		drag_velocity = drag_velocity.lerp(Vector2.ZERO, 1.0 - exp(-8.0 * delta))
	tilt = lerpf(tilt, target, 1.0 - exp(-10.0 * delta))
	var pose := Transform2D(tilt, Vector2(facing * base_scale.x, base_scale.y), 0.0, Vector2.ZERO)
	if drag_active:
		pose.origin = base_position + grab_anchor - pose * grab_point
	else:
		pose.origin = position.lerp(base_position, 1.0 - exp(-14.0 * delta))
	transform = pose
	_update_talking(delta)
	_update_eye_tracking(delta)
	_update_idle_variation(delta)
	_update_secondary_motion(delta)
	_apply_procedural_offsets(delta)
	_update_props_and_effects(delta)

func _hide_helpers() -> void:
	for node in [prop_ram, prop_paper, prop_pencil, fx_zzz, fx_angry, fx_sweat]:
		node.visible = false

func _update_talking(delta: float) -> void:
	var target_amount: float = 0.0
	if talking and current_pose not in [&"Sleep", &"EatRAM", &"Dragged", &"Thrown"]:
		talk_phase += delta * 14.0
		# Full open/closed phases with short interpolation between them.
		target_amount = smoothstep(-0.45, 0.45, sin(talk_phase) + 0.18 * sin(talk_phase * 2.1))
	face_material.set_shader_parameter("talk_amount", lerpf(float(face_material.get_shader_parameter("talk_amount")), target_amount, 1.0 - exp(-12.0 * delta)))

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

func refresh_preview() -> void:
	_restore_authored_rotations()
	player.advance(0.0)
	state_fx_time = player.current_animation_position
	_update_props_and_effects(0.0)

func seek_preview(time: float) -> void:
	_restore_authored_rotations()
	player.seek(time, true)
	state_fx_time = time
	_update_props_and_effects(0.0)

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
	fx_zzz.visible = current_pose == &"Sleep"
	fx_angry.visible = current_pose == &"Angry"
	fx_sweat.visible = current_pose in [&"Dragged", &"Thrown", &"RunAway"]
	if fx_zzz.visible:
		fx_zzz.position = fx_zzz_base_position + Vector2(1.5 * sin(anim_time * 2.0), -2.0 * sin(anim_time * 2.6))
		fx_zzz.modulate.a = 0.85 + 0.15 * sin(anim_time * 2.4)
		fx_zzz.flip_h = facing < 0.0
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
	if current_pose == &"Dragged" or current_pose == &"Thrown" or current_pose == &"Landed":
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
