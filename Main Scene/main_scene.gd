extends Node2D

@export var speed: float = 120.0
@export var min_walk_distance: float = 100.0
@export var max_walk_distance: float = 500.0

var target: Vector2
var current_position: Vector2
var is_moving: bool = false

@onready var sam: Sam = $Sam

var is_dragging: bool = false
var drag_offset: Vector2i = Vector2i.ZERO

func _ready() -> void:
	var window = get_window()

	window.transparent_bg = true
	window.borderless = true
	window.always_on_top = true
	window.unresizable = true

	sam.position = get_viewport_rect().size / 2.0
	
	setup_mouse_passthrough()

	current_position = Vector2(window.position)
	target = current_position


func _process(delta: float) -> void:
	if is_dragging:
		if not (DisplayServer.mouse_get_button_state()& MOUSE_BUTTON_MASK_LEFT):
			finish_drag()
			return

		get_window().position = (DisplayServer.mouse_get_position()- drag_offset)
		current_position = Vector2(get_window().position)
		return

	if not is_moving:
		return

	current_position = current_position.move_toward(target, speed * delta)

	get_window().position = Vector2i(current_position)

	if current_position.distance_to(target) < 1.0:
		is_moving = false
		sam.finish_walk()


func _on_sam_walk_requested() -> void:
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


func setup_mouse_passthrough() -> void:
	var center = sam.position
	var half_size = Vector2(64, 64)

	get_window().mouse_passthrough = false

	get_window().mouse_passthrough_polygon = PackedVector2Array([
		center + Vector2(-half_size.x, -half_size.y),
		center + Vector2(half_size.x, -half_size.y),
		center + Vector2(half_size.x, half_size.y),
		center + Vector2(-half_size.x, half_size.y)
	])


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				start_drag()
			elif is_dragging:
				finish_drag()


func start_drag() -> void:
	if is_dragging:
		return
	is_dragging = true
	is_moving = false
	drag_offset = (DisplayServer.mouse_get_position() - get_window().position)
	
	sam.start_drag()


func finish_drag() -> void:
	is_dragging = false
	current_position = Vector2(get_window().position)
	target = current_position
	
	sam.finish_drag()
