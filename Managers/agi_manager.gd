extends Node

signal milestone_reached(percent: int)

# No compute jobs or network requests: AGI is a fictional progression meter.
var _elapsed: float = 0.0
var _penalty_seconds: float = 0.0

func progress() -> float:
	return float(StatisticsManager.values["agi_progress"])

func research_cost() -> int:
	return 64 + 32 * floori(progress() / 7.0)

func interval() -> float:
	return maxf(8.0, 27.0 - 1.5 * DatacenterManager.total_level())

func tick(delta: float) -> void:
	if RamManager.real_mode or not StatisticsManager.auto_infrastructure:
		return
	if _penalty_seconds > 0.0:
		_penalty_seconds = maxf(0.0, _penalty_seconds - delta)
		return
	if DatacenterManager.count() == 0 or progress() >= 100.0 or not DatacenterManager.pending.is_empty():
		return
	# Prioritize construction while infrastructure can still be improved.
	var upgrade_id: int = DatacenterManager.next_upgrade_id(true)
	var reserve: int = 0
	if DatacenterManager.count() < DatacenterManager.MAX_SERVERS:
		reserve = 256
	elif upgrade_id >= 0:
		reserve = DatacenterManager.upgrade_cost(upgrade_id)
	var cost: int = research_cost()
	_elapsed = minf(interval(), _elapsed + delta)
	if _elapsed < interval() or RamManager.stolen_ram < cost + reserve:
		return
	if RamManager.spend_virtual_ram(cost):
		_elapsed = 0.0
		StatisticsManager.values["research_spent_mb"] += cost
		print("Virtual RAM spent: ", cost, " MB (AGI research) | Balance: ", RamManager.stolen_ram, " MB")
		_add_progress(1.0)

func bonus(amount: float) -> void:
	if not RamManager.real_mode and StatisticsManager.auto_infrastructure and DatacenterManager.count() > 0:
		_add_progress(amount)

func _add_progress(amount: float) -> void:
	var before: float = progress()
	StatisticsManager.values["agi_progress"] = clampf(before + amount, 0.0, 100.0)
	for threshold in [25, 50, 75, 100]:
		if before < threshold and progress() >= threshold:
			milestone_reached.emit(threshold)
	StatisticsManager.save_progress()

func delay_research(seconds: float) -> void:
	_penalty_seconds = maxf(_penalty_seconds, seconds)

func recover_research() -> void:
	_penalty_seconds = 0.0

func status() -> String:
	if RamManager.real_mode:
		return LocaleManager.text("Unavailable in real RAM demo")
	if progress() >= 100.0:
		return LocaleManager.text("AGI complete (fictional)")
	if not StatisticsManager.auto_infrastructure:
		return LocaleManager.text("Automatic research paused")
	if _penalty_seconds > 0.0:
		return LocaleManager.text("Research delayed: %d s") % ceili(_penalty_seconds)
	if DatacenterManager.count() == 0:
		return LocaleManager.text("Build the first server to start research")
	return LocaleManager.text("Next 1%%: %d MB / every %.0f s (with sufficient RAM)") % [research_cost(), interval()]

func reset_transient_progress() -> void:
	_elapsed = 0.0
	_penalty_seconds = 0.0
