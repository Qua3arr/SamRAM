extends Window
class_name SamSettingsWindow

signal back_requested

@onready var language_option: OptionButton = %LanguageOption
@onready var tabs: TabContainer = %Tabs

const ACTIVITY_CATEGORIES = ["speech", "ram", "events", "desktop"]
@onready var activity_mode: OptionButton = %ActivityMode
@onready var multi_monitor: CheckButton = %MultiMonitorCheck
@onready var activity_sliders: Dictionary = {
	"speech": %ActivitySpeech, "ram": %ActivityRam,
	"events": %ActivityEvents, "desktop": %ActivityDesktop
}
@onready var activity_labels: Dictionary = {
	"speech": %ActivitySpeechValue, "ram": %ActivityRamValue,
	"events": %ActivityEventsValue, "desktop": %ActivityDesktopValue
}

@onready var movement_check: CheckButton = %MovementCheck
@onready var speech_check: CheckButton = %SpeechCheck
@onready var throw_check: CheckButton = %ThrowCheck
@onready var top_check: CheckButton = %TopCheck
@onready var startup_check: CheckButton = %StartupCheck
@onready var taskbar_check: CheckButton = %TaskbarCheck
@onready var startup_notice: Label = %StartupNotice
@onready var taskbar_notice: Label = %TaskbarNotice
var _startup_initial: int = -1

const AUDIO_CATEGORIES = ["master", "voice", "steps", "effects", "notifications"]
@onready var audio_enabled: CheckButton = %AudioEnabled
@onready var audio_sliders: Dictionary = {
	"master": %AudioMasterSlider,
	"voice": %AudioVoiceSlider,
	"steps": %AudioStepsSlider,
	"effects": %AudioEffectsSlider,
	"notifications": %AudioNotificationsSlider
}
@onready var audio_values: Dictionary = {
	"master": %AudioMasterValue,
	"voice": %AudioVoiceValue,
	"steps": %AudioStepsValue,
	"effects": %AudioEffectsValue,
	"notifications": %AudioNotificationsValue
}
@onready var audio_samples: Dictionary = {
	"master": %AudioMasterSample,
	"voice": %AudioVoiceSample,
	"steps": %AudioStepsSample,
	"effects": %AudioEffectsSample,
	"notifications": %AudioNotificationsSample
}


@onready var size_slider: HSlider = %CharacterSizeSlider
@onready var size_value: Label = %CharacterSizeValue
@onready var size_height: Label = %CharacterSizeHeight
@onready var size_preview: TextureRect = %CharacterSizePreview
@onready var speed_input: SpinBox = %SpeedInput
@onready var fps_option: OptionButton = %FpsOption
@onready var status_label: Label = %StatusLabel
@onready var real_ram_check: CheckButton = %RealRamCheck
@onready var real_limit_input: SpinBox = %RealLimitOption
@onready var real_step_option: OptionButton = %RealStepOption
@onready var real_timeout_option: OptionButton = %RealTimeoutOption
@onready var training_intensity: HSlider = %TrainingIntensity
@onready var training_visual: ColorRect = %TrainingVisual
@onready var training_progress: ProgressBar = %TrainingProgress
@onready var training_status: Label = %TrainingStatus
const TRAINING_SECONDS: float = 20.0
var _training_started_ms: int = -1
var _training_message: String = "Training demo inactive."
var _gpu = preload("res://Managers/gpu_training_demo.gd").new()
var _gpu_batches: int = -1
var _gpu_metrics: Dictionary = {}
var _gpu_running: bool = false
var _gpu_stopping: bool = false
@onready var desktop_notes_check: CheckButton = %DesktopNotesCheck
@onready var desktop_open_check: CheckButton = %DesktopOpenCheck
@onready var window_interactions_check: CheckButton = %WindowInteractionsCheck
@onready var random_events_check: CheckButton = %RandomEventsCheck
@onready var cursor_check: CheckButton = %CursorCheck
@onready var cursor_grab_check: CheckButton = %CursorGrabCheck
@onready var folder_open_check: CheckButton = %FolderOpenCheck
@onready var folder_name_input: LineEdit = %FolderNameInput


func _ready() -> void:
	set_process(false)
	LocaleManager.language_changed.connect(_refresh_locale)
	_refresh_locale()
	RamManager.real_mode_stopped.connect(_on_real_mode_stopped)
	visibility_changed.connect(_on_audio_window_visibility_changed)


func open_settings() -> void:
	_refresh_system_controls()
	update_fields(SettingsManager.values)

	real_ram_check.set_pressed_no_signal(RamManager.real_mode)
	%ExtremeRamCheck.set_pressed_no_signal(RamManager.extreme_mode)
	%RealGpuCheck.set_pressed_no_signal(false)
	_on_real_ram_toggled(RamManager.real_mode)
	_refresh_training_controls()
	cursor_grab_check.set_pressed_no_signal(SettingsManager.cursor_grab_enabled and cursor_check.button_pressed and not taskbar_check.button_pressed)
	folder_open_check.set_pressed_no_signal(SettingsManager.desktop_folder_open_enabled)
	_set_status(RamManager.last_stop_reason)

	popup_centered()


func update_fields(data: Dictionary) -> void:
	language_option.select(1 if str(data["language"]) == "ru" else 0)
	activity_mode.select(int(data["activity_mode"]))
	multi_monitor.set_pressed_no_signal(bool(data["multi_monitor"]))
	for category in ACTIVITY_CATEGORIES:
		activity_sliders[category].set_value_no_signal(float(data["activity_" + category]))
		_on_activity_value_changed(activity_sliders[category].value, category)
	audio_enabled.set_pressed_no_signal(bool(data["audio_enabled"]))
	for category in AUDIO_CATEGORIES:
		audio_sliders[category].set_value_no_signal(float(data["audio_" + category]))
		_on_audio_volume_changed(audio_sliders[category].value, category)
	_on_audio_enabled_toggled(audio_enabled.button_pressed)
	movement_check.button_pressed = bool(data["movement_enabled"])
	speech_check.button_pressed = bool(data["speech_enabled"])
	throw_check.button_pressed = bool(data["throw_enabled"])
	top_check.button_pressed = bool(data["always_on_top"])
	taskbar_check.set_pressed_no_signal(bool(data["hide_taskbar_icon"]) and not taskbar_check.disabled)

	speed_input.value = float(data["movement_speed"])
	size_slider.set_value_no_signal(float(data["character_size_percent"]))
	_on_character_size_changed(size_slider.value)

	%AdaptiveFps.set_pressed_no_signal(bool(data["adaptive_fps"]))
	%LowUsageHidden.set_pressed_no_signal(bool(data["low_usage_hidden"]))
	%PerformanceMonitor.set_pressed_no_signal(bool(data["performance_monitor"]))
	fps_option.select(
		fps_option.get_item_index(int(data["max_fps"]))
	)
	_refresh_ram_capacity()
	real_limit_input.set_value_no_signal(float(RamManager.normalize_requested_limit_mb(int(data["real_ram_limit_mb"]))))
	real_step_option.select(real_step_option.get_item_index(int(data["real_ram_step_mb"])))
	real_timeout_option.select(real_timeout_option.get_item_index(int(data.get("real_ram_timeout_seconds", 300))))
	training_intensity.set_value_no_signal(float(data["training_intensity"]))
	_on_training_intensity_changed(training_intensity.value)
	desktop_notes_check.set_pressed_no_signal(bool(data["desktop_notes_enabled"]))
	desktop_open_check.set_pressed_no_signal(bool(data["desktop_notes_open"]))
	_on_desktop_notes_toggled(desktop_notes_check.button_pressed)
	window_interactions_check.disabled = OS.get_name() != "Windows" or Engine.is_embedded_in_editor()
	window_interactions_check.set_pressed_no_signal(bool(data["window_interactions_enabled"]))
	random_events_check.set_pressed_no_signal(bool(data["random_events_enabled"]))
	cursor_check.set_pressed_no_signal(bool(data["cursor_interactions_enabled"]))
	_on_cursor_toggled(cursor_check.button_pressed)
	folder_name_input.text = str(data["desktop_folder_name"])


func restore_defaults() -> void:
	stop_training()
	update_fields(SettingsManager.get_defaults())
	if not startup_check.disabled:
		startup_check.set_pressed_no_signal(false)
	cursor_grab_check.set_pressed_no_signal(false)
	folder_open_check.set_pressed_no_signal(false)
	real_ram_check.set_pressed_no_signal(false)
	%ExtremeRamCheck.set_pressed_no_signal(false)
	%RealGpuCheck.set_pressed_no_signal(false)
	_on_real_ram_toggled(false)
	_set_status("")


func apply() -> void:
	stop_training()
	if _gpu_running and real_ram_check.button_pressed:
		_set_status("Wait for the GPU test to stop before enabling real RAM.")
		return
	if real_ram_check.button_pressed and not %ExtremeRamCheck.button_pressed and (roundi(real_limit_input.value) > 1024 or real_step_option.get_selected_id() > 64):
		_set_status("Confirm Extreme RAM for this session first.")
		return
	var folder_name: String = folder_name_input.text.strip_edges()
	if folder_open_check.button_pressed and DesktopManager.get_allowed_folder(folder_name).is_empty():
		_set_status(LocaleManager.text("Enter the exact name of an existing folder on your desktop."))
		return
	var new_values = {
		"language": "ru" if language_option.selected == 1 else "en",
		"movement_enabled": movement_check.button_pressed,
		"activity_mode": activity_mode.selected,
		"multi_monitor": multi_monitor.button_pressed,
		"speech_enabled": speech_check.button_pressed,
		"throw_enabled": throw_check.button_pressed,
		"always_on_top": top_check.button_pressed,
		"hide_taskbar_icon": taskbar_check.button_pressed if not taskbar_check.disabled else bool(SettingsManager.values["hide_taskbar_icon"]),
		"movement_speed": speed_input.value,
		"character_size_percent": roundi(size_slider.value),
		"max_fps": fps_option.get_selected_id(),
		"adaptive_fps": %AdaptiveFps.button_pressed,
		"low_usage_hidden": %LowUsageHidden.button_pressed,
		"performance_monitor": %PerformanceMonitor.button_pressed,
		"real_ram_limit_mb": roundi(real_limit_input.value),
		"real_ram_step_mb": real_step_option.get_selected_id(),
		"real_ram_timeout_seconds": real_timeout_option.get_selected_id(),
		"training_intensity": roundi(training_intensity.value),
		"desktop_notes_enabled": desktop_notes_check.button_pressed,
		"desktop_notes_open": desktop_notes_check.button_pressed and desktop_open_check.button_pressed,
		"random_events_enabled": random_events_check.button_pressed,
		"window_interactions_enabled": window_interactions_check.button_pressed,
		"cursor_interactions_enabled": cursor_check.button_pressed,
		"desktop_folder_name": folder_name
	}

	for category in ACTIVITY_CATEGORIES:
		new_values["activity_" + category] = roundi(activity_sliders[category].value)
	new_values.merge(_audio_draft(), true)
	var error = SettingsManager.save_settings(new_values)

	if error != OK:
		_set_status(LocaleManager.text("Failed to save settings!"))
		return

	SettingsManager.cursor_grab_enabled = cursor_check.button_pressed and cursor_grab_check.button_pressed and not taskbar_check.button_pressed
	SettingsManager.desktop_folder_open_enabled = folder_open_check.button_pressed

	# Register or remove startup only if the user explicitly changed the switch.
	if not startup_check.disabled and int(startup_check.button_pressed) != _startup_initial:
		var startup_error: Error = SystemManager.set_startup_registration(startup_check.button_pressed)
		if startup_error != OK:
			_set_status(LocaleManager.text("Windows startup registration failed (error %d). Other settings saved. Try again.") % startup_error)
			return
		_startup_initial = int(startup_check.button_pressed)

	if not RamManager.configure_mode(real_ram_check.button_pressed, roundi(real_limit_input.value), real_step_option.get_selected_id(), %ExtremeRamCheck.button_pressed, real_timeout_option.get_selected_id()):
		_set_status(LocaleManager.text(RamManager.last_stop_reason) + LocaleManager.text(" Other settings saved."))
		return

	hide()


func _on_character_size_changed(value: float) -> void:
	var percent: int = roundi(value)
	size_value.text = "%d%%" % percent
	size_height.text = LocaleManager.text("Approx. %d px") % roundi(180.0 * value / 100.0)
	# A miniature preview, not a second live pet. Keep the feet fixed and
	# reserve enough room for the largest setting.
	var height: float = 54.0 * value / 100.0
	var width: float = height * float(size_preview.texture.get_width()) / float(size_preview.texture.get_height())
	size_preview.offset_left = -width * 0.5
	size_preview.offset_right = width * 0.5
	size_preview.offset_top = -height
	size_preview.offset_bottom = 0.0


func _on_character_size_reset_pressed() -> void:
	size_slider.value = 100.0


func _refresh_ram_capacity() -> void:
	var physical_mb: int = RamManager.get_physical_ram_mb()
	real_limit_input.max_value = float(maxi(1, physical_mb))
	real_limit_input.suffix = LocaleManager.text("MB")
	%PhysicalRamLabel.text = (LocaleManager.text("Detected physical RAM: %d MB") % physical_mb) if physical_mb > 0 else LocaleManager.text("Physical RAM information unavailable.")


func _on_real_ram_toggled(enabled: bool) -> void:
	real_limit_input.editable = enabled and RamManager.get_physical_ram_mb() > 0
	real_step_option.disabled = not enabled
	real_timeout_option.disabled = not enabled
	%ExtremeRamCheck.disabled = not enabled
	if not enabled:
		%ExtremeRamCheck.set_pressed_no_signal(false)
	if enabled:
		stop_training()
	_refresh_training_controls()


func _on_real_mode_stopped(reason: String) -> void:
	if visible:
		real_ram_check.set_pressed_no_signal(false)
		_on_real_ram_toggled(false)
		_set_status(reason)


func _on_close_requested() -> void:
	hide()


func _on_desktop_notes_toggled(enabled: bool) -> void:
	desktop_open_check.disabled = not enabled
	if not enabled:
		desktop_open_check.set_pressed_no_signal(false)


func _on_cursor_toggled(enabled: bool) -> void:
	cursor_grab_check.disabled = not enabled or taskbar_check.button_pressed
	if cursor_grab_check.disabled:
		cursor_grab_check.set_pressed_no_signal(false)


func _set_status(message: String) -> void:
	status_label.text = LocaleManager.text(message)
	status_label.visible = not message.is_empty()


func _on_back_pressed() -> void:
	back_requested.emit()


func _refresh_system_controls() -> void:
	_startup_initial = SystemManager.get_startup_registration()
	startup_check.disabled = _startup_initial < 0
	startup_check.set_pressed_no_signal(_startup_initial == 1)
	taskbar_check.disabled = not SystemManager.can_hide_taskbar()
	_refresh_system_notices()


func _refresh_system_notices() -> void:
	if OS.has_feature("editor"):
		startup_notice.text = LocaleManager.text("Export SamRAM as a Windows EXE to enable startup. The Godot editor will never be registered.")
	elif startup_check.disabled:
		startup_notice.text = LocaleManager.text("Windows startup registration is unavailable.")
	else:
		startup_notice.text = LocaleManager.text("Registers this EXE for your Windows account on Apply. Windows Startup Apps can disable it independently. If you move the EXE, turn this off and on again.")
	taskbar_notice.text = LocaleManager.text("Keep the tray icon and mouse clicks; the pet won't take keyboard focus. Moving the real cursor requires focus and will be disabled.") if not taskbar_check.disabled else LocaleManager.text("Requires Windows, a native pet window and a working system tray.")

func _on_taskbar_toggled(_enabled: bool) -> void:
	_on_cursor_toggled(cursor_check.button_pressed)


func _audio_draft() -> Dictionary:
	var data: Dictionary = {"audio_enabled": audio_enabled.button_pressed}
	for category in AUDIO_CATEGORIES:
		data["audio_" + category] = roundi(audio_sliders[category].value)
	return data

func _on_audio_volume_changed(value: float, category: String) -> void:
	audio_values[category].text = "%d%%" % roundi(value)
	AudioManager.stop_preview()

func _on_audio_enabled_toggled(enabled: bool) -> void:
	for category in AUDIO_CATEGORIES:
		audio_sliders[category].editable = enabled
		audio_samples[category].disabled = not enabled
	if not enabled:
		AudioManager.stop_preview()

func _on_audio_sample_pressed(category: String) -> void:
	AudioManager.preview(category, _audio_draft())

func _on_audio_window_visibility_changed() -> void:
	if not visible:
		AudioManager.stop_preview()
		stop_training()


func _on_activity_value_changed(value: float, category: String) -> void:
	activity_labels[category].text = "%d%%" % roundi(value)


func _refresh_locale() -> void:
	title = LocaleManager.text("SamRAM Settings")
	var tab_names: Array[String] = ["General", "Memory", "Desktop", "Cursor", "System", "Audio"]
	for i in range(tab_names.size()):
		tabs.set_tab_title(i, LocaleManager.text(tab_names[i]))
	var mode_names: Array[String] = ["Calm", "Relaxed", "Normal", "Active", "Chaos"]
	for i in range(mode_names.size()):
		activity_mode.set_item_text(i, LocaleManager.text(mode_names[i]))
	var fps_names: Array[String] = ["Power saving — 15 FPS", "Balanced — 30 FPS", "High quality — 60 FPS"]
	for i in range(fps_names.size()):
		fps_option.set_item_text(i, LocaleManager.text(fps_names[i]))
	_refresh_ram_capacity()
	for i in range(real_step_option.item_count):
		real_step_option.set_item_text(i, LocaleManager.text("%d MB") % real_step_option.get_item_id(i))
	var timeout_labels: Array[String] = ["1 minute", "5 minutes", "10 minutes", "15 minutes", "30 minutes", "60 minutes", "Manual stop (no timer)"]
	for i in range(timeout_labels.size()):
		real_timeout_option.set_item_text(i, LocaleManager.text(timeout_labels[i]))
	_refresh_training_status()
	_on_character_size_changed(size_slider.value)
	speed_input.suffix = LocaleManager.text("px/s")
	# Do not reload or reset the draft startup checkbox during Apply.
	_refresh_system_notices()


# Visual demo or explicitly opted-in, bounded GPU training.
func _refresh_training_status() -> void:
	training_status.text = LocaleManager.text(_training_message)
	if _gpu_batches >= 0:
		var loss: float = float(_gpu_metrics.get("loss", -1.0))
		var accuracy: float = float(_gpu_metrics.get("accuracy", -1.0))
		if loss >= 0.0 and accuracy >= 0.0:
			training_status.text += "\n" + (LocaleManager.text("Epoch: %d | Loss: %.4f | Training accuracy: %.1f%%") % [_gpu_batches, loss, accuracy * 100.0])
			training_status.text += "\n" + (LocaleManager.text("Parallel models: %d | Total model steps: %d") % [int(_gpu_metrics.get("models", 1)), int(_gpu_metrics.get("model_steps", _gpu_batches))])
			training_status.text += "\n" + (LocaleManager.text("Epochs/batch: %d | Batch: %.2f ms") % [int(_gpu_metrics.get("epochs_per_batch", 1)), float(_gpu_metrics.get("batch_ms", 0.0))])
			training_status.text += "\n" + (LocaleManager.text("Mean model steps/s: %.0f") % float(_gpu_metrics.get("steps_per_sec", 0.0)))
			if _gpu_metrics.has("batch_time_share"):
				training_status.text += "\n" + (LocaleManager.text("Rest: %d ms | Batch wall time: %.1f%%") % [int(_gpu_metrics.get("pause_ms", 0)), float(_gpu_metrics.get("batch_time_share", 0.0))])
			if _gpu_metrics.has("kernel_mode"):
				training_status.text += "\n" + (LocaleManager.text("Training kernel: %s") % LocaleManager.text(str(_gpu_metrics.get("kernel_mode", ""))))
			if _gpu_metrics.has("device_name"):
				training_status.text += "\n" + (LocaleManager.text("GPU: %s") % str(_gpu_metrics.get("device_name", "")))
				training_status.text += "\n" + (LocaleManager.text("Model limit: %d | Training buffers: %.1f MiB") % [int(_gpu_metrics.get("model_cap", 0)), float(_gpu_metrics.get("buffer_mib", 0.0))])
		elif _gpu_running and not _gpu_stopping:
			training_status.text += "\n" + LocaleManager.text("Preparing model...")


func _refresh_training_controls() -> void:
	var running: bool = _training_started_ms >= 0 or _gpu_running
	%RealStop.disabled = not RamManager.real_mode
	%TrainingStart.disabled = running or RamManager.real_mode or real_ram_check.button_pressed or training_intensity.value <= 0.0
	%TrainingStop.disabled = not running or _gpu_stopping
	%RealGpuCheck.disabled = running or RamManager.real_mode or real_ram_check.button_pressed
	training_intensity.editable = not running


func _on_training_intensity_changed(value: float) -> void:
	%TrainingIntensityValue.text = "%d%%" % roundi(value)
	_refresh_training_controls()


func _on_training_start_pressed() -> void:
	if not SystemManager.instance_allowed or not visible or tabs.current_tab != 1 or RamManager.real_mode or real_ram_check.button_pressed or training_intensity.value <= 0.0 or _training_started_ms >= 0 or _gpu_running:
		return
	_gpu_batches = -1
	_gpu_metrics = {}
	if %RealGpuCheck.button_pressed:
		if not _gpu.start(roundi(training_intensity.value)):
			_training_message = "GPU test could not start."
			training_status.text = LocaleManager.text(_training_message)
			return
		_gpu_running = true
		_gpu_batches = 0
	var material: ShaderMaterial = training_visual.material as ShaderMaterial
	material.set_shader_parameter("intensity", training_intensity.value / 100.0)
	material.set_shader_parameter("progress", 0.0)
	material.set_shader_parameter("phase", 0.0)
	_training_started_ms = Time.get_ticks_msec()
	_training_message = "RAMind training on GPU..." if _gpu_running else "Training demo running..."
	_refresh_training_status()
	training_progress.value = 0.0
	training_progress.show()
	training_visual.show()
	_refresh_training_controls()
	set_process(true)


func stop_training() -> void:
	if _gpu_running:
		_gpu.cancel()
		_gpu_stopping = true
	if _training_started_ms < 0:
		return
	_finish_training(false)


func _finish_training(completed: bool) -> void:
	_training_started_ms = -1
	set_process(_gpu_running)
	training_visual.hide()
	training_progress.hide()
	_training_message = "Training demo complete!" if completed else "Training demo stopped."
	_refresh_training_status()
	_refresh_training_controls()


func _process(_delta: float) -> void:
	if _gpu_running and _gpu.finished():
		var result: Dictionary = _gpu.collect()
		_gpu_running = false
		_gpu_stopping = false
		%RealGpuCheck.set_pressed_no_signal(false)
		_finish_training(bool(result.get("ok", false)))
		_training_message = str(result.get("message", "GPU test could not start."))
		_gpu_batches = int(result.get("batches", 0))
		_gpu_metrics = result
		_refresh_training_status()
		return
	if _gpu_running and not _gpu_stopping:
		var snapshot: Dictionary = _gpu.metrics()
		var completed: int = int(snapshot.get("batches", 0))
		if completed != _gpu_batches:
			_gpu_batches = completed
			_gpu_metrics = snapshot
			_refresh_training_status()
	if _training_started_ms < 0:
		return
	if not visible or tabs.current_tab != 1 or mode == Window.MODE_MINIMIZED or RamManager.real_mode:
		stop_training()
		return
	var elapsed: float = float(Time.get_ticks_msec() - _training_started_ms) / 1000.0
	if elapsed >= TRAINING_SECONDS:
		if _gpu_running:
			training_progress.value = 100.0
			return
		_finish_training(true)
		return
	var ratio: float = clampf(elapsed / TRAINING_SECONDS, 0.0, 1.0)
	var material: ShaderMaterial = training_visual.material as ShaderMaterial
	material.set_shader_parameter("phase", elapsed)
	material.set_shader_parameter("progress", ratio)
	training_progress.value = ratio * 100.0


func _on_training_tab_changed(index: int) -> void:
	if index != 1:
		stop_training()


func _on_training_focus_exited() -> void:
	stop_training()


func _exit_tree() -> void:
	_gpu.shutdown()


func _on_real_stop_pressed() -> void:
	if RamManager.real_mode:
		RamManager.configure_mode(false, RamManager.real_limit_mb, RamManager.real_step_mb)
