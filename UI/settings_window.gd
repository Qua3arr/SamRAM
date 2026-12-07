extends Window
class_name SamSettingsWindow

var movement_check: CheckButton
var speech_check: CheckButton
var throw_check: CheckButton
var top_check: CheckButton

var speed_input: SpinBox
var fps_option: OptionButton
var status_label: Label


func _ready() -> void:
	title = "SamRAM Settings"

	force_native = true
	always_on_top = false
	transient = true

	unresizable = true
	transparent = false
	transparent_bg = false

	min_size = Vector2i(480, 500)
	size = Vector2i(500, 540)

	build_ui()

	close_requested.connect(hide)
	hide()


func build_ui() -> void:
	var panel = PanelContainer.new()
	add_child(panel)
	
	var background = StyleBoxFlat.new()

	background.bg_color = Color("#20242C")
	background.set_corner_radius_all(0)

	panel.add_theme_stylebox_override(
		"panel",
		background
	)

	panel.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	var margin = MarginContainer.new()
	panel.add_child(margin)

	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override(
			"margin_" + side, 16
		)

	var container = VBoxContainer.new()
	margin.add_child(container)

	container.add_theme_constant_override(
		"separation", 10
	)

	add_heading(container, "Behavior")

	movement_check = add_check(
		container,
		"Enable autonomous movement"
	)

	speech_check = add_check(
		container,
		"Enable speech bubbles"
	)

	throw_check = add_check(
		container,
		"Enable throw physics"
	)

	top_check = add_check(
		container,
		"Always on top"
	)

	var speed_row = HBoxContainer.new()
	container.add_child(speed_row)

	var speed_label = Label.new()
	speed_label.text = "Movement speed"
	speed_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	speed_row.add_child(speed_label)

	speed_input = SpinBox.new()
	speed_input.min_value = 40
	speed_input.max_value = 300
	speed_input.step = 10
	speed_input.suffix = "px/s"
	speed_row.add_child(speed_input)

	container.add_child(HSeparator.new())

	add_heading(container, "Performance")

	var fps_row = HBoxContainer.new()
	container.add_child(fps_row)

	var fps_label = Label.new()
	fps_label.text = "FPS limit"
	fps_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fps_row.add_child(fps_label)

	fps_option = OptionButton.new()
	fps_option.add_item("15 FPS", 15)
	fps_option.add_item("30 FPS", 30)
	fps_option.add_item("60 FPS", 60)
	fps_row.add_child(fps_option)

	container.add_child(HSeparator.new())

	status_label = Label.new()
	container.add_child(status_label)

	var spacer = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	container.add_child(spacer)

	var buttons = HBoxContainer.new()
	container.add_child(buttons)
	
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 8)

	var defaults_button = Button.new()
	defaults_button.text = "Restore defaults"
	defaults_button.pressed.connect(restore_defaults)
	buttons.add_child(defaults_button)

	var cancel_button = Button.new()
	cancel_button.text = "Cancel"
	cancel_button.pressed.connect(hide)
	buttons.add_child(cancel_button)

	var apply_button = Button.new()
	apply_button.text = "Apply"
	apply_button.pressed.connect(apply)
	buttons.add_child(apply_button)


func add_heading(parent: VBoxContainer, text: String) -> void:
	var heading = Label.new()
	heading.text = text

	heading.add_theme_font_size_override(
		"font_size", 20
	)

	parent.add_child(heading)


func add_check(
	parent: VBoxContainer,
	text: String
) -> CheckButton:

	var check = CheckButton.new()
	check.text = text

	parent.add_child(check)

	return check


func open_settings() -> void:
	update_fields(SettingsManager.values)

	status_label.text = ""

	popup_centered(Vector2i(500, 540))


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
