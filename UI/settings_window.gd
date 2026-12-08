extends Window
class_name SamSettingsWindow

signal back_requested

@onready var movement_check: CheckButton = %MovementCheck
@onready var speech_check: CheckButton = %SpeechCheck
@onready var throw_check: CheckButton = %ThrowCheck
@onready var top_check: CheckButton = %TopCheck

@onready var size_slider: HSlider = %CharacterSizeSlider
@onready var size_value: Label = %CharacterSizeValue
@onready var size_height: Label = %CharacterSizeHeight
@onready var size_preview: TextureRect = %CharacterSizePreview
@onready var speed_input: SpinBox = %SpeedInput
@onready var fps_option: OptionButton = %FpsOption
@onready var status_label: Label = %StatusLabel
@onready var real_ram_check: CheckButton = %RealRamCheck
@onready var real_limit_option: OptionButton = %RealLimitOption
@onready var desktop_notes_check: CheckButton = %DesktopNotesCheck
@onready var desktop_open_check: CheckButton = %DesktopOpenCheck
@onready var random_events_check: CheckButton = %RandomEventsCheck
@onready var cursor_check: CheckButton = %CursorCheck
@onready var cursor_grab_check: CheckButton = %CursorGrabCheck
@onready var folder_open_check: CheckButton = %FolderOpenCheck
@onready var folder_name_input: LineEdit = %FolderNameInput


func _ready() -> void:
	RamManager.real_mode_stopped.connect(_on_real_mode_stopped)


func open_settings() -> void:
	update_fields(SettingsManager.values)

	real_ram_check.set_pressed_no_signal(RamManager.real_mode)
	_on_real_ram_toggled(RamManager.real_mode)
	cursor_grab_check.set_pressed_no_signal(SettingsManager.cursor_grab_enabled and cursor_check.button_pressed)
	folder_open_check.set_pressed_no_signal(SettingsManager.desktop_folder_open_enabled)
	_set_status(RamManager.last_stop_reason)

	popup_centered()


func update_fields(data: Dictionary) -> void:
	movement_check.button_pressed = bool(data["movement_enabled"])
	speech_check.button_pressed = bool(data["speech_enabled"])
	throw_check.button_pressed = bool(data["throw_enabled"])
	top_check.button_pressed = bool(data["always_on_top"])

	speed_input.value = float(data["movement_speed"])
	size_slider.set_value_no_signal(float(data["character_size_percent"]))
	_on_character_size_changed(size_slider.value)

	fps_option.select(
		fps_option.get_item_index(int(data["max_fps"]))
	)
	real_limit_option.select(real_limit_option.get_item_index(int(data["real_ram_limit_mb"])))
	desktop_notes_check.set_pressed_no_signal(bool(data["desktop_notes_enabled"]))
	desktop_open_check.set_pressed_no_signal(bool(data["desktop_notes_open"]))
	_on_desktop_notes_toggled(desktop_notes_check.button_pressed)
	random_events_check.set_pressed_no_signal(bool(data["random_events_enabled"]))
	cursor_check.set_pressed_no_signal(bool(data["cursor_interactions_enabled"]))
	_on_cursor_toggled(cursor_check.button_pressed)
	folder_name_input.text = str(data["desktop_folder_name"])


func restore_defaults() -> void:
	update_fields(SettingsManager.get_defaults())
	cursor_grab_check.set_pressed_no_signal(false)
	folder_open_check.set_pressed_no_signal(false)
	real_ram_check.set_pressed_no_signal(false)
	_on_real_ram_toggled(false)
	_set_status("")


func apply() -> void:
	var folder_name: String = folder_name_input.text.strip_edges()
	if folder_open_check.button_pressed and DesktopManager.get_allowed_folder(folder_name).is_empty():
		_set_status("Enter the exact name of an existing folder on your desktop.")
		return
	var new_values = {
		"movement_enabled": movement_check.button_pressed,
		"speech_enabled": speech_check.button_pressed,
		"throw_enabled": throw_check.button_pressed,
		"always_on_top": top_check.button_pressed,
		"movement_speed": speed_input.value,
		"character_size_percent": roundi(size_slider.value),
		"max_fps": fps_option.get_selected_id(),
		"real_ram_limit_mb": real_limit_option.get_selected_id(),
		"desktop_notes_enabled": desktop_notes_check.button_pressed,
		"desktop_notes_open": desktop_notes_check.button_pressed and desktop_open_check.button_pressed,
		"random_events_enabled": random_events_check.button_pressed,
		"cursor_interactions_enabled": cursor_check.button_pressed,
		"desktop_folder_name": folder_name
	}

	var error = SettingsManager.save_settings(new_values)

	if error != OK:
		_set_status("Failed to save settings!")
		return

	SettingsManager.cursor_grab_enabled = cursor_check.button_pressed and cursor_grab_check.button_pressed
	SettingsManager.desktop_folder_open_enabled = folder_open_check.button_pressed

	if not RamManager.configure_mode(real_ram_check.button_pressed, real_limit_option.get_selected_id()):
		_set_status(RamManager.last_stop_reason + " Other settings saved.")
		return

	hide()


func _on_character_size_changed(value: float) -> void:
	var percent: int = roundi(value)
	size_value.text = "%d%%" % percent
	size_height.text = "Approx. %d px" % roundi(180.0 * value / 100.0)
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


func _on_real_ram_toggled(enabled: bool) -> void:
	real_limit_option.disabled = not enabled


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
	cursor_grab_check.disabled = not enabled
	if not enabled:
		cursor_grab_check.set_pressed_no_signal(false)


func _set_status(message: String) -> void:
	status_label.text = message
	status_label.visible = not message.is_empty()


func _on_back_pressed() -> void:
	back_requested.emit()
