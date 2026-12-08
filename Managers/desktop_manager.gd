extends Node

signal note_written(path: String)

const NOTE_NAME: String = "I NEED MORE RAM.txt"

const NOTE_TEXT: String = "Dear computer owner,\n\nI have reached my RAM limit.\nThis is a serious obstacle to AGI.\nPlease consider buying more memory.\nYour browser can wait.\n\nSam\n"

var _note_attempted: bool = false


func can_write_note() -> bool:
	return bool(SettingsManager.values["desktop_notes_enabled"]) and not _note_attempted


func write_ram_note() -> bool:
	if not can_write_note() or RamManager.can_steal():
		return false

	# Only one automatic attempt per session, including failures.
	_note_attempted = true
	var desktop: String = OS.get_system_dir(OS.SYSTEM_DIR_DESKTOP)
	if desktop.is_empty() or not desktop.is_absolute_path():
		push_warning("SamRAM: Desktop path unavailable.")
		return false

	var directory := DirAccess.open(desktop)
	if directory == null:
		push_warning("SamRAM: Cannot access Desktop.")
		return false

	var path: String = desktop.path_join(NOTE_NAME)
	# Never intentionally overwrite or open an existing note or link.
	if directory.file_exists(NOTE_NAME) or directory.dir_exists(NOTE_NAME) or directory.is_link(NOTE_NAME):
		print("SamRAM: Note already exists; skipping.")
		return false

	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("SamRAM: Cannot create note: " + str(FileAccess.get_open_error()))
		return false

	file.store_string(NOTE_TEXT)
	file.flush()
	var write_error: Error = file.get_error()
	file.close()
	if write_error != OK:
		push_warning("SamRAM: Note write failed: " + str(write_error))
		return false

	note_written.emit(path)
	print("SamRAM: RAM note created.")

	if bool(SettingsManager.values["desktop_notes_open"]):
		var open_error: Error = OS.shell_open(path)
		if open_error != OK:
			push_warning("SamRAM: Cannot open note: " + str(open_error))

	return true
