extends Window
class_name SamAchievementToast

# One bounded queue for achievements and ordinary event notifications.
var _pending: Array[Dictionary] = []
var _current: Dictionary = {}

func _ready() -> void:
	LocaleManager.language_changed.connect(_refresh_locale)
	SettingsManager.settings_changed.connect(_on_settings_changed)

func _refresh_locale() -> void:
	if _current.is_empty():
		return
	var achievement: bool = bool(_current.get("achievement", false))
	%Heading.text = LocaleManager.text("ACHIEVEMENT UNLOCKED" if achievement else str(_current.get("heading", "SamRAM")))
	%Heading.add_theme_color_override("font_color", Color("f1cd7b") if achievement else Color("69ddc6"))
	%Icon.texture = preload("res://Assets/Icons/trophy.svg") if achievement else preload("res://Assets/Icons/ramind.svg")
	if achievement:
		var titles: PackedStringArray = _current.get("titles", PackedStringArray())
		%Reward.text = LocaleManager.text(titles[0]) if titles.size() == 1 else LocaleManager.text("%d achievements unlocked!") % titles.size()
	else:
		var message: String = LocaleManager.text(str(_current.get("message", "")))
		if int(_current.get("percent", -1)) >= 0:
			message = message % int(_current["percent"])
		%Reward.text = message

func show_unlocks(titles: PackedStringArray) -> void:
	if not StatisticsManager.achievement_notifications or titles.is_empty():
		return
	_enqueue({"achievement": true, "titles": titles.duplicate()})

func show_event(heading: String, message: String, percent: int = -1) -> void:
	if not bool(SettingsManager.values.get("event_notifications", true)):
		return
	_enqueue({"achievement": false, "heading": heading, "message": message, "percent": percent})

func _enqueue(entry: Dictionary) -> void:
	if DisplayServer.get_name() == "headless" or _pending.size() >= 8:
		return
	_pending.append(entry)
	if not visible:
		_show_next()

func _show_next() -> void:
	while not _pending.is_empty():
		_current = _pending.pop_front()
		if bool(_current.get("achievement", false)) and not StatisticsManager.achievement_notifications:
			continue
		if not bool(_current.get("achievement", false)) and not bool(SettingsManager.values.get("event_notifications", true)):
			continue
		_refresh_locale()
		var screen: Rect2i = DisplayServer.screen_get_usable_rect(get_tree().root.current_screen)
		position = Vector2i(maxi(screen.position.x, screen.end.x - size.x - 16), screen.position.y + 16)
		show()
		$ToastTimer.start()
		return
	_current.clear()
	hide()

func _on_toast_timer_timeout() -> void:
	hide()
	_show_next()

func clear_notifications() -> void:
	_pending.clear()
	_current.clear()
	$ToastTimer.stop()
	hide()

func set_notifications(enabled: bool) -> void:
	if enabled:
		return
	for i in range(_pending.size() - 1, -1, -1):
		if bool(_pending[i].get("achievement", false)):
			_pending.remove_at(i)
	if bool(_current.get("achievement", false)):
		$ToastTimer.stop()
		hide()
		_show_next()

func _on_settings_changed() -> void:
	if bool(SettingsManager.values.get("event_notifications", true)):
		return
	for i in range(_pending.size() - 1, -1, -1):
		if not bool(_pending[i].get("achievement", false)):
			_pending.remove_at(i)
	if not _current.is_empty() and not bool(_current.get("achievement", false)):
		$ToastTimer.stop()
		hide()
		_show_next()
