extends Window
class_name SamSpeechBubble

var _source_message: String = ""

@export var speech_duration: float = 3.0
@export_range(0.0, 1.0, 0.05)
var walk_speech_chance: float = 0.2

@onready var label: Label = $PanelContainer/Label
@onready var speech_timer: Timer = $SpeechTimer

const WALK_PHRASES = [
	"I need more RAM.",
	"Your browser uses too much memory.",
	"Have you considered buying more RAM?",
	"I have a small AI project...",
	"Trust me, I need it.",
	"Where is your GPU?",
	"I call it a strategic memory investment.",
	"My business plan is mostly RAM.",
	"Your desktop is my headquarters now."
]

const POST_AGI_PHRASES = [
	"AGI is done. What's next?",
	"The servers are happy. So am I.",
	"We can finally take a coffee break.",
	"My next model will be even smaller. Probably."
]

const EAT_PHRASES = [
	"It's all for AGI!",
	"Just a little more RAM...",
	"Delicious!",
	"More computing power!",
	"Thanks for your contribution.",
	"Nom nom nom.",
	"Another byte closer to greatness.",
	"This is definitely research."
]

const ANGRY_PHRASES = [
	"GIVE IT BACK!",
	"That was MY RAM!",
	"You're slowing down AGI!",
	"How dare you!",
	"I'll remember this."
]

const FULL_PHRASES = [
	"We need more RAM!",
	"Buy more memory!",
	"This computer is too small.",
	"AGI requires more resources!"
]


func _ready() -> void:
	LocaleManager.language_changed.connect(_refresh_locale)
	# Child _ready runs before Sam initializes its @onready fields.
	hide()
	speech_timer.stop()
	set_process(false)


func _can_show_speech() -> bool:
	var main_window: Window = get_tree().root
	return (bool(SettingsManager.values["speech_enabled"])
		and (get_parent() as Node2D).is_visible_in_tree()
		and DisplayServer.window_get_mode(main_window.get_window_id()) != DisplayServer.WINDOW_MODE_MINIMIZED)


func say(message: String) -> void:
	if not _can_show_speech():
		return
	_source_message = message
	_refresh_locale()

	update_position()
	show()
	(get_parent() as Sam).set_talking(true)
	# A short original cartoon vocal cue, not speech synthesis.
	var state: int = (get_parent() as Sam).state_machine.current_state
	if state not in [SamStateMachine.State.ANGRY, SamStateMachine.State.EAT_RAM, SamStateMachine.State.SLEEP]:
		AudioManager.speech_cue()

	set_process(true)
	speech_timer.start(speech_duration)


func _process(_delta: float) -> void:
	if not _can_show_speech():
		_on_speech_timer_timeout()
		return
	update_position()


func update_position() -> void:
	var main_window: Window = get_tree().root
	var sam: Sam = get_parent() as Sam

	var center: Vector2i = (main_window.position + Vector2i(sam.position))
	var screen = ScreenManager.current_area(main_window, sam.get_body_bounds_in_window())
	var half_height: int = ceili(sam.get_input_half_size().y)
	var new_position = center - Vector2i(size.x / 2.0, half_height + size.y + 8)

	# Если сверху нет места, показываем снизу
	if new_position.y < screen.position.y:
		new_position.y = center.y + half_height + 8

	new_position.x = clampi(new_position.x, screen.position.x, maxi(screen.position.x, screen.end.x - size.x))
	new_position.y = clampi(new_position.y, screen.position.y,maxi(screen.position.y, screen.end.y - size.y))

	if position != new_position:
		position = new_position


func react_to_state(new_state: int) -> void:
	var rate: float = SettingsManager.activity_rate("speech")
	# Always clear the bubble for these states, independent of the rate.
	if new_state in [SamStateMachine.State.SLEEP, SamStateMachine.State.DRAGGED, SamStateMachine.State.THROWN]:
		_on_speech_timer_timeout()
		return
	if new_state != SamStateMachine.State.WALK and (rate <= 0.0 or (rate < 1.0 and randf() >= rate)):
		return
	match new_state:
		SamStateMachine.State.WALK:
			if not visible and randf() < minf(1.0, walk_speech_chance * rate):
				say_random()

		SamStateMachine.State.EAT_RAM:
			say(EAT_PHRASES.pick_random())

		SamStateMachine.State.ANGRY:
			say(ANGRY_PHRASES.pick_random())

		SamStateMachine.State.WRITE_NOTE:
			say("Time to write a letter...")

		SamStateMachine.State.RANDOM_EVENT:
			var message: String = EventManager.get_message()
			if not message.is_empty():
				say(message)

		SamStateMachine.State.CHASE_CURSOR:
			say("Come here, little cursor!")

		SamStateMachine.State.RUN_AWAY:
			say("You can't catch me!")

		SamStateMachine.State.GRAB_CURSOR:
			say("My cursor now!")

		SamStateMachine.State.INFRA_WALK:
			say("Time to upgrade my infrastructure." if DatacenterManager.is_upgrade_project() else "Time to build more compute!")

		SamStateMachine.State.BUILD_SERVER:
			say("Installing virtual hardware...")

		SamStateMachine.State.WALK_TO_FOLDER:
			say("What's in that folder?")

		SamStateMachine.State.OPEN_FOLDER:
			say("Maybe there's more RAM in here!")

		SamStateMachine.State.SLEEP, SamStateMachine.State.DRAGGED, SamStateMachine.State.THROWN:
			_on_speech_timer_timeout()


func say_auto(message: String) -> void:
	var rate: float = SettingsManager.activity_rate("speech")
	if rate >= 1.0 or (rate > 0.0 and randf() < rate):
		say(message)


func say_random() -> void:
	if AgiManager.progress() >= 100.0 and randf() < 0.55:
		say(POST_AGI_PHRASES.pick_random())
	elif not RamManager.can_steal():
		say(FULL_PHRASES.pick_random())
	else:
		say(WALK_PHRASES.pick_random())


func _on_speech_timer_timeout() -> void:
	hide()
	speech_timer.stop()
	set_process(false)
	if get_parent() is Sam:
		(get_parent() as Sam).set_talking(false)


func _refresh_locale() -> void:
	label.text = LocaleManager.text(_source_message)
