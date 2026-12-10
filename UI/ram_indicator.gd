extends Window

const TEXT_INTERVAL_MS: int = 100
const SCREEN_REFRESH_MS: int = 500
const SIDE_MARGIN: int = 12
const SIDE_HYSTERESIS: int = 28
var _label: Label
var _next_text_ms: int = 0
var _next_screen_ms: int = 0
var _last_text: String = ""
var _last_real: bool = false
var _last_anchor: Rect2
var _last_root_position: Vector2i
var _left_side: bool = false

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
	size = Vector2i(190, 30)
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
	# Text is inexpensive and does not need to be rebuilt every movement frame.
	if not visible or now >= _next_text_ms or _last_real != RamManager.real_mode:
		_next_text_ms = now + TEXT_INTERVAL_MS
		_last_real = RamManager.real_mode
		var message: String = LocaleManager.text("Real RAM: %d MB" if _last_real else "Virtual RAM: %d MB") % RamManager.stolen_ram
		if message != _last_text:
			_last_text = message
			_label.text = message
	var topmost: bool = bool(SettingsManager.values["always_on_top"])
	if always_on_top != topmost:
		always_on_top = topmost
	var root: Window = get_tree().root
	# Anchor to the stable character rectangle, not animated/rotated rig bounds.
	var bounds := Rect2(sam.position + sam.body_bounds.position * sam.scale, sam.body_bounds.size * sam.scale)
	var root_pos: Vector2i = root.position
	if visible and root_pos == _last_root_position and bounds == _last_anchor and now < _next_screen_ms:
		return
	_last_root_position = root_pos
	_last_anchor = bounds
	_next_screen_ms = now + SCREEN_REFRESH_MS
	var area: Rect2i = ScreenManager.current_area(root, bounds)
	var center: Vector2 = Vector2(root_pos) + bounds.get_center()
	var right: int = roundi(root_pos.x + bounds.end.x + SIDE_MARGIN)
	var left: int = roundi(root_pos.x + bounds.position.x - size.x - SIDE_MARGIN)
	# Prefer the right side, but avoid repeatedly flipping near a screen edge.
	if not visible:
		_left_side = right + size.x > area.end.x and left >= area.position.x
	elif _left_side:
		if right + size.x + SIDE_HYSTERESIS <= area.end.x or (left < area.position.x and right + size.x <= area.end.x):
			_left_side = false
	elif right + size.x > area.end.x and left >= area.position.x:
		_left_side = true
	var x: int = left if _left_side else right
	var point := Vector2i(clampi(x, area.position.x, maxi(area.position.x, area.end.x - size.x)), clampi(roundi(center.y + bounds.size.y * 0.22), area.position.y, maxi(area.position.y, area.end.y - size.y)))
	# Follow the native pet position on every movement frame, without interpolation lag.
	if position != point:
		position = point
	if not visible:
		show()
