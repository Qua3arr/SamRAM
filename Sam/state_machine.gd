extends Node
class_name SamStateMachine

signal state_changed(new_state: int)

enum State {
	IDLE,
	WALK,
	SLEEP,
	DRAGGED,
	THROWN,
	LANDED
}

var current_state: State = State.IDLE

@onready var action_timer: Timer = $"../ActionTimer"

func set_state(new_state: State) -> void:
	action_timer.stop()
	current_state = new_state

	match current_state:
		State.IDLE:
			action_timer.start(randf_range(2.0, 5.0))

		State.WALK:
			pass

		State.SLEEP:
			action_timer.start(randf_range(5.0, 10.0))
			
		State.DRAGGED:
			pass
		
		State.THROWN:
			pass

		State.LANDED:
			action_timer.start(2.0)

	state_changed.emit(current_state)


func _on_action_timer_timeout() -> void:
	match current_state:
		State.IDLE:
			if randf() < 0.9:
				set_state(State.WALK)
			else:
				set_state(State.SLEEP)

		State.SLEEP:
			set_state(State.IDLE)
		
		State.LANDED:
			set_state(State.IDLE)
