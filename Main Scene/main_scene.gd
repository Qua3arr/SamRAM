extends Node2D

@export var speed: float = 100.0

var target: Vector2
var current_position: Vector2

func _ready():
	get_window().transparent_bg = true

	current_position = Vector2(get_window().position)
	choose_target()

func _process(delta):
	current_position = current_position.move_toward(
		target, speed * delta
	)

	get_window().position = Vector2i(current_position)

	if current_position.distance_to(target) < 1.0:
		choose_target()

func choose_target():
	var screen = DisplayServer.screen_get_usable_rect(
		get_window().current_screen
	)
	var window_size = get_window().size

	target = Vector2(
		randf_range(
			screen.position.x,
			screen.end.x - window_size.x
		),
		randf_range(
			screen.position.y,
			screen.end.y - window_size.y
		)
	)
