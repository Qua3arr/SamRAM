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
	EXIT
}


# IDs of informational separators configured in MainScene.
const RAM_INFO_ID: int = 101
const GREED_INFO_ID: int = 102


func open_menu(behavior_paused: bool) -> void:
	update_menu(behavior_paused)

	popup(Rect2i(
		DisplayServer.mouse_get_position(),
		Vector2i.ONE
	))


func update_menu(behavior_paused: bool) -> void:
	set_text_by_id(RAM_INFO_ID, "Stolen RAM: %d / %d MB" % [
		RamManager.stolen_ram,
		RamManager.MAX_RAM_MB
	])
	set_text_by_id(GREED_INFO_ID, "Greed: %d%%" % RamManager.greed)
	set_text_by_id(Action.PAUSE, "Resume" if behavior_paused else "Pause")

	var release_index: int = get_item_index(Action.RELEASE_RAM)
	if release_index != -1:
		set_item_disabled(release_index, RamManager.stolen_ram == 0)


func set_text_by_id(id: int, text: String) -> void:
	var index: int = get_item_index(id)
	if index != -1:
		set_item_text(index, text)


func _on_id_pressed(id: int) -> void:
	action_requested.emit(id)
