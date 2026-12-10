extends Node

# Windows-only desktop integration. The lock belongs to this user_data directory.
# No PID guessing, process killing, network listeners or background helpers.
const LOCK_PATH: String = "user://samram.instance.lock"
const RUN_KEY: String = "HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Run"
const RUN_VALUE: String = "SamRAM"
var instance_allowed: bool = true
var _instance_lock: FileAccess

func _ready() -> void:
	if OS.get_name() != "Windows":
		return
	# On Windows safe-save sharing denies concurrent readers/writers. WRITE_READ
	# opens the actual lock file (unlike WRITE, which may use a temporary file).
	# Enable it only for acquiring the lock; don't change other saves.
	OS.set_use_file_access_save_and_swap(true)
	_instance_lock = FileAccess.open(LOCK_PATH, FileAccess.WRITE_READ)
	if _instance_lock != null:
		# Verify the exclusive sharing behaviour in this particular engine build.
		var probe: FileAccess = FileAccess.open(LOCK_PATH, FileAccess.READ)
		if probe != null:
			probe.close()
			_instance_lock.close()
			_instance_lock = null
	OS.set_use_file_access_save_and_swap(false)
	if _instance_lock == null:
		instance_allowed = false
		var message: String = "SamRAM is already running, or its instance lock could not be opened. Check the system tray and close the existing instance before trying again."
		print("[System] ", message)
		if DisplayServer.get_name() != "headless":
			OS.alert(LocaleManager.text(message), "SamRAM")
		get_tree().quit(1)
	else:
		# Keep the handle open until ALL other autoloads have finished saving.
		# Windows releases it even after a crash. The empty file can stay on disk.
		print("[System] Single-instance lock acquired.")

func _exit_tree() -> void:
	if _instance_lock != null:
		_instance_lock.close()
		_instance_lock = null

func can_configure_startup() -> bool:
	return OS.get_name() == "Windows" and not OS.has_feature("editor") and FileAccess.file_exists(_registry_exe())

func can_hide_taskbar() -> bool:
	return OS.get_name() == "Windows" and not Engine.is_embedded_in_editor() and DisplayServer.has_feature(DisplayServer.FEATURE_STATUS_INDICATOR) and NativeMenu.has_feature(NativeMenu.FEATURE_POPUP_MENU)

func _registry_exe() -> String:
	return OS.get_environment("SystemRoot").path_join("System32/reg.exe")

# 1 = registered, 0 = not registered, -1 = cannot determine safely.
# Windows may independently disable a registered startup app in Settings.
func get_startup_registration() -> int:
	if not can_configure_startup():
		return -1
	var output: Array = []
	var result: int = OS.execute(_registry_exe(), PackedStringArray(["query", RUN_KEY, "/v", RUN_VALUE]), output, true)
	if result == 0:
		return 1
	if result != 1:
		return -1
	# Distinguish an absent value from an inaccessible registry key.
	return 0 if OS.execute(_registry_exe(), PackedStringArray(["query", RUN_KEY]), [], true) == 0 else -1

# Invoked ONLY by an explicit Apply of a changed startup switch.
func set_startup_registration(enabled: bool) -> Error:
	if not instance_allowed or not can_configure_startup():
		return ERR_UNAVAILABLE
	var status: int = get_startup_registration()
	if status < 0:
		return ERR_CANT_OPEN
	if enabled:
		var executable: String = OS.get_executable_path().replace("/", "\\")
		if not executable.to_lower().ends_with(".exe") or not FileAccess.file_exists(executable):
			return ERR_INVALID_PARAMETER
		var command: String = '"' + executable + '"'
		if command.length() > 260:
			return ERR_INVALID_PARAMETER
		# OS.execute on Windows adds outer argument quotes when needed, but
		# does not escape embedded quotes. Pass literal quotes to reg.exe so
		# the stored executable path is quoted, including paths with spaces.
		var registry_data: String = command.replace('"', '\\"')
		var output: Array = []
		var result: int = OS.execute(_registry_exe(), PackedStringArray(["add", RUN_KEY, "/v", RUN_VALUE, "/t", "REG_SZ", "/d", registry_data, "/f"]), output, true)
		if result != 0:
			push_warning("[System] Startup registration failed (reg.exe exit %d): %s" % [result, str(output)])
			return ERR_CANT_CREATE
	elif status == 1:
		var output: Array = []
		var result: int = OS.execute(_registry_exe(), PackedStringArray(["delete", RUN_KEY, "/v", RUN_VALUE, "/f"]), output, true)
		if result != 0:
			push_warning("[System] Startup removal failed (reg.exe exit %d): %s" % [result, str(output)])
			return ERR_CANT_CREATE
	return OK if get_startup_registration() == int(enabled) else FAILED
