extends StatusIndicator
class_name SamTrayController

signal action_requested(action: int)

@onready var tray_menu: PopupMenu = $TrayMenu

var available: bool = false
var _last_hidden: bool = false
var _last_paused: bool = false


func _ready() -> void:
	# The tray is not available in embedded editor play or on unsupported platforms.
	available = (SystemManager.instance_allowed
		and DisplayServer.has_feature(DisplayServer.FEATURE_STATUS_INDICATOR)
		and NativeMenu.has_feature(NativeMenu.FEATURE_POPUP_MENU)
		and not Engine.is_embedded_in_editor())
	visible = available
	LocaleManager.language_changed.connect(_refresh_locale)
	_refresh_locale()
	if available:
		print("[Tray] Ready. Right-click the SamRAM notification area icon.")
	else:
		print("[Tray] Unavailable; run the project in a separate native window.")


func refresh(sam_hidden: bool, behavior_paused: bool) -> void:
	_last_hidden = sam_hidden
	_last_paused = behavior_paused
	if not available:
		return
	_set_text(SamContextMenu.Action.TOGGLE_VISIBILITY, LocaleManager.text("Show Sam") if sam_hidden else LocaleManager.text("Hide Sam"))
	_set_text(SamContextMenu.Action.PAUSE, LocaleManager.text("Resume") if behavior_paused else LocaleManager.text("Pause"))
	var state_text: String = "Hidden" if sam_hidden else ("Paused" if behavior_paused else "Active")
	tooltip = LocaleManager.text("SamRAM - " + state_text)


func _set_text(id: int, value: String) -> void:
	var index: int = tray_menu.get_item_index(id)
	if index >= 0 and tray_menu.get_item_text(index) != value:
		tray_menu.set_item_text(index, value)


func _on_tray_menu_id_pressed(id: int) -> void:
	if available:
		# Defer window changes until the native menu callback has returned.
		_dispatch_action.call_deferred(id)


func _dispatch_action(id: int) -> void:
	action_requested.emit(id)


func _refresh_locale() -> void:
	if not available:
		return
	for entry in [[SamContextMenu.Action.SETTINGS, "Settings"], [SamContextMenu.Action.STATISTICS, "Statistics"], [SamContextMenu.Action.ACHIEVEMENTS, "Achievements"], [SamContextMenu.Action.RELEASE_RAM, "Confiscate RAM"], [SamContextMenu.Action.STOP_REAL, "Stop real RAM demo"], [SamContextMenu.Action.RAMIND, "RAMind research lab"], [SamContextMenu.Action.ABOUT, "About"], [SamContextMenu.Action.HELP, "Quick guide"], [SamContextMenu.Action.EXIT, "Exit SamRAM"]]:
		_set_text(int(entry[0]), LocaleManager.text(str(entry[1])))
	refresh(_last_hidden, _last_paused)
