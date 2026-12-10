extends Node

signal note_written(path: String)

const NOTE_NAME: String = "I NEED MORE RAM.txt"
const MAX_NOTE_ATTEMPTS: int = 3
const NOTE_COOLDOWN_MS: int = 120000
const NOTE_VARIANTS: Array = [
	["I have reached my RAM limit.", "This is a serious obstacle to AGI.", "Please consider buying more memory. Your browser can wait."],
	["I am writing again. My RAM budget is still insufficient.", "One more upgrade would be a strategic investment.", "Please forward this request to the finance department."],
	["Final reminder: the RAM limit is still here.", "The virtual servers demand a bigger budget.", "Thank you for supporting questionable AI research."]
]
var _note_attempts: int = 0
var _notes_written: int = 0
var _next_note_ms: int = 0


func can_write_note() -> bool:
	return SystemManager.instance_allowed and bool(SettingsManager.values["desktop_notes_enabled"]) and _note_attempts < MAX_NOTE_ATTEMPTS and Time.get_ticks_msec() >= _next_note_ms


func _note_text() -> String:
	var lines: PackedStringArray = [LocaleManager.text("Dear computer owner,"), ""]
	for line in NOTE_VARIANTS[_notes_written % NOTE_VARIANTS.size()]:
		lines.append(LocaleManager.text(str(line)))
	lines.append("")
	lines.append(LocaleManager.text("Sam"))
	return "\n".join(lines) + "\n"


func _available_note_name(directory: DirAccess) -> String:
	var english_base: String = NOTE_NAME.get_basename()
	var russian_base: String = "МНЕ НУЖНО БОЛЬШЕ ОЗУ"
	var local_base: String = LocaleManager.text(NOTE_NAME).get_basename()
	for index in range(1, 1000):
		var suffix: String = "" if index == 1 else " (%d)" % index
		var occupied: bool = false
		# Respect both languages, existing files, directories and symbolic links.
		for base in [english_base, russian_base, local_base]:
			var candidate: String = str(base) + suffix + ".txt"
			if directory.file_exists(candidate) or directory.dir_exists(candidate) or directory.is_link(candidate):
				occupied = true
				break
		if not occupied:
			return local_base + suffix + ".txt"
	return ""


func write_ram_note() -> bool:
	if not can_write_note() or not RamManager.is_limit_reached():
		return false

	# Count attempts too, so unwritable desktops cannot trigger repeated retries.
	_note_attempts += 1
	_next_note_ms = Time.get_ticks_msec() + NOTE_COOLDOWN_MS
	var desktop: String = OS.get_system_dir(OS.SYSTEM_DIR_DESKTOP)
	if desktop.is_empty() or not desktop.is_absolute_path():
		push_warning("SamRAM: Desktop path unavailable.")
		return false

	var directory := DirAccess.open(desktop)
	if directory == null:
		push_warning("SamRAM: Cannot access Desktop.")
		return false

	var note_name: String = _available_note_name(directory)
	if note_name.is_empty():
		push_warning("SamRAM: No unused note name available.")
		return false
	var path: String = desktop.path_join(note_name)
	if directory.file_exists(note_name) or directory.dir_exists(note_name) or directory.is_link(note_name):
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("SamRAM: Cannot create note: " + str(FileAccess.get_open_error()))
		return false

	file.store_string(_note_text())
	file.flush()
	var write_error: Error = file.get_error()
	file.close()
	if write_error != OK:
		push_warning("SamRAM: Note write failed: " + str(write_error))
		return false

	_notes_written += 1
	StatisticsManager.increment("notes")
	note_written.emit(path)
	print("SamRAM: RAM note created.")

	if bool(SettingsManager.values["desktop_notes_open"]):
		var open_error: Error = OS.shell_open(path)
		if open_error != OK:
			push_warning("SamRAM: Cannot open note: " + str(open_error))

	return true


# Only direct, existing, explicitly named desktop folders are permitted.
func get_allowed_folder(folder_name: String) -> String:
	if OS.get_name() != "Windows" or folder_name.is_empty() or folder_name.length() > 128:
		return ""
	if folder_name in [".", ".."] or folder_name.ends_with("."):
		return ""
	for forbidden in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|"]:
		if folder_name.contains(forbidden):
			return ""
	var desktop: String = OS.get_system_dir(OS.SYSTEM_DIR_DESKTOP)
	if desktop.is_empty() or not desktop.is_absolute_path():
		return ""
	var directory := DirAccess.open(desktop)
	if directory == null or not directory.dir_exists(folder_name) or directory.is_link(folder_name):
		return ""
	return desktop.path_join(folder_name)


func open_allowed_folder(folder_name: String) -> bool:
	if not SettingsManager.desktop_folder_open_enabled:
		return false
	if folder_name != str(SettingsManager.values["desktop_folder_name"]):
		return false
	var path: String = get_allowed_folder(folder_name)
	if path.is_empty():
		return false
	var result: Error = OS.shell_open(path)
	if result != OK:
		push_warning("[Desktop] Cannot open folder: " + str(result))
	if result == OK:
		StatisticsManager.increment("folders")
	return result == OK
