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
var _ram_limit_status_active: bool = false
var _reset_intensity_pending: bool = false
const RAM_LIMIT_MESSAGE = "Normal RAM limit exceeded. Set the total limit to 1024 MB or less, or enable increased RAM consumption."
const RAM_BITE_MESSAGE = "Normal RAM bite size exceeded. Select 64 MB or less per bite, or enable increased RAM consumption."
const RAM_BOTH_MESSAGE = "Normal RAM limits exceeded. Set the total limit to 1024 MB or less and the bite size to 64 MB or less, or enable increased RAM consumption."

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
@onready var real_gpu_mode_option: OptionButton = %RealGpuModeOption
@onready var real_gpu_mode_notice: Label = %RealGpuModeNotice
@onready var desktop_notes_check: CheckButton = %DesktopNotesCheck
@onready var desktop_open_check: CheckButton = %DesktopOpenCheck
@onready var window_interactions_check: CheckButton = %WindowInteractionsCheck
@onready var random_events_check: CheckButton = %RandomEventsCheck
@onready var cursor_check: CheckButton = %CursorCheck
@onready var cursor_grab_check: CheckButton = %CursorGrabCheck
@onready var folder_open_check: CheckButton = %FolderOpenCheck
@onready var folder_name_input: LineEdit = %FolderNameInput


func _ready() -> void:
	LocaleManager.language_changed.connect(_refresh_locale)
	_refresh_locale()
	RamManager.real_mode_stopped.connect(_on_real_mode_stopped)
	visibility_changed.connect(_on_audio_window_visibility_changed)
	%RealGpuCheck.toggled.connect(_on_real_gpu_toggled)
	%ExtremeRamCheck.toggled.connect(_on_extreme_ram_toggled)
	%NoPercentReserveCheck.toggled.connect(_on_reserve_toggled)
	%RamStressCheck.toggled.connect(_on_ram_stress_toggled)
	real_gpu_mode_option.item_selected.connect(_on_real_gpu_mode_selected)
	real_limit_input.value_changed.connect(_on_ram_limit_draft_changed)
	real_step_option.item_selected.connect(_on_ram_limit_draft_changed)


func open_settings() -> void:
	_reset_intensity_pending = false
	_refresh_system_controls()
	update_fields(SettingsManager.values)

	real_ram_check.set_pressed_no_signal(RamManager.real_mode)
	%ExtremeRamCheck.set_pressed_no_signal(RamManager.extreme_mode)
	%NoPercentReserveCheck.set_pressed_no_signal(RamManager.percentage_reserve_disabled)
	%RamStressCheck.set_pressed_no_signal(RamManager.stress_mode)
	%RamStressConfirm.text = ""
	%RealGpuCheck.set_pressed_no_signal(SettingsManager.real_gpu_training_enabled)
	real_gpu_mode_option.select(int(SettingsManager.values.get("real_gpu_training_mode", 0)))
	_on_real_gpu_toggled(SettingsManager.real_gpu_training_enabled)
	_on_real_gpu_mode_selected(real_gpu_mode_option.selected)
	_on_real_ram_toggled(RamManager.real_mode)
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
	%RamIndicatorCheck.set_pressed_no_signal(bool(data.get("show_ram_indicator", true)))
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
	real_gpu_mode_option.select(clampi(int(data.get("real_gpu_training_mode", 0)), 0, maxi(0, real_gpu_mode_option.item_count - 1)))
	_on_real_gpu_mode_selected(real_gpu_mode_option.selected)
	desktop_notes_check.set_pressed_no_signal(bool(data["desktop_notes_enabled"]))
	desktop_open_check.set_pressed_no_signal(bool(data["desktop_notes_open"]))
	_on_desktop_notes_toggled(desktop_notes_check.button_pressed)
	window_interactions_check.disabled = OS.get_name() != "Windows" or Engine.is_embedded_in_editor()
	window_interactions_check.set_pressed_no_signal(bool(data["window_interactions_enabled"]))
	random_events_check.set_pressed_no_signal(bool(data["random_events_enabled"]))
	%EventNotificationsCheck.set_pressed_no_signal(bool(data.get("event_notifications", true)))
	cursor_check.set_pressed_no_signal(bool(data["cursor_interactions_enabled"]))
	_on_cursor_toggled(cursor_check.button_pressed)
	folder_name_input.text = str(data["desktop_folder_name"])


func restore_defaults() -> void:
	_reset_intensity_pending = true
	update_fields(SettingsManager.get_defaults())
	if not startup_check.disabled:
		startup_check.set_pressed_no_signal(false)
	cursor_grab_check.set_pressed_no_signal(false)
	folder_open_check.set_pressed_no_signal(false)
	real_ram_check.set_pressed_no_signal(false)
	%ExtremeRamCheck.set_pressed_no_signal(false)
	%NoPercentReserveCheck.set_pressed_no_signal(false)
	%RamStressCheck.set_pressed_no_signal(false)
	%RamStressConfirm.text = ""
	%RealGpuCheck.set_pressed_no_signal(false)
	real_gpu_mode_option.select(0)
	_on_real_gpu_toggled(false)
	_on_real_gpu_mode_selected(0)
	_on_real_ram_toggled(false)
	_set_status("")


func apply() -> void:
	if bool(get_parent().get_node("RAMindWindow").call("is_busy")) and real_ram_check.button_pressed:
		_set_status("Wait for the GPU test to stop before enabling real RAM.")
		return
	var ram_validation: String = _normal_ram_validation_message()
	if not ram_validation.is_empty():
		tabs.current_tab = 1
		_set_status(ram_validation)
		return
	var request_stress: bool = real_ram_check.button_pressed and %ExtremeRamCheck.button_pressed and %NoPercentReserveCheck.button_pressed and %RamStressCheck.button_pressed
	if request_stress and not (RamManager.real_mode and RamManager.stress_mode) and %RamStressConfirm.text != RamManager.STRESS_CONFIRMATION:
		_set_status("Type CONFIRM to enable RAM Stress Test.")
		%RamStressConfirm.grab_focus()
		return
	if request_stress and RamManager.stress_mode and (roundi(real_limit_input.value) != RamManager.real_limit_mb or real_step_option.get_selected_id() != RamManager.real_step_mb):
		_set_status("Stop RAM Stress Test before changing its limit or bite size.")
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
		"show_ram_indicator": %RamIndicatorCheck.button_pressed,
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
		"real_gpu_training_mode": real_gpu_mode_option.selected,
		"desktop_notes_enabled": desktop_notes_check.button_pressed,
		"desktop_notes_open": desktop_notes_check.button_pressed and desktop_open_check.button_pressed,
		"random_events_enabled": random_events_check.button_pressed,
		"event_notifications": %EventNotificationsCheck.button_pressed,
		"window_interactions_enabled": window_interactions_check.button_pressed,
		"cursor_interactions_enabled": cursor_check.button_pressed,
		"desktop_folder_name": folder_name
	}

	for category in ACTIVITY_CATEGORIES:
		new_values["activity_" + category] = roundi(activity_sliders[category].value)
	new_values.merge(_audio_draft(), true)
	if _reset_intensity_pending:
		new_values["training_intensity"] = SettingsManager.DEFAULTS["training_intensity"]
	# Capture draft before configure_mode can emit real_mode_stopped and update controls.
	var requested_real: bool = real_ram_check.button_pressed
	var requested_extreme: bool = %ExtremeRamCheck.button_pressed
	var requested_reserve: bool = %NoPercentReserveCheck.button_pressed
	var requested_gpu: bool = %RealGpuCheck.button_pressed
	var confirmation: String = %RamStressConfirm.text
	var requested_grab: bool = cursor_check.button_pressed and cursor_grab_check.button_pressed and not taskbar_check.button_pressed
	var requested_folder: bool = folder_open_check.button_pressed
	var previous_startup: int = _startup_initial
	var startup_changed: bool = not startup_check.disabled and int(startup_check.button_pressed) != previous_startup
	if startup_changed:
		var startup_error: Error = SystemManager.set_startup_registration(startup_check.button_pressed)
		if startup_error != OK:
			_rollback_startup(startup_changed, previous_startup)
			_set_status(LocaleManager.text("Windows startup registration failed (error %d). Settings not saved.") % startup_error)
			return
	if not RamManager.configure_mode(requested_real, int(new_values["real_ram_limit_mb"]), int(new_values["real_ram_step_mb"]), requested_extreme, int(new_values["real_ram_timeout_seconds"]), requested_reserve, request_stress, confirmation):
		var reason: String = RamManager.last_stop_reason
		_rollback_startup(startup_changed, previous_startup)
		_set_status(LocaleManager.text(reason) + " " + LocaleManager.text("Settings not saved."))
		return
	var error: Error = SettingsManager.save_settings(new_values, false)
	if error != OK:
		# Do not leave a real allocation active after a failed settings commit.
		RamManager.configure_mode(false, RamManager.real_limit_mb)
		_rollback_startup(startup_changed, previous_startup)
		_set_status(LocaleManager.text("Failed to save settings!"))
		return
	if startup_changed:
		_startup_initial = int(startup_check.button_pressed)
	SettingsManager.cursor_grab_enabled = requested_grab
	SettingsManager.desktop_folder_open_enabled = requested_folder
	SettingsManager.real_gpu_training_enabled = requested_gpu
	LocaleManager.set_language(str(SettingsManager.values["language"]))
	SettingsManager.settings_changed.emit()
	if _reset_intensity_pending:
		get_parent().get_node("RAMindWindow").call("sync_saved_intensity")
	_reset_intensity_pending = false
	%RamStressConfirm.text = ""
	hide()

func _rollback_startup(changed: bool, previous: int) -> void:
	if changed and previous >= 0:
		if SystemManager.set_startup_registration(previous == 1) != OK:
			push_warning("Could not restore Windows startup registration; check startup settings.")
		_refresh_system_controls()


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


func _normal_ram_validation_message() -> String:
	if not real_ram_check.button_pressed or %ExtremeRamCheck.button_pressed:
		return ""
	var limit_exceeded: bool = roundi(real_limit_input.value) > RamManager.NORMAL_REAL_RAM_MB
	var bite_exceeded: bool = real_step_option.get_selected_id() > 64
	if limit_exceeded and bite_exceeded:
		return RAM_BOTH_MESSAGE
	if limit_exceeded:
		return RAM_LIMIT_MESSAGE
	if bite_exceeded:
		return RAM_BITE_MESSAGE
	return ""


func _on_ram_limit_draft_changed(_value: Variant) -> void:
	if _ram_limit_status_active:
		_set_status(_normal_ram_validation_message())


func _on_real_ram_toggled(enabled: bool) -> void:
	real_limit_input.editable = enabled and RamManager.get_physical_ram_mb() > 0
	real_step_option.disabled = not enabled
	real_timeout_option.disabled = not enabled
	%ExtremeRamCheck.disabled = not enabled
	if not enabled:
		%ExtremeRamCheck.set_pressed_no_signal(false)
	_on_extreme_ram_toggled(%ExtremeRamCheck.button_pressed)
	%RealStop.disabled = not RamManager.real_mode


func _on_extreme_ram_toggled(enabled: bool) -> void:
	var allowed: bool = enabled and real_ram_check.button_pressed
	%NoPercentReserveCheck.disabled = not allowed
	if not allowed:
		%NoPercentReserveCheck.set_pressed_no_signal(false)
	_on_reserve_toggled(%NoPercentReserveCheck.button_pressed)
	%NormalRamLimitsNotice.visible = real_ram_check.button_pressed and not enabled
	_on_ram_limit_draft_changed(null)


func _on_reserve_toggled(enabled: bool) -> void:
	var allowed: bool = enabled and real_ram_check.button_pressed and %ExtremeRamCheck.button_pressed
	%RamStressCheck.disabled = not allowed
	if not allowed:
		%RamStressCheck.set_pressed_no_signal(false)
	_on_ram_stress_toggled(%RamStressCheck.button_pressed)


func _on_ram_stress_toggled(enabled: bool) -> void:
	var selected: bool = enabled and real_ram_check.button_pressed and %ExtremeRamCheck.button_pressed and %NoPercentReserveCheck.button_pressed
	var needs_confirmation: bool = selected and not (RamManager.real_mode and RamManager.stress_mode)
	%RamStressWarning.visible = selected
	%RamStressConfirm.visible = needs_confirmation
	%RamStressConfirm.editable = needs_confirmation
	if not needs_confirmation:
		%RamStressConfirm.text = ""
	real_timeout_option.disabled = not real_ram_check.button_pressed or selected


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
	_refresh_cursor_notice()


func _refresh_cursor_notice() -> void:
	var message: String = "After the configured mouse idle interval, Sam may move the cursor up to 60 pixels. Windows only; Sam must have focus. Moving the mouse or pressing a button stops the prank. No clicks are generated."
	if taskbar_check.button_pressed:
		message = "Real cursor movement is unavailable in no-focus mode. Turn off Do not take keyboard focus in System and apply the settings. Chasing and dodging still work."
	%CursorNotice.text = LocaleManager.text(message)


func _set_status(message: String) -> void:
	_ram_limit_status_active = message in [RAM_LIMIT_MESSAGE, RAM_BITE_MESSAGE, RAM_BOTH_MESSAGE]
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
	taskbar_notice.text = LocaleManager.text("Sam will not take keyboard focus. Real cursor movement is disabled in this mode. The system tray remains available; Windows may still show the taskbar icon.") if not taskbar_check.disabled else LocaleManager.text("Requires Windows, a native pet window and a working system tray.")
	_refresh_cursor_notice()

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
		%RamStressConfirm.text = ""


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
	var training_mode_labels: Array[String] = ["Normal mode", "Stress mode"]
	for i in range(training_mode_labels.size()):
		real_gpu_mode_option.set_item_text(i, LocaleManager.text(training_mode_labels[i]))
	_on_real_gpu_mode_selected(real_gpu_mode_option.selected)
	_on_character_size_changed(size_slider.value)
	speed_input.suffix = LocaleManager.text("px/s")
	# Do not reload or reset the draft startup checkbox during Apply.
	_refresh_system_notices()


func _on_real_gpu_toggled(enabled: bool) -> void:
	real_gpu_mode_option.disabled = not enabled
	real_gpu_mode_notice.modulate = Color(1, 1, 1, 1) if enabled else Color(1, 1, 1, 0.65)


func _on_real_gpu_mode_selected(index: int) -> void:
	real_gpu_mode_notice.text = LocaleManager.text("Aggressive foreground benchmark mode. Uses larger batches, higher caps and shorter rests to maximize GPU load.") if index == 1 else LocaleManager.text("Balanced GPU load with safer pacing.")


func _on_real_stop_pressed() -> void:
	if RamManager.real_mode:
		RamManager.configure_mode(false, RamManager.real_limit_mb, RamManager.real_step_mb)
