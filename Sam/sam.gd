extends Node2D
class_name Sam

signal walk_requested

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var state_machine: SamStateMachine = $StateMachine
@onready var speech_bubble: SamSpeechBubble = $SpeechBubble

func _ready() -> void:
	DesktopManager.note_written.connect(_on_note_written)
	state_machine.set_state(SamStateMachine.State.IDLE)


func play_animation(animation_name: StringName) -> void:
	if sprite.sprite_frames.has_animation(animation_name):
		sprite.play(animation_name)
	else:
		sprite.play("Idle")

func finish_walk() -> void:
	state_machine.set_state(SamStateMachine.State.IDLE)

func set_direction(direction: float) -> void:
	if direction != 0:
		sprite.flip_h = direction < 0


func _on_state_machine_state_changed(new_state: int) -> void:
	match new_state:
		SamStateMachine.State.IDLE:
			sprite.modulate = Color.WHITE
			play_animation("Idle")

		SamStateMachine.State.WALK:
			sprite.modulate = Color.LIGHT_GREEN
			play_animation("Walk")
			walk_requested.emit()

		SamStateMachine.State.SLEEP:
			sprite.modulate = Color.LIGHT_BLUE
			play_animation("Sleep")
		
		SamStateMachine.State.DRAGGED:
			sprite.modulate = Color.ORANGE
			play_animation("Dragged")
			
		SamStateMachine.State.THROWN:
			sprite.modulate = Color.RED
			play_animation("Thrown")

		SamStateMachine.State.LANDED:
			sprite.modulate = Color.GRAY
			play_animation("Landed")
		
		SamStateMachine.State.EAT_RAM:
			sprite.modulate = Color.MEDIUM_PURPLE
			play_animation("EatRAM")

		SamStateMachine.State.ANGRY:
			sprite.modulate = Color.DARK_RED
			play_animation("Angry")
			
		SamStateMachine.State.WRITE_NOTE:
			sprite.modulate = Color.GOLD
			play_animation("WriteNote")

		SamStateMachine.State.RANDOM_EVENT:
			sprite.modulate = Color.AQUAMARINE
			play_animation("RandomEvent")

		SamStateMachine.State.CHASE_CURSOR:
			sprite.modulate = Color.CYAN
			play_animation("ChaseCursor")

		SamStateMachine.State.RUN_AWAY:
			sprite.modulate = Color.YELLOW
			play_animation("RunAway")

		SamStateMachine.State.GRAB_CURSOR:
			sprite.modulate = Color.HOT_PINK
			play_animation("GrabCursor")

		SamStateMachine.State.FIND_FOLDER:
			sprite.modulate = Color.LIGHT_YELLOW
			play_animation("Idle")

		SamStateMachine.State.WALK_TO_FOLDER:
			sprite.modulate = Color.SANDY_BROWN
			play_animation("WalkToFolder" if sprite.sprite_frames.has_animation("WalkToFolder") else "Walk")

		SamStateMachine.State.OPEN_FOLDER:
			sprite.modulate = Color.GOLDENROD
			play_animation("OpenFolder")

	speech_bubble.react_to_state(new_state)


func start_drag() -> void:
	state_machine.set_state(SamStateMachine.State.DRAGGED)

func finish_drag() -> void:
	state_machine.set_state(SamStateMachine.State.IDLE)
	

func start_throw() -> void:
	state_machine.set_state(SamStateMachine.State.THROWN)

func finish_throw() -> void:
	state_machine.set_state(SamStateMachine.State.LANDED)


func _on_note_written(_path: String) -> void:
	speech_bubble.say("Check your desktop!")
