extends Node
class_name SamStateMachine

signal state_changed(new_state: int)

enum State {
	IDLE,
	WALK,
	SLEEP,
	DRAGGED,
	THROWN,
	LANDED,
	EAT_RAM,
	ANGRY,
	WRITE_NOTE,
	RANDOM_EVENT,
	CHASE_CURSOR,
	RUN_AWAY,
	GRAB_CURSOR,
	FIND_FOLDER,
	WALK_TO_FOLDER,
	OPEN_FOLDER,
	INFRA_WALK,
	BUILD_SERVER,
	WINDOW_FIND,
	WINDOW_WALK,
	WINDOW_SIT,
	AGI_CELEBRATE
}

var current_state: State = State.IDLE

@onready var action_timer: Timer = $"../ActionTimer"

func set_state(new_state: State) -> void:
	if current_state == State.RANDOM_EVENT and new_state != State.RANDOM_EVENT:
		EventManager.cancel_event()
	if current_state in [State.INFRA_WALK, State.BUILD_SERVER] and new_state not in [State.INFRA_WALK, State.BUILD_SERVER]:
		DatacenterManager.cancel_project()
	action_timer.stop()
	current_state = new_state

	match current_state:
		State.IDLE:
			action_timer.start(randf_range(2.0, 5.0) / (1.0 if RamManager.real_mode else SettingsManager.activity_rate()))

		State.WALK, State.INFRA_WALK:
			pass

		State.BUILD_SERVER:
			action_timer.start(2.0)

		State.SLEEP:
			action_timer.start(randf_range(5.0, 10.0))
			
		State.DRAGGED:
			pass
		
		State.THROWN:
			pass

		State.LANDED:
			action_timer.start(2.0)
			
		State.EAT_RAM:
			action_timer.start(2.0)

		State.ANGRY:
			action_timer.start(3.0)

		State.WRITE_NOTE:
			action_timer.start(2.0)

		State.RANDOM_EVENT:
			action_timer.start(3.0)
		State.AGI_CELEBRATE:
			action_timer.start(4.0)

	state_changed.emit(current_state)

func choose_action() -> void:
	if randf() < minf(0.9, 0.6 * SettingsManager.activity_rate("desktop")) and DatacenterManager.begin_project():
		set_state(State.INFRA_WALK)
		return
	if EventManager.try_start_event():
		set_state(State.RANDOM_EVENT)
		return

	if RamManager.is_limit_reached() and SettingsManager.activity_rate("desktop") > 0.0 and DesktopManager.can_write_note():
		set_state(State.WRITE_NOTE)
		return

	var chance: float = randf()

	if chance < 0.1:
		set_state(State.SLEEP)
		return

	if RamManager.can_steal():
		var theft_rate: float = 1.0 if RamManager.real_mode else SettingsManager.activity_rate("ram")
		if chance < 0.1 + minf(0.90, EventManager.get_steal_chance() * theft_rate):
			set_state(State.EAT_RAM)
			return

	if SettingsManager.values["movement_enabled"]:
		set_state(State.WALK)
	else:
		set_state(State.IDLE)

func _on_action_timer_timeout() -> void:
	match current_state:
		State.IDLE:
			choose_action()
		State.SLEEP:
			set_state(State.IDLE)
		State.LANDED:
			set_state(State.IDLE)
		State.EAT_RAM:
			if RamManager.steal_ram() > 0:
				EventManager.on_successful_theft()
			set_state(State.IDLE)
		State.ANGRY:
			set_state(State.IDLE)
		State.WRITE_NOTE:
			DesktopManager.write_ram_note()
			set_state(State.IDLE)
		State.BUILD_SERVER:
			DatacenterManager.complete_project()
			set_state(State.IDLE)
		State.AGI_CELEBRATE:
			set_state(State.IDLE)
		State.RANDOM_EVENT:
			EventManager.complete_event()
			set_state(State.IDLE)
