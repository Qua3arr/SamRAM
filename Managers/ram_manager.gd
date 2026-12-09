extends Node

signal ram_changed(stolen_mb: int)
signal greed_changed(new_greed: int)
signal real_mode_stopped(reason: String)

const MAX_RAM_MB: int = 4096
const BASE_STEAL_MB: int = 128
const MAX_GREED: int = 100

# Small, opt-in allocation demo; not a system stress test.
const MAX_REAL_RAM_MB: int = 128
const REAL_STEP_MB: int = 16
const BYTES_PER_MB: int = 1024 * 1024
const MIN_FREE_MB: int = 2048
const REAL_SESSION_SECONDS: float = 300.0

var stolen_ram: int = 0
var total_stolen_ram: int = 0
var greed: int = 0
var confiscations: int = 0

var real_mode: bool = false
var real_limit_mb: int = 64
var last_stop_reason: String = ""
var _blocks: Array[PackedByteArray] = []
var _check_elapsed: float = 0.0
var _session_elapsed: float = 0.0


func _ready() -> void:
	# Restore simulated progress only. Real allocations always start empty.
	stolen_ram = int(StatisticsManager.values["virtual_current_mb"])
	greed = int(StatisticsManager.values["greed"])
	total_stolen_ram = int(StatisticsManager.values["virtual_total_mb"]) + int(StatisticsManager.values["real_total_mb"])
	confiscations = int(StatisticsManager.values["confiscations"])
	set_process(false)


func get_limit_mb() -> int:
	return real_limit_mb if real_mode else MAX_RAM_MB


func can_steal() -> bool:
	return stolen_ram < get_limit_mb()


func get_steal_amount() -> int:
	if real_mode:
		return REAL_STEP_MB
	return BASE_STEAL_MB + floori(greed / 25.0) * 64


func get_steal_chance() -> float:
	return 0.25 + float(greed) / 100.0 * 0.30


func _has_memory_headroom(additional_mb: int = 0) -> bool:
	var memory: Dictionary = OS.get_memory_info()
	var free_bytes: int = int(memory.get("free", -1))
	var physical_bytes: int = int(memory.get("physical", -1))
	if free_bytes < 0 or physical_bytes <= 0:
		return false
	var reserve_bytes: int = maxi(MIN_FREE_MB * BYTES_PER_MB, ceili(float(physical_bytes) * 0.20))
	var required_bytes: int = reserve_bytes + additional_mb * BYTES_PER_MB
	return free_bytes >= required_bytes


# Real mode is intentionally not persisted or restored on startup.
func configure_mode(enabled: bool, requested_limit_mb: int) -> bool:
	var limit: int = clampi(requested_limit_mb, 32, MAX_REAL_RAM_MB)
	if limit not in [32, 64, 128]:
		limit = 64

	if enabled and not _has_memory_headroom(REAL_STEP_MB):
		_stop_real_mode("Real mode unavailable: not enough free memory or memory info unavailable.")
		return false

	if real_mode == enabled and real_limit_mb == limit:
		if not enabled:
			last_stop_reason = ""
		return true

	# Changing mode or an active real limit starts a fresh allocation counter.
	if real_mode != enabled or real_mode:
		_clear_current_ram()

	real_limit_mb = limit
	real_mode = enabled
	last_stop_reason = ""
	_check_elapsed = 0.0
	_session_elapsed = 0.0
	set_process(real_mode)
	return true


func steal_ram() -> int:
	var amount: int = mini(get_steal_amount(), get_limit_mb() - stolen_ram)
	if amount <= 0:
		return 0

	if real_mode:
		if not _has_memory_headroom(amount):
			_stop_real_mode("Real mode stopped: low free memory.")
			return 0

		var block := PackedByteArray()
		if block.resize(amount * BYTES_PER_MB) != OK:
			_stop_real_mode("Real mode stopped: allocation failed.")
			return 0
		block.fill(1)
		_blocks.append(block)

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
	_blocks.clear()
	if not real_mode:
		StatisticsManager.clear_virtual_ram()
	stolen_ram = 0
	ram_changed.emit(stolen_ram)


func _stop_real_mode(reason: String) -> void:
	if real_mode:
		_clear_current_ram()
	real_mode = false
	last_stop_reason = reason
	_check_elapsed = 0.0
	_session_elapsed = 0.0
	set_process(false)
	real_mode_stopped.emit(reason)
	print(reason)


func _process(delta: float) -> void:
	# Independent of the pet's action timer, including when behavior is paused.
	_session_elapsed += delta
	_check_elapsed += delta
	if _session_elapsed >= REAL_SESSION_SECONDS:
		_stop_real_mode("Real mode stopped: 5-minute demo ended.")
		return
	if _check_elapsed >= 1.0:
		_check_elapsed = 0.0
		if not _has_memory_headroom():
			_stop_real_mode("Real mode stopped: low free memory.")


func _exit_tree() -> void:
	_blocks.clear()


# A successful progress replacement never restores real allocations.
func restore_virtual_progress() -> void:
	_blocks.clear()
	var was_real: bool = real_mode
	real_mode = false
	last_stop_reason = ""
	_check_elapsed = 0.0
	_session_elapsed = 0.0
	set_process(false)
	stolen_ram = int(StatisticsManager.values["virtual_current_mb"])
	greed = int(StatisticsManager.values["greed"])
	total_stolen_ram = int(StatisticsManager.values["virtual_total_mb"]) + int(StatisticsManager.values["real_total_mb"])
	confiscations = int(StatisticsManager.values["confiscations"])
	if was_real:
		real_mode_stopped.emit("Real mode stopped: progress replaced.")
	ram_changed.emit(stolen_ram)
	greed_changed.emit(greed)
