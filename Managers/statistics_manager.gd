extends Node

# Lifetime counters, plus purely virtual gameplay progress.
const SAVE_PATH: String = "user://progress.cfg"
const TEMP_PATH: String = "user://progress.tmp"
const SAVE_INTERVAL: float = 15.0
const DEFAULTS: Dictionary = {
	"sessions": 0,
	"runtime_seconds": 0.0,
	"virtual_total_mb": 0,
	"real_total_mb": 0,
	"virtual_peak_mb": 0,
	"real_peak_mb": 0,
	"virtual_current_mb": 0,
	"greed": 0,
	"thefts": 0,
	"confiscations": 0,
	"throws": 0,
	"distance_px": 0.0,
	"notes": 0,
	"cursor_grabs": 0,
	"folders": 0,
	"events": 0,
}

var values: Dictionary = DEFAULTS.duplicate()
var achievement_unlocks: Dictionary = {}
var achievement_notifications: bool = true
var last_save_error: Error = OK
var load_warning: String = ""
var _last_tick_ms: int = 0
var _save_elapsed: float = 0.0


func _ready() -> void:
	if not SystemManager.instance_allowed:
		set_process(false)
		return
	load_progress()
	_last_tick_ms = Time.get_ticks_msec()
	increment("sessions")
	# Keep running when the pet is paused or a native settings window is open.
	process_mode = Node.PROCESS_MODE_ALWAYS


func load_progress() -> void:
	values = DEFAULTS.duplicate()
	achievement_unlocks = {}
	achievement_notifications = true
	var cfg := ConfigFile.new()
	var error: Error = cfg.load(SAVE_PATH)
	if error != OK:
		if error != ERR_FILE_NOT_FOUND:
			load_warning = "Previous progress could not be read."
			push_warning("[Statistics] Cannot load progress: " + str(error))
		return
	for key in DEFAULTS:
		var value: Variant = cfg.get_value("Progress", key, DEFAULTS[key])
		if typeof(DEFAULTS[key]) == TYPE_INT and typeof(value) == TYPE_INT:
			values[key] = maxi(0, int(value))
		elif typeof(DEFAULTS[key]) == TYPE_FLOAT and typeof(value) in [TYPE_FLOAT, TYPE_INT]:
			var number: float = float(value)
			if is_finite(number) and number >= 0.0:
				values[key] = number
	var saved_unlocks: Variant = cfg.get_value("Achievements", "unlocked", {})
	if saved_unlocks is Dictionary:
		for key in saved_unlocks:
			if key is String and saved_unlocks[key] is int and int(saved_unlocks[key]) > 0:
				achievement_unlocks[key] = saved_unlocks[key]
	var saved_notifications: Variant = cfg.get_value("Achievements", "notifications", true)
	if saved_notifications is bool:
		achievement_notifications = saved_notifications
	values["greed"] = clampi(int(values["greed"]), 0, 100)
	values["virtual_current_mb"] = clampi(int(values["virtual_current_mb"]), 0, 4096)
	values["virtual_peak_mb"] = clampi(maxi(int(values["virtual_peak_mb"]), int(values["virtual_current_mb"])), 0, 4096)
	values["real_peak_mb"] = clampi(int(values["real_peak_mb"]), 0, 128)


func save_progress() -> Error:
	if not SystemManager.instance_allowed:
		return ERR_BUSY
	_update_runtime()
	var cfg := ConfigFile.new()
	cfg.set_value("Meta", "version", 2)
	for key in DEFAULTS:
		cfg.set_value("Progress", key, values[key])
	cfg.set_value("Achievements", "unlocked", achievement_unlocks)
	cfg.set_value("Achievements", "notifications", achievement_notifications)
	# Write to a temporary file before replacing the old save.
	var error: Error = cfg.save(TEMP_PATH)
	if error == OK:
		error = DirAccess.rename_absolute(TEMP_PATH, SAVE_PATH)
	last_save_error = error
	if error != OK:
		push_warning("[Statistics] Cannot save progress: " + str(error))
	return error


func increment(key: String) -> void:
	if DEFAULTS.has(key) and typeof(DEFAULTS[key]) == TYPE_INT:
		values[key] = int(values[key]) + 1


func record_theft(amount: int, current_mb: int, is_real: bool, greed: int) -> void:
	if amount <= 0:
		return
	var total_key: String = "real_total_mb" if is_real else "virtual_total_mb"
	var peak_key: String = "real_peak_mb" if is_real else "virtual_peak_mb"
	values[total_key] = int(values[total_key]) + amount
	values[peak_key] = maxi(int(values[peak_key]), current_mb)
	values["greed"] = clampi(greed, 0, 100)
	if not is_real:
		values["virtual_current_mb"] = current_mb
	increment("thefts")


func clear_virtual_ram() -> void:
	values["virtual_current_mb"] = 0


func record_distance(distance: float) -> void:
	if is_finite(distance) and distance > 0.0:
		values["distance_px"] = float(values["distance_px"]) + distance


func _update_runtime() -> void:
	var now: int = Time.get_ticks_msec()
	if _last_tick_ms > 0:
		values["runtime_seconds"] = float(values["runtime_seconds"]) + maxf(0.0, float(now - _last_tick_ms) / 1000.0)
	_last_tick_ms = now


func _process(delta: float) -> void:
	_update_runtime()
	_save_elapsed += delta
	if _save_elapsed >= SAVE_INTERVAL:
		_save_elapsed = 0.0
		save_progress()


func _exit_tree() -> void:
	save_progress()
