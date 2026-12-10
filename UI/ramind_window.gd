extends Window
class_name SamRAMindWindow

signal back_requested
signal training_completed(real: bool)

const TRAINING_SECONDS: float = 20.0
var _gpu = preload("res://Managers/gpu_training_demo.gd").new()
var _gpu_running: bool = false
var _gpu_stopping: bool = false
var _started_ms: int = -1
var _last_refresh_ms: int = -1
var _last_controls_ms: int = -1
var _metrics: Dictionary = {}
var _message: String = "Ready for training"
var _last_real: bool = false
var _last_stress: bool = false
var _intensity_dirty: bool = false

@onready var intensity: HSlider = %TrainingIntensity
@onready var visual: Control = %TrainingVisual
@onready var progress: ProgressBar = %TrainingProgress

func _ready() -> void:
	intensity.set_value_no_signal(float(SettingsManager.values.get("training_intensity", 50)))
	LocaleManager.language_changed.connect(_refresh_locale)
	visibility_changed.connect(_on_visibility_changed)
	focus_exited.connect(stop_training)
	close_requested.connect(hide)
	%Back.pressed.connect(func(): back_requested.emit())
	%Close.pressed.connect(hide)
	%TrainingStart.pressed.connect(_start_training)
	%TrainingStop.pressed.connect(stop_training)
	intensity.value_changed.connect(_on_intensity_changed)
	intensity.drag_ended.connect(_on_intensity_drag_ended)
	_refresh_locale()
	_on_intensity_changed(intensity.value)
	set_process(false)

func open_lab() -> void:
	if not is_busy() and not _intensity_dirty:
		intensity.set_value_no_signal(float(SettingsManager.values.get("training_intensity", 50)))
		_on_intensity_changed(intensity.value)
	if not is_busy() and (_last_real != SettingsManager.real_gpu_training_enabled or (_last_real and _last_stress != _training_mode_is_stress())):
		_last_real = SettingsManager.real_gpu_training_enabled
		_last_stress = _training_mode_is_stress()
		%TrainingChart.clear_history()
		_metrics.clear()
		_message = "Ready for training"
		progress.value = 0.0
		visual.call("set_training_state", false, 0.0, 0.0, intensity.value / 100.0)
	_refresh_locale()
	popup_centered()
	set_process(true)
	_refresh_controls()

func sync_saved_intensity() -> void:
	if not is_busy():
		intensity.set_value_no_signal(float(SettingsManager.values.get("training_intensity", 50)))
		_on_intensity_changed(intensity.value)

func is_busy() -> bool:
	return _started_ms >= 0 or _gpu_running

func _allowed() -> bool:
	return visible and mode != Window.MODE_MINIMIZED and bool(get_parent().call("can_start_ramind"))

func _refresh_locale() -> void:
	title = LocaleManager.text("RAMind Lab")
	_refresh_display()
	_refresh_controls()

func _on_intensity_drag_ended(_changed: bool) -> void:
	_save_intensity()

func _save_intensity() -> void:
	if _intensity_dirty:
		if SettingsManager.save_settings({"training_intensity": roundi(intensity.value)}) == OK:
			_intensity_dirty = false

func _on_intensity_changed(value: float) -> void:
	_intensity_dirty = roundi(value) != int(SettingsManager.values.get("training_intensity", 50))
	%TrainingIntensityValue.text = "%d%%" % roundi(value)
	_refresh_controls()

func _refresh_controls() -> void:
	_last_controls_ms = Time.get_ticks_msec()
	var real: bool = SettingsManager.real_gpu_training_enabled
	var mode_text: String = LocaleManager.text("Real GPU training" if real else "Virtual training")
	if real:
		mode_text += " · " + LocaleManager.text(_training_mode_name())
	if %ModeLabel.text != mode_text:
		%ModeLabel.text = mode_text
		%ModeLabel.add_theme_color_override("font_color", Color("69ddc6") if real else Color("adc0d0"))
	%TrainingStart.disabled = is_busy() or not _allowed() or intensity.value <= 0.0
	%TrainingStop.disabled = not is_busy() or _gpu_stopping
	intensity.editable = not is_busy()
	%BlockedNotice.visible = not _allowed() and visible

func _refresh_display() -> void:
	%TrainingStatus.text = LocaleManager.text(_message)
	var loss: float = float(_metrics.get("loss", -1.0))
	var accuracy: float = float(_metrics.get("accuracy", -1.0))
	var valid: bool = loss >= 0.0 and accuracy >= 0.0
	%EpochValue.text = str(int(_metrics.get("batches", 0))) if valid else "—"
	%LossValue.text = "%.4f" % loss if valid else "—"
	%AccuracyValue.text = "%.1f%%" % (accuracy * 100.0) if valid else "—"
	%ModelsValue.text = str(int(_metrics.get("models", 0))) if valid else "—"
	var lines: PackedStringArray = PackedStringArray()
	if valid:
		lines.append(LocaleManager.text("Parallel models: %d | Total model steps: %d") % [int(_metrics.get("models", 1)), int(_metrics.get("model_steps", 0))])
		lines.append(LocaleManager.text("Epochs/batch: %d | Batch: %.2f ms") % [int(_metrics.get("epochs_per_batch", 1)), float(_metrics.get("batch_ms", 0.0))])
		lines.append(LocaleManager.text("Mean model steps/s: %.0f") % float(_metrics.get("steps_per_sec", 0.0)))
		if _metrics.has("batch_time_share"):
			lines.append(LocaleManager.text("Rest: %d ms | Batch wall time: %.1f%%") % [int(_metrics.get("pause_ms", 0)), float(_metrics.get("batch_time_share", 0.0))])
		if _metrics.has("profile_mode"):
			lines.append(LocaleManager.text("Training profile: %s") % LocaleManager.text(str(_metrics.get("profile_mode", ""))))
		if _metrics.has("kernel_mode"):
			lines.append(LocaleManager.text("Training kernel: %s") % LocaleManager.text(str(_metrics.get("kernel_mode", ""))))
		if _metrics.has("device_name"):
			lines.append(LocaleManager.text("GPU: %s") % str(_metrics.get("device_name", "")))
			lines.append(LocaleManager.text("Model limit: %d | Training buffers: %.1f MiB") % [int(_metrics.get("model_cap", 0)), float(_metrics.get("buffer_mib", 0.0))])
	elif _gpu_running and not _gpu_stopping:
		lines.append(LocaleManager.text("Preparing model..."))
	elif not _last_real and (_started_ms >= 0 or progress.value > 0.0):
		lines.append(LocaleManager.text("Virtual mode: no real model is trained."))
	else:
		lines.append(LocaleManager.text("GPU metrics appear during real training."))
	%Diagnostics.text = "\n".join(lines)

func _start_training() -> void:
	if not _allowed() or is_busy() or intensity.value <= 0.0:
		return
	_save_intensity()
	_metrics = {}
	%TrainingChart.clear_history()
	_last_real = SettingsManager.real_gpu_training_enabled
	_last_stress = _training_mode_is_stress()
	progress.value = 0.0
	if _last_real:
		if not _gpu.start(roundi(intensity.value), _training_mode_is_stress()):
			_message = "GPU test could not start."
			_refresh_display()
			return
		_gpu_running = true
	_started_ms = Time.get_ticks_msec()
	_last_refresh_ms = -1
	_message = "RAMind training on GPU..." if _last_real else "Virtual training in progress..."
	visual.call("set_training_state", true, 0.0, 0.0, intensity.value / 100.0)
	_refresh_display()
	_refresh_controls()
	set_process(true)

func stop_training() -> void:
	if not is_busy() or _gpu_stopping:
		return
	if _gpu_running:
		_gpu.cancel()
		_gpu_stopping = true
		_message = "Waiting for GPU to stop..."
	else:
		_message = "Virtual training stopped."
	_started_ms = -1
	visual.call("set_training_state", false, 0.0, progress.value / 100.0, intensity.value / 100.0)
	_refresh_display()
	_refresh_controls()
	set_process(visible or _gpu_running)

func _on_visibility_changed() -> void:
	if not visible:
		stop_training()
		_save_intensity()
	set_process(visible or _gpu_running)

func _process(_delta: float) -> void:
	if _gpu_running and _gpu.finished():
		_metrics = _gpu.collect()
		_gpu_running = false
		_gpu_stopping = false
		_started_ms = -1
		_message = str(_metrics.get("message", "GPU test could not start."))
		if bool(_metrics.get("ok", false)):
			progress.value = 100.0
			training_completed.emit(true)
		%TrainingChart.add_metrics(_metrics)
		visual.call("set_training_state", false, 0.0, progress.value / 100.0, intensity.value / 100.0)
		_refresh_display()
		_refresh_controls()
		set_process(visible)
		return
	if Time.get_ticks_msec() - _last_controls_ms >= 200:
		_refresh_controls()
	if _started_ms < 0:
		return
	if not _allowed():
		stop_training()
		return
	var now: int = Time.get_ticks_msec()
	var elapsed: float = float(now - _started_ms) / 1000.0
	var ratio: float = clampf(elapsed / TRAINING_SECONDS, 0.0, 1.0)
	progress.value = ratio * 100.0
	visual.call("set_training_state", true, elapsed, ratio, intensity.value / 100.0)
	if _gpu_running and now - _last_refresh_ms >= 200:
		_metrics = _gpu.metrics()
		%TrainingChart.add_metrics(_metrics)
		_last_refresh_ms = now
		_refresh_display()
	if elapsed >= TRAINING_SECONDS and not _gpu_running:
		_started_ms = -1
		_message = "Virtual training complete."
		training_completed.emit(false)
		visual.call("set_training_state", false, 0.0, 1.0, intensity.value / 100.0)
		_refresh_display()
		_refresh_controls()


func _training_mode_is_stress() -> bool:
	return int(SettingsManager.values.get("real_gpu_training_mode", 0)) == 1

func _training_mode_name() -> String:
	return "Stress mode" if _training_mode_is_stress() else "Normal mode"

func _exit_tree() -> void:
	_gpu.shutdown()
	# Avoid a settings_changed callback into a scene being torn down.
	if _intensity_dirty and is_instance_valid(intensity):
		SettingsManager.save_settings({"training_intensity": roundi(intensity.value)}, false)
