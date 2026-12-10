extends Node

signal ram_changed(stolen_mb: int)
signal greed_changed(new_greed: int)
signal real_mode_stopped(reason: String)

const MAX_RAM_MB: int = 4096
const BASE_STEAL_MB: int = 128
const MAX_GREED: int = 100

# Opt-in, bounded allocation demonstration. Never exhaust system memory.
const NORMAL_REAL_RAM_MB: int = 1024
const MIN_REAL_RAM_MB: int = 1
# Physical capacity is detected at runtime; actual allocations retain a safety reserve.
const REAL_STEPS = [16, 32, 64, 128, 256, 512, 1024]
const REAL_TIMEOUTS = [60, 300, 600, 900, 1800, 3600, 0]
const ALLOCATION_CHUNK_MB: int = 16
const MIN_THEFT_INTERVAL_MS: int = 1000
const BYTES_PER_MB: int = 1024 * 1024
const MIN_FREE_MB: int = 2048
const DEFAULT_REAL_SESSION_SECONDS: int = 300

var stolen_ram: int = 0
var total_stolen_ram: int = 0
var greed: int = 0
var confiscations: int = 0

var real_mode: bool = false
var extreme_mode: bool = false
var real_limit_mb: int = 64
var _effective_limit_mb: int = 64
var real_step_mb: int = 32
var real_session_seconds: int = DEFAULT_REAL_SESSION_SECONDS
var _pending_mb: int = 0
var _pending_allocated_mb: int = 0
var last_stop_reason: String = ""
var _blocks: Array[PackedByteArray] = []
var _last_check_ms: int = 0
var _session_started_ms: int = 0
var _last_theft_ms: int = -MIN_THEFT_INTERVAL_MS


func _ready() -> void:
	# Restore simulated progress only. Real allocations always start empty.
	stolen_ram = int(StatisticsManager.values["virtual_current_mb"])
	greed = int(StatisticsManager.values["greed"])
	total_stolen_ram = int(StatisticsManager.values["virtual_total_mb"]) + int(StatisticsManager.values["real_total_mb"])
	confiscations = int(StatisticsManager.values["confiscations"])
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


func get_limit_mb() -> int:
	return _effective_limit_mb if real_mode else MAX_RAM_MB


func is_limit_reached() -> bool:
	return stolen_ram >= get_limit_mb() and _pending_mb == 0


func can_steal() -> bool:
	return stolen_ram < get_limit_mb() and (not real_mode or (_pending_mb == 0 and Time.get_ticks_msec() - _last_theft_ms >= MIN_THEFT_INTERVAL_MS))


func get_steal_amount() -> int:
	if real_mode:
		return real_step_mb
	return BASE_STEAL_MB + floori(greed / 25.0) * 64


func get_steal_chance() -> float:
	return 0.25 + float(greed) / 100.0 * 0.30


func get_physical_ram_mb() -> int:
	var physical_bytes: int = int(OS.get_memory_info().get("physical", -1))
	return floori(float(physical_bytes) / BYTES_PER_MB) if physical_bytes > 0 else 0


func normalize_requested_limit_mb(requested_mb: int) -> int:
	var physical_mb: int = get_physical_ram_mb()
	# Unknown capacity cannot enable real mode; keep a harmless setting fallback.
	return clampi(requested_mb, MIN_REAL_RAM_MB, physical_mb if physical_mb > 0 else 64)


func _memory_budget_mb(use_extreme: bool) -> int:
	var memory: Dictionary = OS.get_memory_info()
	var free_bytes: int = int(memory.get("free", -1))
	var physical_bytes: int = int(memory.get("physical", -1))
	if free_bytes < 0 or physical_bytes <= 0:
		return -1
	var reserve_fraction: float = 0.20 if use_extreme else 0.25
	var reserve_bytes: int = maxi(MIN_FREE_MB * BYTES_PER_MB, ceili(float(physical_bytes) * reserve_fraction))
	if free_bytes < reserve_bytes:
		return -1
	return floori(float(free_bytes - reserve_bytes) / BYTES_PER_MB)


func _has_memory_headroom(additional_mb: int = 0) -> bool:
	return _memory_budget_mb(extreme_mode) >= additional_mb


# Real mode is intentionally not persisted or restored on startup.
func configure_mode(enabled: bool, requested_limit_mb: int, requested_step_mb: int = 32, allow_extreme: bool = false, requested_seconds: int = DEFAULT_REAL_SESSION_SECONDS) -> bool:
	var limit: int = normalize_requested_limit_mb(requested_limit_mb)
	var step: int = requested_step_mb if requested_step_mb in REAL_STEPS else 32
	var duration: int = requested_seconds if requested_seconds in REAL_TIMEOUTS else DEFAULT_REAL_SESSION_SECONDS
	if not enabled:
		if real_mode:
			_stop_real_mode("Real RAM demo stopped.")
		real_limit_mb = limit
		real_step_mb = step
		return true
	if not SystemManager.instance_allowed:
		return false
	if not allow_extreme and (limit > NORMAL_REAL_RAM_MB or step > 64):
		last_stop_reason = "Confirm Extreme RAM for this session first."
		return false
	if real_mode and real_limit_mb == limit and real_step_mb == step and extreme_mode == allow_extreme:
		if real_session_seconds != duration:
			real_session_seconds = duration
			_session_started_ms = Time.get_ticks_msec()
		return true
	# Changing an active limit releases the old allocation before checking headroom.
	# The virtual balance stays in StatisticsManager and is restored on stop.
	if real_mode:
		_finish_pending_bite()
		_blocks.clear()
		stolen_ram = 0
	var budget: int = _memory_budget_mb(allow_extreme)
	if budget < mini(step, limit):
		_stop_real_mode("Real mode unavailable: not enough free memory or memory info unavailable.")
		return false
	real_limit_mb = limit
	real_step_mb = step
	real_session_seconds = duration
	real_mode = true
	_effective_limit_mb = mini(limit, budget)
	extreme_mode = allow_extreme
	stolen_ram = 0
	last_stop_reason = ""
	_session_started_ms = Time.get_ticks_msec()
	_last_check_ms = _session_started_ms
	_last_theft_ms = _session_started_ms - MIN_THEFT_INTERVAL_MS
	set_process(true)
	ram_changed.emit(stolen_ram)
	return true


func steal_ram() -> int:
	if not SystemManager.instance_allowed or not can_steal():
		return 0
	var amount: int = mini(get_steal_amount(), get_limit_mb() - stolen_ram)
	if amount <= 0:
		return 0

	if real_mode:
		if _session_expired(Time.get_ticks_msec()):
			_stop_real_mode("Real mode stopped: session time ended.")
			return 0
		if not _has_memory_headroom(amount):
			_stop_real_mode("Real mode stopped: low free memory.")
			return 0
		# Queue a logical bite, but commit small blocks across frames so the
		# UI and stop controls remain responsive even for a 1 GiB bite.
		_pending_mb = amount
		_pending_allocated_mb = 0
		return amount

	stolen_ram += amount
	total_stolen_ram += amount
	greed = mini(greed + 5, MAX_GREED)
	StatisticsManager.record_theft(amount, stolen_ram, real_mode, greed)

	ram_changed.emit(stolen_ram)
	greed_changed.emit(greed)

	print("Sam stole ", amount, " MB (", "real" if real_mode else "virtual", ")")
	print("Stolen RAM: ", stolen_ram, " MB")
	print("Greed: ", greed, "%")
	return amount


func _session_expired(now: int) -> bool:
	return real_session_seconds > 0 and now - _session_started_ms >= real_session_seconds * 1000


func _process_pending_bite() -> void:
	if _pending_mb <= 0:
		return
	var chunk: int = mini(_pending_mb, ALLOCATION_CHUNK_MB)
	if not _has_memory_headroom(chunk):
		_stop_real_mode("Real mode stopped: low free memory.")
		return
	var block := PackedByteArray()
	if block.resize(chunk * BYTES_PER_MB) != OK:
		_stop_real_mode("Real mode stopped: allocation failed.")
		return
	block.fill(1)
	_blocks.append(block)
	_pending_mb -= chunk
	_pending_allocated_mb += chunk
	stolen_ram += chunk
	if _pending_mb == 0:
		_finish_pending_bite()
	else:
		ram_changed.emit(stolen_ram)


func _finish_pending_bite() -> void:
	# Record only successfully allocated memory, once per bite (also on cancel).
	var amount: int = _pending_allocated_mb
	_pending_mb = 0
	_pending_allocated_mb = 0
	if amount <= 0:
		return
	_last_theft_ms = Time.get_ticks_msec()
	total_stolen_ram += amount
	greed = mini(greed + 5, MAX_GREED)
	StatisticsManager.record_theft(amount, stolen_ram, true, greed)
	ram_changed.emit(stolen_ram)
	greed_changed.emit(greed)
	print("Sam stole ", amount, " MB (real)")


# Purely simulated balance, never touches the real allocation blocks or theft totals.
func spend_virtual_ram(amount: int) -> bool:
	if not SystemManager.instance_allowed or real_mode or amount <= 0 or stolen_ram < amount:
		return false
	stolen_ram -= amount
	StatisticsManager.values["virtual_current_mb"] = stolen_ram
	ram_changed.emit(stolen_ram)
	return true


func confiscate_ram() -> void:
	if stolen_ram == 0:
		return
	confiscations += 1
	StatisticsManager.increment("confiscations")
	_clear_current_ram()
	print("RAM confiscated!")


func _clear_current_ram() -> void:
	_finish_pending_bite()
	_blocks.clear()
	if not real_mode:
		StatisticsManager.clear_virtual_ram()
	stolen_ram = 0
	ram_changed.emit(stolen_ram)


func _stop_real_mode(reason: String) -> void:
	_finish_pending_bite()
	_blocks.clear()
	real_mode = false
	extreme_mode = false
	stolen_ram = int(StatisticsManager.values["virtual_current_mb"])
	last_stop_reason = reason
	_last_check_ms = 0
	_session_started_ms = 0
	set_process(false)
	ram_changed.emit(stolen_ram)
	real_mode_stopped.emit(reason)
	print(reason)


func _process(_delta: float) -> void:
	# Wall-clock checks continue when the pet is paused or the FPS cap changes.
	var now: int = Time.get_ticks_msec()
	if _session_expired(now):
		_stop_real_mode("Real mode stopped: session time ended.")
		return
	if now - _last_check_ms >= 500:
		_last_check_ms = now
		var budget: int = _memory_budget_mb(extreme_mode)
		if budget < 0:
			_stop_real_mode("Real mode stopped: low free memory.")
			return
		_effective_limit_mb = mini(real_limit_mb, stolen_ram + budget)
	_process_pending_bite()


func _exit_tree() -> void:
	_blocks.clear()


# A successful progress replacement never restores real allocations.
func restore_virtual_progress() -> void:
	# Replacement statistics already belong to the imported save.
	_pending_mb = 0
	_pending_allocated_mb = 0
	_blocks.clear()
	var was_real: bool = real_mode
	real_mode = false
	extreme_mode = false
	last_stop_reason = ""
	_last_check_ms = 0
	_session_started_ms = 0
	set_process(false)
	stolen_ram = int(StatisticsManager.values["virtual_current_mb"])
	greed = int(StatisticsManager.values["greed"])
	total_stolen_ram = int(StatisticsManager.values["virtual_total_mb"]) + int(StatisticsManager.values["real_total_mb"])
	confiscations = int(StatisticsManager.values["confiscations"])
	if was_real:
		real_mode_stopped.emit("Real mode stopped: progress replaced.")
	ram_changed.emit(stolen_ram)
	greed_changed.emit(greed)
