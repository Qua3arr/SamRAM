extends Control
# Lightweight schematic animation, not telemetry of individual weights.
# Coordinates are local pixels, so nodes stay round at any window width.
var _active: bool = false
var _phase: float = 0.0
var _progress: float = 0.0
var _intensity: float = 0.5
var _last_frame: int = -1

func _ready() -> void:
	clip_contents = true
	resized.connect(queue_redraw)
	queue_redraw()

func set_training_state(active: bool, elapsed: float, progress: float, intensity: float) -> void:
	var frame: int = floori(elapsed * 20.0)
	if active == _active and frame == _last_frame and is_equal_approx(progress, _progress):
		return
	# Refresh the animation no more than 20 times per second.
	if active and _active and frame == _last_frame:
		return
	_active = active
	_last_frame = frame
	_phase = elapsed
	_progress = clampf(progress, 0.0, 1.0)
	_intensity = clampf(intensity, 0.0, 1.0)
	queue_redraw()

func _draw() -> void:
	if size.x < 80.0 or size.y < 80.0:
		return
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("0c1925")
	panel.border_color = Color("263c4b")
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(9)
	draw_style_box(panel, Rect2(Vector2.ZERO, size))
	var center: float = size.y * 0.5
	var span: float = minf(size.x - 56.0, 500.0)
	var left: float = (size.x - span) * 0.5
	var inputs: Array[Vector2] = [Vector2(left + span * 0.12, center - 34.0), Vector2(left + span * 0.12, center + 34.0)]
	var output := Vector2(left + span * 0.88, center)
	var hidden: Array[Vector2] = []
	var spacing: float = minf(10.0, (size.y - 36.0) / 15.0)
	for i in range(16):
		hidden.append(Vector2(left + span * 0.50, center + (float(i) - 7.5) * spacing))
	# Subtle column guides and distinct input/output hubs.
	for x in [inputs[0].x, hidden[0].x, output.x]:
		draw_line(Vector2(x, 12.0), Vector2(x, size.y - 12.0), Color(0.18, 0.34, 0.41, 0.18), 1.0)
	for i in range(hidden.size()):
		for j in range(inputs.size()):
			_draw_connection(inputs[j], hidden[i], i * 2 + j, false)
		_draw_connection(hidden[i], output, i, true)
	for i in range(hidden.size()):
		var strength: float = 0.0 if not _active else 0.5 + 0.5 * sin(_phase * 3.0 - float(i) * 0.51)
		_draw_node(hidden[i], 3.0, strength)
	for point in inputs:
		_draw_node(point, 8.0, 0.65 if _active else 0.0)
	_draw_node(output, 9.0, 0.8 if _active else 0.0)
	# Session progress, not model accuracy.
	var rail := Rect2(Vector2(12.0, size.y - 5.0), Vector2(size.x - 24.0, 2.0))
	draw_rect(rail, Color("233a49"))
	if _progress > 0.0:
		draw_rect(Rect2(rail.position, Vector2(rail.size.x * _progress, rail.size.y)), Color("4cbfae"))

func _draw_connection(a: Vector2, b: Vector2, index: int, output_side: bool) -> void:
	var base := Color(0.22, 0.47, 0.58, 0.26)
	if output_side:
		base = Color(0.20, 0.64, 0.58, 0.30)
	draw_line(a, b, base, 1.0, true)
	if not _active or index % 4 != 0:
		return
	var t: float = fposmod(_phase * (0.32 + _intensity * 0.48) + float(index) * 0.071 - (0.35 if output_side else 0.0), 1.0)
	var point: Vector2 = a.lerp(b, t)
	var tail: Vector2 = a.lerp(b, maxf(0.0, t - 0.09))
	draw_line(tail, point, Color(0.33, 0.91, 0.80, 0.55), 1.8, true)
	draw_circle(point, 2.8, Color(0.25, 0.91, 0.83, 0.22), true, -1.0, true)
	draw_circle(point, 1.5, Color("a0f8e6"), true, -1.0, true)

func _draw_node(point: Vector2, radius: float, strength: float) -> void:
	var tint: Color = Color("42748c").lerp(Color("79edce"), strength)
	draw_circle(point, radius + 3.0, Color(tint.r, tint.g, tint.b, 0.08 + strength * 0.10), true, -1.0, true)
	draw_circle(point, radius, Color("142b38"), true, -1.0, true)
	draw_arc(point, radius, 0.0, TAU, 24, tint, 1.2, true)
	draw_circle(point, radius * 0.45, tint, true, -1.0, true)
