extends Window

var _label: Label
var _next_update_ms: int = 0
var _last_text: String = ""

func _init() -> void:
	name = "RamIndicator"
	visible = false
	force_native = true
	borderless = true
	unresizable = true
	unfocusable = true
	mouse_passthrough = true
	transparent = true
	transparent_bg = true
	size = Vector2i(168, 32)
	theme = preload("res://UI/Theme/samram_theme.tres")

func _ready() -> void:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color("172733")
	style.border_color = Color("365b65")
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 12)
	_label.add_theme_color_override("font_color", Color("83e0cc"))
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(_label)

func update_indicator(sam: Sam, allowed: bool) -> void:
	if not allowed or not bool(SettingsManager.values.get("show_ram_indicator", true)) or DisplayServer.get_name() == "headless":
		if visible:
			hide()
		return
	var now: int = Time.get_ticks_msec()
	if visible and now < _next_update_ms:
		return
	_next_update_ms = now + 100
	var message: String = LocaleManager.text("Real RAM: %d MB" if RamManager.real_mode else "Virtual RAM: %d MB") % RamManager.stolen_ram
	if message != _last_text:
		_last_text = message
		_label.text = message
	var root: Window = get_tree().root
	var bounds: Rect2 = sam.get_body_bounds_in_window()
	var area: Rect2i = ScreenManager.current_area(root, bounds)
	var center: Vector2 = Vector2(root.position) + bounds.get_center()
	var right: int = roundi(root.position.x + bounds.end.x + 12.0)
	var left: int = roundi(root.position.x + bounds.position.x - size.x - 12.0)
	var x: int = right if right + size.x <= area.end.x else left
	var point := Vector2i(clampi(x, area.position.x, maxi(area.position.x, area.end.x - size.x)), clampi(roundi(center.y + bounds.size.y * 0.22), area.position.y, maxi(area.position.y, area.end.y - size.y)))
	var topmost: bool = bool(SettingsManager.values["always_on_top"])
	if always_on_top != topmost:
		always_on_top = topmost
	if position != point:
		position = point
	if not visible:
		show()
