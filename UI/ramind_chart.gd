extends Control
# Each point is a validated observation of the first real model, not an estimate.
# Chart is retained after completion; no per-frame processing or fake virtual points.
const MAX_POINTS: int = 128
var _samples: Array[Vector3] = []
var _grid: Color = Color("263c4b")
var _muted: Color = Color("9cb2c4")

func _ready() -> void:
	clip_contents = true
	resized.connect(queue_redraw)
	LocaleManager.language_changed.connect(queue_redraw)
	queue_redraw()

func clear_history() -> void:
	_samples.clear()
	queue_redraw()

func add_metrics(data: Dictionary) -> void:
	var epoch: int = int(data.get("batches", 0))
	var loss: float = float(data.get("loss", -1.0))
	var accuracy: float = float(data.get("accuracy", -1.0))
	if epoch <= 0 or not is_finite(loss) or not is_finite(accuracy) or loss < 0.0 or accuracy < 0.0 or accuracy > 1.0:
		return
	if not _samples.is_empty() and epoch <= _samples[-1].x:
		return
	_samples.append(Vector3(float(epoch), loss, accuracy))
	if _samples.size() > MAX_POINTS:
		_samples.remove_at(0)
	queue_redraw()

func _draw() -> void:
	if size.x < 160.0 or size.y < 120.0:
		return
	var font: Font = get_theme_default_font()
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("0c1925")
	panel.border_color = _grid
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(8)
	draw_style_box(panel, Rect2(Vector2.ZERO, size))
	if _samples.is_empty():
		var empty_text: String = LocaleManager.text("Real training data will appear here.")
		var width: float = minf(size.x - 24.0, font.get_string_size(empty_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x)
		draw_string(font, Vector2(maxf(12.0, (size.x - width) / 2.0), size.y * 0.5), empty_text, HORIZONTAL_ALIGNMENT_LEFT, width, 13, _muted)
		return
	var half: float = (size.y - 20.0) / 2.0
	var loss_max: float = 1.0
	for sample in _samples:
		loss_max = maxf(loss_max, sample.y)
	_draw_series(Rect2(48.0, 25.0, size.x - 64.0, half - 43.0), 0, loss_max, Color("69ddc6"), LocaleManager.text("Loss"), font)
	_draw_series(Rect2(48.0, half + 32.0, size.x - 64.0, half - 43.0), 1, 1.0, Color("77a9f6"), LocaleManager.text("Training accuracy"), font)
	var axis_text: String = LocaleManager.text("Epoch")
	var axis_width: float = font.get_string_size(axis_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	draw_string(font, Vector2((size.x - axis_width) * 0.5, size.y - 5.0), axis_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, _muted)

func _draw_series(area: Rect2, series: int, maximum: float, tint: Color, heading: String, font: Font) -> void:
	draw_string(font, Vector2(area.position.x, area.position.y - 7.0), heading, HORIZONTAL_ALIGNMENT_LEFT, area.size.x, 13, tint)
	for i in range(3):
		var fraction: float = float(i) / 2.0
		var y: float = area.end.y - area.size.y * fraction
		draw_line(Vector2(area.position.x, y), Vector2(area.end.x, y), _grid, 1.0)
		var value: String = "%.0f%%" % (fraction * 100.0) if series == 1 else "%.2f" % (fraction * maximum)
		draw_string(font, Vector2(8.0, y + 4.0), value, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, _muted)
	var first_epoch: float = _samples[0].x
	var span: float = maxf(1.0, _samples[-1].x - first_epoch)
	var last_epoch: float = _samples[-1].x
	var ticks: Array[float] = [first_epoch]
	if last_epoch > first_epoch:
		if area.size.x >= 230.0 and last_epoch - first_epoch >= 2.0:
			ticks.append(floorf((first_epoch + last_epoch) * 0.5))
		ticks.append(last_epoch)
	for epoch in ticks:
		var x: float = area.position.x + area.size.x * (epoch - first_epoch) / span
		draw_line(Vector2(x, area.position.y), Vector2(x, area.end.y), _grid, 1.0)
		var tick: String = str(int(epoch))
		var w: float = font.get_string_size(tick, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		draw_string(font, Vector2(clampf(x - w * 0.5, area.position.x, area.end.x - w), area.end.y + 13.0), tick, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, _muted)
	var points := PackedVector2Array()
	for sample in _samples:
		var value: float = sample.y if series == 0 else sample.z
		points.append(Vector2(area.position.x + area.size.x * (sample.x - first_epoch) / span, area.end.y - area.size.y * clampf(value / maximum, 0.0, 1.0)))
	if points.size() > 1:
		draw_polyline(points, tint, 1.7, true)
	draw_circle(points[-1], 3.0, tint, true, -1.0, true)
