extends Window
# First-run onboarding and reusable quick guide. No permissions are enabled here.
var _language: OptionButton
var _heading: Label
var _intro: Label
var _language_label: Label
var _controls_title: Label
var _controls: Label
var _safety: Label
var _done: Button
var _status: Label

func _init() -> void:
	visible = false
	force_native = true
	transient = true
	size = Vector2i(610, 620)
	min_size = Vector2i(440, 380)
	theme = preload("res://UI/Theme/samram_theme.tres")

func _ready() -> void:
	var panel := PanelContainer.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	panel.add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	margin.add_child(root)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	root.add_child(header)
	var logo := TextureRect.new()
	logo.texture = preload("res://Assets/Icons/samram_app.png")
	logo.custom_minimum_size = Vector2(58, 58)
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	header.add_child(logo)
	_heading = _label(header, &"Heading")
	_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	scroll.add_child(body)
	_intro = _label(body, &"MutedLabel")
	var row := HBoxContainer.new()
	body.add_child(row)
	_language_label = _label(row, &"")
	_language_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_language = OptionButton.new()
	_language.add_item("English", 0)
	_language.add_item("Русский", 1)
	_language.custom_minimum_size = Vector2(150, 34)
	row.add_child(_language)
	_language.item_selected.connect(_change_language)
	var card := PanelContainer.new()
	card.theme_type_variation = &"CardPanel"
	body.add_child(card)
	var card_body := VBoxContainer.new()
	card_body.add_theme_constant_override("separation", 8)
	card.add_child(card_body)
	_controls_title = _label(card_body, &"SectionTitle")
	_controls = _label(card_body, &"")
	_safety = _label(body, &"MutedLabel")
	var disclaimer := _label(body, &"MutedLabel")
	disclaimer.text = "Unofficial parody project. Not affiliated with or endorsed by OpenAI or Sam Altman. AGI and server activity are fictional."
	_status = _label(root, &"MutedLabel")
	_status.hide()
	_done = Button.new()
	_done.theme_type_variation = &"PrimaryButton"
	_done.custom_minimum_size = Vector2(0, 40)
	root.add_child(_done)
	_done.pressed.connect(_finish)
	close_requested.connect(_finish)
	LocaleManager.language_changed.connect(_refresh_locale)
	_refresh_locale()

func _label(parent: Control, variation: StringName) -> Label:
	var label := Label.new()
	if variation != &"":
		label.theme_type_variation = variation
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func _refresh_locale() -> void:
	title = LocaleManager.text("Quick guide")
	_heading.text = LocaleManager.text("Meet Sam!")
	_intro.text = LocaleManager.text("Your desktop companion collects virtual memory, builds servers and dreams of AGI. Explore the lab to see how RAMind learns.")
	_language_label.text = LocaleManager.text("Language")
	_language.select(1 if LocaleManager.language == "ru" else 0)
	_controls_title.text = LocaleManager.text("How to play")
	_controls.text = "\n\n".join(PackedStringArray([
		LocaleManager.text("Left mouse button — grab and drag Sam. Release while moving to throw him (if enabled)."),
		LocaleManager.text("Right mouse button — open Sam's menu. Talk, send him to sleep, pause or confiscate his RAM."),
		LocaleManager.text("Statistics — manage servers, track progress and save or restore your achievements."),
		LocaleManager.text("RAMind lab — start or stop learning and view the results. Choose the training mode in Settings → Memory."),
		LocaleManager.text("System tray — show, hide or close Sam. You can reopen this guide from the menu.")]))
	_safety.text = LocaleManager.text("Virtual RAM and training do not use large amounts of real resources. Real resource use is optional and disabled by default; it requires your permission each session. Stop or close the lab to end GPU training. Real RAM and GPU training cannot run together.")
	_done.text = LocaleManager.text("Let's go!") if not bool(SettingsManager.values.get("welcome_seen", false)) else LocaleManager.text("Close guide")

func open_guide() -> void:
	_status.hide()
	_refresh_locale()
	popup_centered_clamped(size, 0.9)

func _change_language(index: int) -> void:
	var error: Error = SettingsManager.save_settings({"language": "ru" if index == 1 else "en"})
	_status.visible = error != OK
	_status.text = LocaleManager.text("Failed to save settings!")
	if error != OK:
		_language.select(1 if LocaleManager.language == "ru" else 0)

func _finish() -> void:
	if not bool(SettingsManager.values.get("welcome_seen", false)):
		var error: Error = SettingsManager.save_settings({"welcome_seen": true})
		if error != OK:
			_status.text = LocaleManager.text("Failed to save settings!")
			_status.show()
			# Do not lock the user in the guide if storage is unavailable.
			push_warning("Could not save guide state: " + str(error))
	hide()
