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


func _ready() -> void:
	force_native = true
	always_on_top = false

func open_menu(behavior_paused: bool) -> void:
	build_menu(behavior_paused)

	popup(Rect2i(
		DisplayServer.mouse_get_position(),
		Vector2i.ONE
	))


func build_menu(behavior_paused: bool) -> void:
	clear()

	add_separator("SamRAM")

	add_separator(
		"Stolen RAM: %d / %d MB" % [
			RamManager.stolen_ram,
			RamManager.MAX_RAM_MB
		]
	)

	add_separator(
		"Greed: %d%%" % RamManager.greed
	)

	add_item("Confiscate RAM", Action.RELEASE_RAM)
	add_item("Talk to Sam", Action.TALK)

	add_separator()

	add_item("Send to bed", Action.SLEEP)
	add_item("Wake", Action.WAKE_UP)

	if behavior_paused:
		add_item("Resume", Action.PAUSE)
	else:
		add_item("Pause", Action.PAUSE)

	add_separator()

	add_item("Settings", Action.SETTINGS)
	add_item("Stats", Action.STATISTICS)

	add_separator()

	add_item("Close SamRAM", Action.EXIT)

	if RamManager.stolen_ram == 0:
		disable_item(Action.RELEASE_RAM)

	disable_item(Action.TALK)
	disable_item(Action.SETTINGS)
	disable_item(Action.STATISTICS)


func disable_item(id: int) -> void:
	var index = get_item_index(id)

	if index != -1:
		set_item_disabled(index, true)


func _on_id_pressed(id: int) -> void:
	action_requested.emit(id)
