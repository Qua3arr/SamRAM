extends Node

signal progress_replaced

# Lifetime counters, plus purely virtual gameplay progress.
const SAVE_PATH: String = "user://progress.cfg"
const BACKUP_PATH: String = "user://progress.backup.cfg"
const BACKUP_TEMP: String = "user://progress.backup.tmp"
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
	"window_visits": 0,
	"model_releases": 0,
	"server_incidents": 0,
	"agi_progress": 0.0,
	"agi_milestone_announced": 0,
	"agi_complete_announced": 0,
	"servers_built": 0,
	"server_upgrades": 0,
	"infrastructure_spent_mb": 0,
	"research_spent_mb": 0,
}

var values: Dictionary = DEFAULTS.duplicate()
var server_records: Array[Dictionary] = []
var auto_infrastructure: bool = true
var show_servers: bool = true
var achievement_unlocks: Dictionary = {}
var achievement_notifications: bool = true
var last_save_error: Error = OK
var load_warning: String = ""
var _last_tick_ms: int = 0
var _save_elapsed: float = 0.0
var _preserve_unreadable: bool = false
var _damaged_primary_archived: bool = false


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
	server_records.clear()
	auto_infrastructure = true
	show_servers = true
	achievement_unlocks = {}
	achievement_notifications = true
	var cfg := ConfigFile.new()
	var error: Error = cfg.load(SAVE_PATH)
	if error != OK or not cfg.has_section("Progress"):
		if FileAccess.file_exists(SAVE_PATH):
			_preserve_unreadable = true
			load_warning = "Previous progress could not be read. The original will be preserved."
			_preserve_damaged_progress()
		elif not FileAccess.file_exists(BACKUP_PATH):
			return
		cfg = ConfigFile.new()
		if cfg.load(BACKUP_PATH) != OK or not cfg.has_section("Progress"):
			return
		load_warning = "Progress recovered from the previous backup."
		# Keep the known-good backup until a new valid primary is written.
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
	values["agi_progress"] = clampf(float(values["agi_progress"]), 0.0, 100.0)
	var saved_servers: Variant = cfg.get_value("Infrastructure", "servers", [])
	if saved_servers is Array:
		var ids: Array[int] = []
		for record in saved_servers:
			if server_records.size() >= 4:
				break
			if not record is Dictionary:
				continue
			var id: Variant = record.get("id", 0)
			var level: Variant = record.get("level", 0)
			var point: Variant = record.get("position", null)
			if not id is int or int(id) < 1 or int(id) > 4 or int(id) in ids:
				continue
			if not level is int or int(level) < 1 or int(level) > 3 or not point is Vector2i:
				continue
			ids.append(int(id))
			server_records.append({"id": int(id), "level": int(level), "position": point})
	var saved_auto: Variant = cfg.get_value("Infrastructure", "auto", true)
	var saved_visible: Variant = cfg.get_value("Infrastructure", "visible", true)
	if saved_auto is bool:
		auto_infrastructure = saved_auto
	if saved_visible is bool:
		show_servers = saved_visible
	values["greed"] = clampi(int(values["greed"]), 0, 100)
	values["virtual_current_mb"] = clampi(int(values["virtual_current_mb"]), 0, 4096)
	values["virtual_peak_mb"] = clampi(maxi(int(values["virtual_peak_mb"]), int(values["virtual_current_mb"])), 0, 4096)
	values["real_peak_mb"] = clampi(int(values["real_peak_mb"]), 0, 9000000000000)


func _preserve_damaged_progress() -> bool:
	if not _preserve_unreadable:
		return true
	var path: String = "user://progress.damaged.%d.%d.cfg" % [int(Time.get_unix_time_from_system()), Time.get_ticks_msec()]
	var error: Error = DirAccess.copy_absolute(ProjectSettings.globalize_path(SAVE_PATH), ProjectSettings.globalize_path(path))
	if error != OK:
		last_save_error = error
		return false
	_preserve_unreadable = false
	_damaged_primary_archived = true
	return true


func _backup_primary() -> Error:
	if not FileAccess.file_exists(SAVE_PATH):
		return OK
	var check := ConfigFile.new()
	if check.load(SAVE_PATH) != OK or not check.has_section("Progress"):
		# Never replace a good backup with a broken primary.
		if not _damaged_primary_archived:
			_preserve_unreadable = true
			if not _preserve_damaged_progress():
				return last_save_error
		return OK
	var error: Error = DirAccess.copy_absolute(ProjectSettings.globalize_path(SAVE_PATH), ProjectSettings.globalize_path(BACKUP_TEMP))
	if error == OK:
		error = DirAccess.rename_absolute(BACKUP_TEMP, BACKUP_PATH)
	return error


func progress_snapshot() -> Dictionary:
	_update_runtime()
	return {"values": values.duplicate(true), "servers": server_records.duplicate(true), "unlocks": achievement_unlocks.duplicate(true)}


func save_progress() -> Error:
	if not SystemManager.instance_allowed:
		return ERR_BUSY
	_update_runtime()
	var error: Error = _write_progress(values, server_records, achievement_unlocks)
	if error == OK:
		_save_elapsed = 0.0
	return error


func _write_progress(data: Dictionary, servers: Array[Dictionary], unlocks: Dictionary) -> Error:
	if not _preserve_damaged_progress():
		return last_save_error
	var cfg := ConfigFile.new()
	cfg.set_value("Meta", "version", 3)
	cfg.set_value("Infrastructure", "servers", servers)
	cfg.set_value("Infrastructure", "auto", auto_infrastructure)
	cfg.set_value("Infrastructure", "visible", show_servers)
	for key in DEFAULTS:
		cfg.set_value("Progress", key, data[key])
	cfg.set_value("Achievements", "unlocked", unlocks)
	cfg.set_value("Achievements", "notifications", achievement_notifications)
	# Replace only after a complete write. Never clear the current progress
	# or alter runtime state if writing the replacement failed.
	var error: Error = cfg.save(TEMP_PATH)
	if error == OK:
		error = _backup_primary()
	if error == OK:
		error = DirAccess.rename_absolute(TEMP_PATH, SAVE_PATH)
	last_save_error = error
	if error == OK:
		_damaged_primary_archived = false
	if error != OK:
		push_warning("[Statistics] Cannot save progress: " + str(error))
	return error


# Called with data validated by ProgressTransfer, or our own defaults.
func replace_progress(data: Dictionary, servers: Array[Dictionary], unlocks: Dictionary) -> Error:
	if not SystemManager.instance_allowed:
		return ERR_BUSY
	var error: Error = _write_progress(data, servers, unlocks)
	if error != OK:
		return error
	values = data.duplicate(true)
	server_records.assign(servers.duplicate(true))
	achievement_unlocks = unlocks.duplicate(true)
	load_warning = ""
	_last_tick_ms = Time.get_ticks_msec()
	_save_elapsed = 0.0
	progress_replaced.emit()
	return OK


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
	if Time.get_ticks_msec() - _last_tick_ms >= 1000:
		_update_runtime()
	_save_elapsed += delta
	if _save_elapsed >= SAVE_INTERVAL:
		_save_elapsed = 0.0
		save_progress()


func _exit_tree() -> void:
	save_progress()
