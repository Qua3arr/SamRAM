extends Control

# Preview uses only the visual rig, never the pet's desktop actions.
const NAMES: Array[String] = ["Idle", "Walk", "Sleep", "Dragged", "Thrown", "Landed", "EatRAM", "Angry", "WriteNote", "RandomEvent", "ChaseCursor", "RunAway", "GrabCursor", "FindFolder", "WalkToFolder", "OpenFolder"]
@onready var rig = $VisualRig
@onready var options: OptionButton = %AnimationOptions
@onready var repeat_check: CheckButton = %RepeatCheck
@onready var status: Label = %Status
@onready var speed_options: OptionButton = %SpeedOptions
@onready var pause_button: Button = %PauseButton
@onready var timeline: HSlider = %Timeline
var original_loops: Dictionary = {}
var preview_paused: bool = false
var preview_finished: bool = false
var updating_timeline: bool = false
const RATES: Array[float] = [0.25, 0.5, 1.0, 1.5]

func _ready() -> void:
	# The project's default cap is 30 FPS. Preview at 60 without changing settings.
	Engine.max_fps = 60
	var window := get_window()
	window.borderless = false
	window.always_on_top = false
	window.transparent = false
	window.transparent_bg = false
	window.mouse_passthrough = false
	window.mouse_passthrough_polygon = PackedVector2Array()
	window.unresizable = false
	window.min_size = Vector2i(760, 550)
	window.size = Vector2i(760, 550)
	window.title = "SamRAM - Animation Preview"
	for animation_name in NAMES:
		if rig.player.has_animation(animation_name):
			options.add_item(animation_name)
			original_loops[animation_name] = rig.player.get_animation(animation_name).loop_mode
		else:
			push_error("Preview: missing animation " + animation_name)
	for rate in RATES:
		speed_options.add_item(str(rate) + "x")
	speed_options.select(2)
	if options.item_count == 0:
		return
	options.select(0)
	rig.player.animation_finished.connect(_on_animation_finished)
	_replay()

func _selected_name() -> StringName:
	return StringName(options.get_item_text(options.selected))

func _replay() -> void:
	if options.selected < 0:
		return
	preview_finished = false
	preview_paused = false
	pause_button.text = "Pause"
	rig.set_visual_paused(false)
	_apply_repeat_mode()
	var animation_name := _selected_name()
	rig.play_pose(animation_name, 0.0, true)
	rig.set_preview_rate(RATES[speed_options.selected])
	rig.refresh_preview()
	updating_timeline = true
	timeline.set_value_no_signal(0.0)
	timeline.max_value = rig.player.get_animation(animation_name).length
	updating_timeline = false

func _process(_delta: float) -> void:
	if options.selected < 0:
		return
	var duration: float = rig.player.get_animation(_selected_name()).length
	var pos: float = duration if preview_finished else rig.player.current_animation_position
	timeline.set_value_no_signal(pos)
	var state: String = "Finished" if preview_finished else ("Paused" if preview_paused else "Playing")
	status.text = "%s: %s    %.2f / %.2f s    %d FPS" % [state, _selected_name(), pos, duration, Engine.get_frames_per_second()]

func _on_animation_selected(_index: int) -> void:
	_replay()

func _on_flip_toggled(pressed: bool) -> void:
	rig.set_facing(-1.0 if pressed else 1.0)

func _on_animation_finished(animation_name: StringName) -> void:
	if animation_name != _selected_name():
		return
	preview_finished = true
	if repeat_check.button_pressed and not preview_paused:
		_replay.call_deferred()

func _apply_repeat_mode() -> void:
	if options.selected < 0:
		return
	var animation_name := _selected_name()
	var animation: Animation = rig.player.get_animation(animation_name)
	if repeat_check.button_pressed and int(original_loops[String(animation_name)]) == Animation.LOOP_LINEAR:
		animation.loop_mode = Animation.LOOP_LINEAR
	else:
		animation.loop_mode = Animation.LOOP_NONE

func _on_repeat_toggled(_pressed: bool) -> void:
	_apply_repeat_mode()

func _on_speed_selected(index: int) -> void:
	rig.set_preview_rate(RATES[index])

func _on_pause_pressed() -> void:
	if preview_finished:
		_replay()
		return
	preview_paused = not preview_paused
	rig.set_visual_paused(preview_paused)
	pause_button.text = "Resume" if preview_paused else "Pause"

func _on_timeline_changed(value: float) -> void:
	if updating_timeline or options.selected < 0:
		return
	if preview_finished:
		_replay()
	preview_paused = true
	rig.set_visual_paused(true)
	pause_button.text = "Resume"
	# Seeking to the exact end of a loop can wrap; keep the cursor just inside.
	var end: float = rig.player.get_animation(_selected_name()).length
	rig.seek_preview(clampf(value, 0.0, maxf(0.0, end - 0.0001)))

func _on_talk_toggled(pressed: bool) -> void:
	rig.set_talking(pressed)

func _on_drag_motion_toggled(pressed: bool) -> void:
	rig.set_preview_drag(pressed)
