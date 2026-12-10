extends RefCounted

# Portable, data-only backup. Never deserialize Objects or import settings,
# paths, session permissions, actual memory allocations or executable content.
const FORMAT: String = "SamRAM-progress"
const VERSION: int = 1
const MAX_BYTES: int = 131072
const MAX_COUNTER: float = 9000000000000.0

static func make_backup() -> Dictionary:
	var snapshot: Dictionary = StatisticsManager.progress_snapshot()
	var servers: Array = []
	for record in snapshot["servers"]:
		var point: Vector2i = record["position"]
		servers.append({"id": record["id"], "level": record["level"], "position": [point.x, point.y]})
	return {"format": FORMAT, "version": VERSION, "progress": snapshot["values"], "servers": servers, "achievements": snapshot["unlocks"]}

static func write_backup(path: String) -> Error:
	# Require the dedicated suffix; never overwrite settings.cfg or progress.cfg.
	if not path.to_lower().ends_with(".samram.json"):
		return ERR_INVALID_PARAMETER
	var temporary: String = path + "." + str(Time.get_ticks_usec()) + ".tmp"
	if FileAccess.file_exists(temporary):
		return ERR_ALREADY_EXISTS
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(make_backup(), "\t", true, true) + "\n")
	file.flush()
	var error: Error = file.get_error()
	file.close()
	if error == OK:
		error = DirAccess.rename_absolute(temporary, path)
	if error != OK:
		DirAccess.remove_absolute(temporary)
	return error

static func read_backup(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	if file.get_length() <= 0 or file.get_length() > MAX_BYTES:
		file.close()
		return {}
	var bytes: PackedByteArray = file.get_buffer(MAX_BYTES + 1)
	file.close()
	if bytes.size() > MAX_BYTES:
		return {}
	var content: String = bytes.get_string_from_utf8()
	var json := JSON.new()
	if json.parse(content) != OK:
		return {}
	return validate_backup(json.data)

static func _number(value: Variant, lower: float, upper: float, whole: bool = false) -> bool:
	if typeof(value) not in [TYPE_INT, TYPE_FLOAT]:
		return false
	var n: float = float(value)
	return is_finite(n) and n >= lower and n <= upper and (not whole or n == floor(n))

static func validate_backup(raw: Variant) -> Dictionary:
	if not raw is Dictionary or raw.get("format") != FORMAT or not _number(raw.get("version"), VERSION, VERSION, true):
		return {}
	var source: Variant = raw.get("progress")
	var servers: Variant = raw.get("servers")
	var unlocks: Variant = raw.get("achievements")
	if not source is Dictionary or not servers is Array or not unlocks is Dictionary or servers.size() > DatacenterManager.MAX_SERVERS:
		return {}
	for core_key in ["virtual_current_mb", "virtual_peak_mb", "agi_progress"]:
		if not source.has(core_key):
			return {}
	var clean: Dictionary = {}
	for key in StatisticsManager.DEFAULTS:
		var value: Variant = source.get(key, StatisticsManager.DEFAULTS[key])
		var whole: bool = typeof(StatisticsManager.DEFAULTS[key]) == TYPE_INT
		var upper: float = MAX_COUNTER
		match key:
			"agi_progress", "greed":
				upper = 100.0
			"virtual_current_mb", "virtual_peak_mb":
				upper = float(RamManager.MAX_RAM_MB)
			"agi_milestone_announced", "agi_complete_announced":
				upper = 1.0
		if not _number(value, 0.0, upper, whole):
			return {}
		if whole:
			clean[key] = int(value)
		else:
			clean[key] = float(value)
	if int(clean["virtual_current_mb"]) > int(clean["virtual_peak_mb"]):
		return {}
	var records: Array[Dictionary] = []
	var ids: Array[int] = []
	for record in servers:
		if not record is Dictionary:
			return {}
		var id: Variant = record.get("id")
		var level: Variant = record.get("level")
		var position: Variant = record.get("position")
		if not _number(id, 1, DatacenterManager.MAX_SERVERS, true) or not _number(level, 1, 3, true) or int(id) in ids:
			return {}
		if not position is Array or position.size() != 2 or not _number(position[0], -1000000, 1000000, true) or not _number(position[1], -1000000, 1000000, true):
			return {}
		ids.append(int(id))
		records.append({"id": int(id), "level": int(level), "position": Vector2i(int(position[0]), int(position[1]))})
	var known: Dictionary = {}
	for definition in AchievementManager.DEFINITIONS:
		known[definition["id"]] = true
	var clean_unlocks: Dictionary = {}
	for id in unlocks:
		if not known.has(id) or not _number(unlocks[id], 1, MAX_COUNTER, true):
			return {}
		clean_unlocks[id] = int(unlocks[id])
	return {"values": clean, "servers": records, "unlocks": clean_unlocks}
