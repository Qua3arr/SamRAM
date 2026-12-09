extends Window
class_name SamAchievementToast

var _pending := PackedStringArray()
var _current_titles := PackedStringArray()

func _ready() -> void:
	LocaleManager.language_changed.connect(_refresh_locale)

func _refresh_locale() -> void:
	if not _current_titles.is_empty():
		%Reward.text = LocaleManager.text(_current_titles[0]) if _current_titles.size() == 1 else LocaleManager.text("%d achievements unlocked!") % _current_titles.size()


func show_unlocks(titles: PackedStringArray) -> void:
	if not StatisticsManager.achievement_notifications:
		return
	_pending.append_array(titles)
	if not visible:
		_show_next()


func _show_next() -> void:
	if _pending.is_empty() or not StatisticsManager.achievement_notifications:
		hide()
		return
	# Combine simultaneous unlocks into one notification.
	_current_titles = _pending.duplicate()
	_refresh_locale()
	_pending.clear()
	var screen: Rect2i = DisplayServer.screen_get_usable_rect(get_tree().root.current_screen)
	position = Vector2i(maxi(screen.position.x, screen.end.x - size.x - 16), screen.position.y + 16)
	show()
	$ToastTimer.start()


func _on_toast_timer_timeout() -> void:
	hide()
	_show_next()


func set_notifications(enabled: bool) -> void:
	if not enabled:
		_pending.clear()
		$ToastTimer.stop()
		hide()
