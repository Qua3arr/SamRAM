extends Node2D

@export var speed: float = 120.0
@export var min_walk_distance: float = 100.0
@export var max_walk_distance: float = 500.0

var target: Vector2
var current_position: Vector2
var is_moving: bool = false

@onready var sam: Sam = $Sam


func _ready() -> void:
	var window = get_window()

	window.transparent_bg = true
	window.borderless = true
	window.always_on_top = true
	window.unresizable = true

	sam.position = get_viewport_rect().size / 2.0

	current_position = Vector2(window.position)
	target = current_position

	sam.walk_requested.connect(choose_target)


func _process(delta: float) -> void:
	if not is_moving:
		return

	current_position = current_position.move_toward(
		target, speed * delta
	)

	get_window().position = Vector2i(current_position)

	if current_position.distance_to(target) < 1.0:
		is_moving = false
		sam.finish_walk()


func choose_target() -> void:
	var window = get_window()

	var screen = DisplayServer.screen_get_usable_rect(
		window.current_screen
	)

	current_position = Vector2(window.position)

	var direction = Vector2.RIGHT.rotated(
		randf_range(0.0, TAU)
	)

	var distance = randf_range(
		min_walk_distance,
		max_walk_distance
	)

	target = current_position + direction * distance

	target.x = clampf(
		target.x,
		screen.position.x,
		maxi(screen.position.x, screen.end.x - window.size.x)
	)

	target.y = clampf(
		target.y,
		screen.position.y,
		maxi(screen.position.y, screen.end.y - window.size.y)
	)

	sam.set_direction(target.x - current_position.x)

	is_moving = true
