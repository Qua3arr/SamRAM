extends Window
class_name SamSettingsWindow

@onready var movement_check: CheckButton = %MovementCheck
@onready var speech_check: CheckButton = %SpeechCheck
@onready var throw_check: CheckButton = %ThrowCheck
@onready var top_check: CheckButton = %TopCheck

@onready var speed_input: SpinBox = %SpeedInput
@onready var fps_option: OptionButton = %FpsOption
@onready var status_label: Label = %StatusLabel


func open_settings() -> void:
	update_fields(SettingsManager.values)

	status_label.text = ""

	popup_centered()


func update_fields(data: Dictionary) -> void:
	movement_check.button_pressed = bool(data["movement_enabled"])
	speech_check.button_pressed = bool(data["speech_enabled"])
	throw_check.button_pressed = bool(data["throw_enabled"])
	top_check.button_pressed = bool(data["always_on_top"])

	speed_input.value = float(data["movement_speed"])

	fps_option.select(
		fps_option.get_item_index(int(data["max_fps"]))
	)


func restore_defaults() -> void:
	update_fields(SettingsManager.get_defaults())


func apply() -> void:
	var new_values = {
		"movement_enabled": movement_check.button_pressed,
		"speech_enabled": speech_check.button_pressed,
		"throw_enabled": throw_check.button_pressed,
		"always_on_top": top_check.button_pressed,
		"movement_speed": speed_input.value,
		"max_fps": fps_option.get_selected_id()
	}

	var error = SettingsManager.save_settings(new_values)

	if error != OK:
		status_label.text = "Failed to save settings!"
		return

	hide()


func _on_close_requested() -> void:
	hide()
