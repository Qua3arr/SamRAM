extends Node

# Events are gameplay-only and never increase real memory allocations.
enum Event { NONE, FUNDING, GPU_SHORTAGE, AGI_NEARLY_READY, MODEL_RELEASE, SERVER_FAILURE, BREAKTHROUGH, REGULATION, HYPE_WAVE, COOLING_UPGRADE, POWER_OUTAGE, BENCHMARK_RECORD, AGI_COMPLETE }

const FIRST_DELAY_MIN: int = 12
const FIRST_DELAY_MAX: int = 20
const COOLDOWN_MIN: int = 30
const COOLDOWN_MAX: int = 60
const FUNDING_BONUS: float = 0.20
const FUNDING_THEFTS: int = 2

var current_event: Event = Event.NONE
var completed_events: int = 0
var bonus_thefts_left: int = 0
var _next_event_ms: int = 0
var _last_event: Event = Event.NONE
var _scheduled_rate: float = 1.0


func _ready() -> void:
	completed_events = int(StatisticsManager.values["events"])
	SettingsManager.settings_changed.connect(_on_settings_changed)
	RamManager.ram_changed.connect(_on_ram_changed)
	_schedule(FIRST_DELAY_MIN, FIRST_DELAY_MAX)


func _schedule(min_seconds: int, max_seconds: int) -> void:
	_scheduled_rate = SettingsManager.activity_rate("events")
	_next_event_ms = Time.get_ticks_msec() + roundi(float(randi_range(min_seconds, max_seconds) * 1000) / maxf(0.1, _scheduled_rate))


func _enabled() -> bool:
	return bool(SettingsManager.values["random_events_enabled"]) and SettingsManager.activity_rate("events") > 0.0


func try_start_event() -> bool:
	if not _enabled() or RamManager.real_mode or current_event != Event.NONE:
		return false
	if Time.get_ticks_msec() < _next_event_ms:
		return false

	if int(StatisticsManager.values["agi_complete_announced"]) == 0 and AgiManager.progress() >= 100.0:
		current_event = Event.AGI_COMPLETE
	elif int(StatisticsManager.values["agi_milestone_announced"]) == 0 and AgiManager.progress() >= 95.0 and AgiManager.progress() < 100.0:
		current_event = Event.AGI_NEARLY_READY
	else:
		var candidates: Array[Event] = [Event.GPU_SHORTAGE]
		if RamManager.can_steal() and bonus_thefts_left == 0:
			candidates.append(Event.FUNDING)
		candidates.append(Event.REGULATION)
		candidates.append(Event.HYPE_WAVE)
		if DatacenterManager.count() > 0 and StatisticsManager.auto_infrastructure and AgiManager.progress() < 100.0:
			candidates.append(Event.MODEL_RELEASE)
			candidates.append(Event.SERVER_FAILURE)
			candidates.append(Event.COOLING_UPGRADE)
			candidates.append(Event.POWER_OUTAGE)
			if DatacenterManager.total_level() >= 3:
				candidates.append(Event.BENCHMARK_RECORD)
			if AgiManager.progress() >= 5.0:
				candidates.append(Event.BREAKTHROUGH)
		if candidates.size() > 1:
			candidates.erase(_last_event)
		current_event = candidates[randi_range(0, candidates.size() - 1)]

	_schedule(COOLDOWN_MIN, COOLDOWN_MAX)
	return true


func get_message() -> String:
	match current_event:
		Event.FUNDING:
			return "We raised more money. Time to eat RAM!"
		Event.GPU_SHORTAGE:
			return "I could really use another GPU. Or twelve."
		Event.AGI_NEARLY_READY:
			return "AGI is almost here. Just one more upgrade!"
		Event.MODEL_RELEASE:
			return "New model released. It is definitely better!"
		Event.SERVER_FAILURE:
			return "Our virtual servers are overheating!"
		Event.BREAKTHROUGH:
			return "A breakthrough! We are so back."
		Event.REGULATION:
			return "The paperwork is slowing down AGI."
		Event.HYPE_WAVE:
			return "Everyone wants AI! We need more compute."
		Event.COOLING_UPGRADE:
			return "We found a better fan. Research can resume!"
		Event.POWER_OUTAGE:
			return "Someone unplugged the virtual datacenter."
		Event.BENCHMARK_RECORD:
			return "A new benchmark record! Definitely not cherry-picked."
		Event.AGI_COMPLETE:
			return "AGI achieved! Now we need AGI 2."
	return ""


func complete_event() -> void:
	if current_event == Event.NONE:
		return
	if not _enabled() or RamManager.real_mode:
		cancel_event()
		return

	match current_event:
		Event.FUNDING:
			bonus_thefts_left = maxi(bonus_thefts_left, FUNDING_THEFTS)
		Event.AGI_NEARLY_READY:
			StatisticsManager.values["agi_milestone_announced"] = 1
		Event.GPU_SHORTAGE:
			AgiManager.delay_research(15.0)
		Event.MODEL_RELEASE:
			AgiManager.bonus(0.5)
			StatisticsManager.increment("model_releases")
		Event.SERVER_FAILURE:
			AgiManager.delay_research(25.0)
			StatisticsManager.increment("server_incidents")
		Event.BREAKTHROUGH:
			AgiManager.bonus(1.5)
		Event.REGULATION:
			AgiManager.delay_research(12.0)
		Event.HYPE_WAVE:
			bonus_thefts_left = maxi(bonus_thefts_left, 3)

		Event.COOLING_UPGRADE:
			AgiManager.recover_research()
		Event.POWER_OUTAGE:
			AgiManager.delay_research(18.0)
			StatisticsManager.increment("server_incidents")
		Event.BENCHMARK_RECORD:
			AgiManager.bonus(0.75)
		Event.AGI_COMPLETE:
			StatisticsManager.values["agi_complete_announced"] = 1

	completed_events += 1
	StatisticsManager.increment("events")
	_last_event = current_event
	print("SamRAM event: ", Event.keys()[current_event])
	current_event = Event.NONE
	StatisticsManager.save_progress()


func cancel_event() -> void:
	current_event = Event.NONE


func get_steal_chance() -> float:
	var chance: float = RamManager.get_steal_chance()
	if _enabled() and not RamManager.real_mode and bonus_thefts_left > 0:
		chance += FUNDING_BONUS
	return clampf(chance, 0.0, 0.90)


func on_successful_theft() -> void:
	if not RamManager.real_mode and bonus_thefts_left > 0:
		bonus_thefts_left -= 1


func _on_settings_changed() -> void:
	if not is_equal_approx(_scheduled_rate, SettingsManager.activity_rate("events")):
		_schedule(FIRST_DELAY_MIN, FIRST_DELAY_MAX)
	if not _enabled():
		cancel_event()
		bonus_thefts_left = 0
		_schedule(FIRST_DELAY_MIN, FIRST_DELAY_MAX)


func _on_ram_changed(stolen_mb: int) -> void:
	if stolen_mb == 0:
		bonus_thefts_left = 0


func reset_transient_progress() -> void:
	current_event = Event.NONE
	_last_event = Event.NONE
	bonus_thefts_left = 0
	completed_events = int(StatisticsManager.values["events"])
	_schedule(FIRST_DELAY_MIN, FIRST_DELAY_MAX)
