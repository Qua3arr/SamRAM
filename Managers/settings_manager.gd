extends Node
signal settings_changed

const SAVE_PATH = "user://settings.cfg"

const DEFAULTS = {
	"language": "en",
	"movement_enabled": true,
	"activity_mode": 2,
	"activity_speech": 100,
	"activity_ram": 100,
	"activity_events": 100,
	"activity_desktop": 100,
	"multi_monitor": false,
	"audio_enabled": true,
	"audio_master": 65,
	"audio_voice": 45,
	"audio_steps": 20,
	"audio_effects": 60,
	"audio_notifications": 70,
	"speech_enabled": true,
	"show_ram_indicator": true,
	"throw_enabled": true,
	"always_on_top": true,
	"hide_taskbar_icon": false,
	"movement_speed": 120.0,
	"character_size_percent": 100,
	"max_fps": 30,
	"adaptive_fps": true,
	"low_usage_hidden": true,
	"performance_monitor": false,
	"real_ram_limit_mb": 64,
	"real_ram_step_mb": 32,
	"real_ram_timeout_seconds": 300,
	"training_intensity": 50,
	"welcome_seen": false,
	"event_notifications": true,
	"real_gpu_training_mode": 0,
	"desktop_notes_enabled": false,
	"desktop_notes_open": false,
	"random_events_enabled": true,
	"window_interactions_enabled": false,
	"cursor_interactions_enabled": true,
	"desktop_folder_name": ""
}

var values: Dictionary = DEFAULTS.duplicate()
# Explicit session-only permission; never restored from disk.
var real_gpu_training_enabled: bool = false
var cursor_grab_enabled: bool = false
var desktop_folder_open_enabled: bool = false


func _ready() -> void:
	load_settings()


func load_settings() -> void:
	var config = ConfigFile.new()

	values = DEFAULTS.duplicate()

	if config.load(SAVE_PATH) == OK:
		for key in DEFAULTS:
			values[key] = config.get_value("Settings", key, DEFAULTS[key])

	validate_settings(values)
	LocaleManager.set_language(str(values["language"]))
	settings_changed.emit()


func save_settings(new_values: Dictionary, notify: bool = true) -> Error:
	if not SystemManager.instance_allowed:
		return ERR_BUSY
	var updated = values.duplicate()

	for key in DEFAULTS:
		if new_values.has(key):
			updated[key] = new_values[key]

	validate_settings(updated)

	var config = ConfigFile.new()

	for key in updated:
		config.set_value("Settings", key, updated[key])

	var error: Error = config.save("user://settings.tmp")
	if error == OK:
		error = DirAccess.rename_absolute("user://settings.tmp", SAVE_PATH)

	if error != OK:
		return error

	values = updated
	if notify:
		LocaleManager.set_language(str(values["language"]))
		settings_changed.emit()

	return OK


func validate_settings(data: Dictionary) -> void:
	for key in DEFAULTS:
		var value: Variant = data.get(key, DEFAULTS[key])
		var expected: int = typeof(DEFAULTS[key])
		if expected == TYPE_INT or expected == TYPE_FLOAT:
			if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)):
				data[key] = DEFAULTS[key]
		elif typeof(value) != expected:
			data[key] = DEFAULTS[key]
	data["welcome_seen"] = bool(data.get("welcome_seen", false))
	data["language"] = "ru" if str(data["language"]) == "ru" else "en"
	data["activity_mode"] = clampi(int(data["activity_mode"]), 0, 4)
	data["multi_monitor"] = bool(data["multi_monitor"])
	for category in ["speech", "ram", "events", "desktop"]:
		var activity_key: String = "activity_" + category
		data[activity_key] = clampi(int(data[activity_key]), 0, 200)
	data["audio_enabled"] = bool(data["audio_enabled"])
	for category in ["master", "voice", "steps", "effects", "notifications"]:
		var key: String = "audio_" + category
		data[key] = clampi(int(data[key]), 0, 100)
	data["window_interactions_enabled"] = bool(data["window_interactions_enabled"])
	data["hide_taskbar_icon"] = bool(data["hide_taskbar_icon"])
	data["movement_speed"] = clampf(float(data["movement_speed"]), 40.0, 300.0)
	data["character_size_percent"] = clampi(roundi(float(data["character_size_percent"]) / 5.0) * 5, 50, 200)

	for key in ["adaptive_fps", "low_usage_hidden", "performance_monitor"]:
		data[key] = bool(data[key])
	if int(data["max_fps"]) not in [15, 30, 60]:
		data["max_fps"] = 30

	data["real_ram_limit_mb"] = RamManager.normalize_requested_limit_mb(int(data["real_ram_limit_mb"]))
	if int(data["real_ram_step_mb"]) not in RamManager.REAL_STEPS:
		data["real_ram_step_mb"] = 32
	if int(data["real_ram_timeout_seconds"]) not in RamManager.REAL_TIMEOUTS:
		data["real_ram_timeout_seconds"] = RamManager.DEFAULT_REAL_SESSION_SECONDS
	data["training_intensity"] = clampi(int(data["training_intensity"]), 0, 100)
	data["real_gpu_training_mode"] = clampi(int(data.get("real_gpu_training_mode", 0)), 0, 1)


func get_defaults() -> Dictionary:
	return DEFAULTS.duplicate()
	


const ACTIVITY_RATES = [0.45, 0.75, 1.0, 1.35, 1.8]

func activity_rate(category: String = "") -> float:
	var rate: float = float(ACTIVITY_RATES[int(values["activity_mode"])])
	if not category.is_empty():
		rate *= float(values.get("activity_" + category, 100)) / 100.0
	return rate
