extends Window
class_name SamSpeechBubble

@export var speech_duration: float = 3.0
@export_range(0.0, 1.0, 0.05)
var walk_speech_chance: float = 0.2

@onready var panel: PanelContainer = $PanelContainer
@onready var label: Label = $PanelContainer/Label
@onready var speech_timer: Timer = $SpeechTimer

const WALK_PHRASES = [
	"I need more RAM.",
	"Your browser uses too much memory.",
	"Have you considered buying more RAM?",
	"I have a small AI project...",
	"Trust me, I need it.",
	"Where is your GPU?"
]

const EAT_PHRASES = [
	"It's all for AGI!",
	"Just a little more RAM...",
	"Delicious!",
	"More computing power!",
	"Thanks for your contribution.",
	"Nom nom nom."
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
	setup_window()
	setup_style()
	_on_speech_timer_timeout()


func setup_window() -> void:
	transient = false
	always_on_top = true
	borderless = true
	unresizable = true
	unfocusable = true
	mouse_passthrough = true
	transparent = true
	transparent_bg = true

	size = Vector2i(250, 76)


func setup_style() -> void:
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var style = StyleBoxFlat.new()

	style.bg_color = Color.WHITE
	style.border_color = Color("#252525")

	style.set_border_width_all(2)
	style.set_corner_radius_all(12)

	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 8
	style.content_margin_bottom = 8

	panel.add_theme_stylebox_override("panel", style)

	label.add_theme_color_override("font_color", Color("#252525"))

	label.add_theme_font_size_override("font_size", 16)

	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func say(message: String) -> void:
	if not SettingsManager.values["speech_enabled"]:
		return
	label.text = message

	update_position()
	show()

	set_process(true)
	speech_timer.start(speech_duration)


func _process(_delta: float) -> void:
	update_position()


func update_position() -> void:
	var main_window: Window = get_tree().root
	var sam: Node2D = get_parent() as Node2D

	var center: Vector2i = (main_window.position + Vector2i(sam.position))
	var screen = DisplayServer.screen_get_usable_rect(main_window.current_screen)
	var new_position = center - Vector2i(size.x / 2.0, 64 + size.y + 8)

	# Если сверху нет места, показываем снизу
	if new_position.y < screen.position.y:
		new_position.y = center.y + 72

	new_position.x = clampi(new_position.x, screen.position.x, maxi(screen.position.x, screen.end.x - size.x))
	new_position.y = clampi(new_position.y, screen.position.y,maxi(screen.position.y, screen.end.y - size.y))

	if position != new_position:
		position = new_position


func react_to_state(new_state: int) -> void:
	match new_state:
		SamStateMachine.State.WALK:
			if not visible and randf() < walk_speech_chance:
				say_random()

		SamStateMachine.State.EAT_RAM:
			say(EAT_PHRASES.pick_random())

		SamStateMachine.State.ANGRY:
			say(ANGRY_PHRASES.pick_random())

		SamStateMachine.State.SLEEP, SamStateMachine.State.DRAGGED, SamStateMachine.State.THROWN:
			_on_speech_timer_timeout()


func say_random() -> void:
	if not RamManager.can_steal():
		say(FULL_PHRASES.pick_random())
	else:
		say(WALK_PHRASES.pick_random())


func _on_speech_timer_timeout() -> void:
	hide()
	speech_timer.stop()
	set_process(false)
