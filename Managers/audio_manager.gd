extends Node

# Small bounded pool for original, non-looping sound effects.
const CLIPS = {
	"step_1": preload("res://Assets/Audio/step_1.wav"),
	"step_2": preload("res://Assets/Audio/step_2.wav"),
	"step_3": preload("res://Assets/Audio/step_3.wav"),
	"crunch_1": preload("res://Assets/Audio/crunch_1.wav"),
	"crunch_2": preload("res://Assets/Audio/crunch_2.wav"),
	"throw": preload("res://Assets/Audio/throw.wav"),
	"impact": preload("res://Assets/Audio/impact.wav"),
	"surprise": preload("res://Assets/Audio/surprise.wav"),
	"grumble": preload("res://Assets/Audio/grumble.wav"),
	"chatter": preload("res://Assets/Audio/chatter.wav"),
	"snore": preload("res://Assets/Audio/snore.wav"),
	"scribble": preload("res://Assets/Audio/scribble.wav"),
	"build": preload("res://Assets/Audio/build.wav"),
	"event": preload("res://Assets/Audio/event.wav"),
	"achievement": preload("res://Assets/Audio/achievement.wav"),
	"agi_complete": preload("res://Assets/Audio/agi_complete.wav"),
	"click": preload("res://Assets/Audio/click.wav")
}
const SAMPLE = {"master": "event", "voice": "chatter", "steps": "step_1", "effects": "crunch_1", "notifications": "achievement"}
const CATEGORY_GAIN = {"voice": 0.65, "steps": 0.55, "effects": 0.8, "notifications": 0.75}
var _pool: Array[AudioStreamPlayer] = []
var _preview: AudioStreamPlayer
var _blocked: bool = true
var _last_state: int = -1
var _elapsed: float = 0.0
var _last_phase: float = -1.0
var _last_pose: StringName = &""
var _step_cd: float = 0.0
var _impact_cd: float = 0.0
var _speech_cd: float = 0.0
var _cue_index: int = 0
var _speech_pending: bool = false
var _entry_pending: bool = false

func _ready() -> void:
	for i in range(4):
		var player := AudioStreamPlayer.new()
		add_child(player)
		_pool.append(player)
	_preview = AudioStreamPlayer.new()
	add_child(_preview)
	SettingsManager.settings_changed.connect(_on_settings_changed)

func _on_settings_changed() -> void:
	stop_all()
	stop_preview()

func stop_all() -> void:
	for player in _pool:
		player.stop()

func stop_preview() -> void:
	if is_instance_valid(_preview):
		_preview.stop()

func set_blocked(value: bool) -> void:
	if _blocked == value:
		return
	_blocked = value
	if value:
		stop_all()
		_last_phase = -1.0

func _gain(data: Dictionary, category: String) -> float:
	if not bool(data.get("audio_enabled", false)):
		return 0.0
	return float(data.get("audio_master", 65)) / 100.0 * float(data.get("audio_" + category, 60)) / 100.0 * float(CATEGORY_GAIN.get(category, 0.75))

func play_effect(clip: String, category: String = "effects", strength: float = 1.0) -> void:
	if _blocked or not SystemManager.instance_allowed or not CLIPS.has(clip):
		return
	var gain: float = _gain(SettingsManager.values, category) * clampf(strength, 0.0, 1.0)
	if gain <= 0.001:
		return
	for player in _pool:
		if not player.playing:
			player.stream = CLIPS[clip]
			player.volume_db = linear_to_db(gain)
			player.pitch_scale = randf_range(0.94, 1.06) if category != "notifications" else 1.0
			player.play()
			return
	# Drop excess effects rather than allocate unbounded players.

func preview(category: String, draft: Dictionary) -> void:
	if not SAMPLE.has(category) or not SystemManager.instance_allowed:
		return
	stop_preview()
	var actual: String = "notifications" if category == "master" else category
	var data: Dictionary = draft.duplicate()
	if category == "master":
		data["audio_notifications"] = 100
	var gain: float = _gain(data, actual)
	if gain <= 0.001:
		return
	_preview.stream = CLIPS[SAMPLE[category]]
	_preview.volume_db = linear_to_db(gain)
	_preview.pitch_scale = 1.0
	_preview.play()

func speech_cue() -> void:
	_speech_pending = true

func impact(speed: float) -> void:
	if speed >= 100.0 and _impact_cd <= 0.0 and not _blocked:
		play_effect("impact", "effects", clampf(speed / 650.0, 0.25, 1.0))
		_impact_cd = 0.13

func notify_achievement() -> void:
	play_effect("achievement", "notifications")

func _enter_state(state: int, audible: bool) -> void:
	_last_state = state
	_elapsed = 0.0
	_cue_index = 0
	_last_phase = -1.0
	_entry_pending = not audible
	if audible:
		_play_entry_cue(state)

func _play_entry_cue(state: int) -> void:
	match state:
		SamStateMachine.State.DRAGGED:
			play_effect("surprise", "voice")
		SamStateMachine.State.THROWN:
			play_effect("throw")
		SamStateMachine.State.ANGRY:
			play_effect("grumble", "voice")
		SamStateMachine.State.RANDOM_EVENT:
			play_effect("event", "notifications")
		SamStateMachine.State.GRAB_CURSOR, SamStateMachine.State.OPEN_FOLDER:
			play_effect("click")

func _crossed(phase: float, point: float) -> bool:
	if _last_phase < 0.0:
		return false
	if phase >= _last_phase:
		return _last_phase < point and phase >= point
	return _last_phase < point or phase >= point

func tick(delta: float, state: int, pose: StringName, anim_time: float, anim_length: float, distance: float, blocked: bool, speech_visible: bool) -> void:
	set_blocked(blocked)
	if state != _last_state:
		_enter_state(state, not blocked)
	if not speech_visible:
		_speech_pending = false
	if blocked:
		return
	if _entry_pending:
		_entry_pending = false
		_play_entry_cue(state)
	_step_cd = maxf(0.0, _step_cd - delta)
	_impact_cd = maxf(0.0, _impact_cd - delta)
	_speech_cd = maxf(0.0, _speech_cd - delta)
	if _speech_pending:
		_speech_pending = false
		if _speech_cd <= 0.0:
			play_effect("chatter", "voice", 0.75)
			_speech_cd = 1.5
	_elapsed += delta
	if pose != _last_pose:
		_last_phase = -1.0
		_last_pose = pose
	if pose in [&"Walk", &"WalkToFolder", &"ChaseCursor", &"RunAway"] and anim_length > 0.0:
		var phase: float = fposmod(anim_time / anim_length, 1.0)
		if distance > 0.0 and _step_cd <= 0.0 and (_crossed(phase, 0.08) or _crossed(phase, 0.58)):
			play_effect("step_%d" % randi_range(1, 3), "steps")
			_step_cd = 0.12
		_last_phase = phase
	else:
		_last_phase = -1.0
	# Cues fire once per action and don't accumulate across a pause.
	match state:
		SamStateMachine.State.EAT_RAM:
			if _cue_index == 0 and anim_time >= 0.75:
				play_effect("crunch_%d" % randi_range(1, 2))
				_cue_index = 1
		SamStateMachine.State.WRITE_NOTE:
			if _cue_index < 3 and anim_time >= 0.38 + 0.40 * _cue_index:
				play_effect("scribble")
				_cue_index += 1
		SamStateMachine.State.SLEEP:
			if _elapsed >= 1.0 + 3.2 * _cue_index:
				play_effect("snore", "voice")
				_cue_index += 1
		SamStateMachine.State.BUILD_SERVER:
			if _cue_index < 2 and _elapsed >= 0.25 + 0.68 * _cue_index:
				play_effect("build", "effects", 0.7)
				_cue_index += 1
