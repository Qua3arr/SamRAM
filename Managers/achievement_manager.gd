extends Node

signal achievements_unlocked(titles: PackedStringArray)
signal notifications_changed(enabled: bool)

const CHECK_INTERVAL: float = 0.5
const DEFINITIONS: Array[Dictionary] = [
	{"id": "first_byte", "title": "First Byte", "description": "Steal RAM for the first time.", "key": "thefts", "target": 1, "unit": ""},
	{"id": "rampocalypse", "title": "RAMpocalypse", "description": "Reach 4 GB of virtual RAM at once.", "key": "virtual_peak_mb", "target": 4096, "unit": "MB"},
	{"id": "greed", "title": "Unlimited Greed", "description": "Reach 100% greed.", "key": "greed", "target": 100, "unit": "%"},
	{"id": "frequent_flyer", "title": "Frequent Flyer", "description": "Throw Sam 50 times.", "key": "throws", "target": 50, "unit": ""},
	{"id": "cursor", "title": "My Cursor Now", "description": "Successfully move the cursor 10 times.", "key": "cursor_grabs", "target": 10, "unit": ""},
	{"id": "note", "title": "Dear Human", "description": "Create your first desktop note.", "key": "notes", "target": 1, "unit": ""},
	{"id": "explorer", "title": "Explorer", "description": "Open 5 approved desktop folders.", "key": "folders", "target": 5, "unit": ""},
	{"id": "agi", "title": "AGI Soon", "description": "Steal 100 GB of virtual RAM in total.", "key": "virtual_total_mb", "target": 102400, "unit": "MB"},
	{"id": "confiscation", "title": "Give It Back!", "description": "Confiscate RAM 10 times.", "key": "confiscations", "target": 10, "unit": ""},
	{"id": "walk", "title": "World Traveler", "description": "Walk 100,000 pixels autonomously.", "key": "distance_px", "target": 100000, "unit": "px"},
	{"id": "events", "title": "Drama Queen", "description": "Complete 25 random events.", "key": "events", "target": 25, "unit": ""},
	{"id": "runtime", "title": "Always Online", "description": "Run SamRAM for 1 hour in total.", "key": "runtime_seconds", "target": 3600, "unit": "s"},
	{"id": "first_server", "title": "Hello, Compute!", "description": "Build your first virtual server.", "key": "servers_built", "target": 1, "unit": ""},
	{"id": "full_rack", "title": "Rack City", "description": "Build four virtual servers.", "key": "server_count", "target": 4, "unit": ""},
	{"id": "first_upgrade", "title": "More Power", "description": "Upgrade a virtual server.", "key": "server_upgrades", "target": 1, "unit": ""},
	{"id": "tier_three", "title": "Maximum Compute", "description": "Bring a server to Tier 3.", "key": "max_server_level", "target": 3, "unit": ""},
	{"id": "datacenter_max", "title": "Hyperscaler", "description": "Reach total compute level 12.", "key": "compute_level", "target": 12, "unit": ""},
	{"id": "agi_25", "title": "Research Intern", "description": "Reach 25% fictional AGI progress.", "key": "agi_progress", "target": 25, "unit": "%"},
	{"id": "agi_50", "title": "Halfway There", "description": "Reach 50% fictional AGI progress.", "key": "agi_progress", "target": 50, "unit": "%"},
	{"id": "agi_100", "title": "AGI Achieved?", "description": "Reach 100% fictional AGI progress.", "key": "agi_progress", "target": 100, "unit": "%"},
	{"id": "window_first", "title": "Window Seat", "description": "Sit on an active window for the first time.", "key": "window_visits", "target": 1, "unit": ""},
	{"id": "model_release", "title": "Ship It", "description": "Complete five virtual model releases.", "key": "model_releases", "target": 5, "unit": ""}
]
var _elapsed: float = 0.0


func _ready() -> void:
	# Migrate existing progress without a burst of old notifications.
	_check_unlocks(false)
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= CHECK_INTERVAL:
		_elapsed = 0.0
		_check_unlocks(true)


func _exit_tree() -> void:
	# StatisticsManager is still alive and saves after this autoload exits.
	_check_unlocks(false)


func _check_unlocks(notify: bool) -> void:
	var titles := PackedStringArray()
	for definition in DEFINITIONS:
		var id: String = definition["id"]
		if is_unlocked(id):
			continue
		if get_progress(definition) >= float(definition["target"]):
			StatisticsManager.achievement_unlocks[id] = maxi(1, int(Time.get_unix_time_from_system()))
			titles.append(str(definition["title"]))
	if titles.is_empty():
		return
	StatisticsManager.save_progress()
	if notify and StatisticsManager.achievement_notifications:
		achievements_unlocked.emit(titles)


func get_progress(definition: Dictionary) -> float:
	match str(definition["key"]):
		"server_count":
			return float(DatacenterManager.count())
		"compute_level":
			return float(DatacenterManager.total_level())
		"max_server_level":
			var best: int = 0
			for record in StatisticsManager.server_records:
				best = maxi(best, int(record["level"]))
			return float(best)
	return maxf(0.0, float(StatisticsManager.values.get(definition["key"], 0)))


func is_unlocked(id: String) -> bool:
	return StatisticsManager.achievement_unlocks.has(id)


func unlocked_count() -> int:
	var count: int = 0
	for definition in DEFINITIONS:
		if is_unlocked(str(definition["id"])):
			count += 1
	return count


func set_notifications(enabled: bool) -> void:
	if StatisticsManager.achievement_notifications == enabled:
		return
	StatisticsManager.achievement_notifications = enabled
	StatisticsManager.save_progress()
	notifications_changed.emit(enabled)


func refresh_after_progress_change() -> void:
	_elapsed = 0.0
	_check_unlocks(false)
