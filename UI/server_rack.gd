extends Window

# One small native window per fictional rack. No mouse warping or OS files.
var server_id: int = 0
var _level: int = 1
var _dragging: bool = false
var _drag_offset: Vector2i
var _original_style: StyleBoxFlat
var _agi_style: StyleBoxFlat

func _ready() -> void:
	_original_style = $Rack.get_theme_stylebox("panel") as StyleBoxFlat
	_agi_style = _original_style.duplicate() as StyleBoxFlat
	_agi_style.border_color = Color("d5ad63")
	_agi_style.bg_color = Color("272622")
	LocaleManager.language_changed.connect(_refresh_locale)
	_refresh_locale()
	set_process(false)

func setup(id: int, level: int) -> void:
	server_id = id
	update_level(level)

func show_at(saved_position: Vector2i) -> void:
	if _dragging:
		return
	if not visible:
		position = saved_position
		show()
	# Set the absolute position AFTER the native window exists as well.
	# Reconcile existing windows when a new rack is created.
	if position != saved_position:
		position = saved_position
	_restore_saved_position.call_deferred(saved_position)

func _restore_saved_position(saved_position: Vector2i) -> void:
	if not visible or _dragging:
		return
	# Query the actual native coordinates, not only the cached Window property.
	var window_id: int = get_window_id()
	if DisplayServer.window_get_position(window_id) != saved_position:
		position = saved_position
		DisplayServer.window_set_position(saved_position, window_id)

func update_level(level: int) -> void:
	_level = level
	%RackTitle.text = LocaleManager.text("SERVER %02d") % server_id
	var complete: bool = AgiManager.progress() >= 100.0
	%Tier.text = LocaleManager.text("AGI ONLINE") if complete else LocaleManager.text("TIER %d") % level
	%Tier.add_theme_color_override("font_color", Color("e9c47d") if complete else Color("52d1ba"))
	$Rack.add_theme_stylebox_override("panel", _agi_style if complete else _original_style)
	for light in [$Rack/Content/Bay1/Light1, %Light2, %Light3]:
		light.color = Color("f1cd7b") if complete else Color("3de0ad")
	%Light2.visible = level >= 2
	%Light3.visible = level >= 3

func _on_drag_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_drag_offset = DisplayServer.mouse_get_position() - position
			_dragging = true
			set_process(true)
		else:
			_finish_drag()
		get_viewport().set_input_as_handled()

func _process(_delta: float) -> void:
	if not _dragging:
		return
	if not visible or not (DisplayServer.mouse_get_button_state() & MOUSE_BUTTON_MASK_LEFT):
		_finish_drag()
		return
	position = DisplayServer.mouse_get_position() - _drag_offset

func _finish_drag() -> void:
	if not _dragging:
		return
	_dragging = false
	set_process(false)
	DatacenterManager.move_server(server_id, position)

func _on_close_requested() -> void:
	# Use Statistics to control visibility; never delete saved racks on close.
	_finish_drag()
	StatisticsManager.show_servers = false
	StatisticsManager.save_progress()
	DatacenterManager.refresh_display()

func _refresh_locale() -> void:
	title = LocaleManager.text("SamRAM server")
	update_level(_level)
