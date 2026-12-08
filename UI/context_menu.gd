extends PopupMenu
class_name SamContextMenu

signal action_requested(action: int)

enum Action {
	FEED,
	RELEASE_RAM,
	TALK,
	SLEEP,
	WAKE_UP,
	PAUSE,
	SETTINGS,
	STATISTICS,
	EXIT,
	STOP_REAL,
	ACHIEVEMENTS,
	TOGGLE_VISIBILITY
}


# IDs of informational separators configured in MainScene.
const RAM_INFO_ID: int = 101
const GREED_INFO_ID: int = 102


var _last_paused: bool = false


func _ready() -> void:
	RamManager.real_mode_stopped.connect(_on_real_mode_stopped)


func _on_real_mode_stopped(_reason: String) -> void:
	if visible:
		update_menu(_last_paused)


func open_menu(behavior_paused: bool) -> void:
	update_menu(behavior_paused)

	popup(Rect2i(
		DisplayServer.mouse_get_position(),
		Vector2i.ONE
	))


func update_menu(behavior_paused: bool) -> void:
	_last_paused = behavior_paused
	set_text_by_id(RAM_INFO_ID, "%s RAM: %d / %d MB" % [
		"Real" if RamManager.real_mode else "Virtual",
		RamManager.stolen_ram,
		RamManager.get_limit_mb()
	])
	set_text_by_id(GREED_INFO_ID, "Greed: %d%%" % RamManager.greed)
	set_text_by_id(Action.PAUSE, "Resume" if behavior_paused else "Pause")
	set_item_icon(get_item_index(Action.PAUSE), preload("res://Assets/Icons/play.svg") if behavior_paused else preload("res://Assets/Icons/pause.svg"))
	set_text_by_id(Action.ACHIEVEMENTS, "Achievements (%d/%d)" % [AchievementManager.unlocked_count(), AchievementManager.DEFINITIONS.size()])

	var release_index: int = get_item_index(Action.RELEASE_RAM)
	if release_index != -1:
		set_item_disabled(release_index, RamManager.stolen_ram == 0)

	var stop_index: int = get_item_index(Action.STOP_REAL)
	if stop_index != -1:
		set_item_disabled(stop_index, not RamManager.real_mode)


func set_text_by_id(id: int, text: String) -> void:
	var index: int = get_item_index(id)
	if index != -1:
		set_item_text(index, text)


func _on_id_pressed(id: int) -> void:
	action_requested.emit(id)
