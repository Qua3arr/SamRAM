extends Window
class_name SamAchievementsWindow

signal back_requested


func _ready() -> void:
	visibility_changed.connect(_sync_refresh_timer)
	_sync_refresh_timer()


func open_achievements() -> void:
	title = LocaleManager.text("SamRAM Achievements")
	refresh()
	popup_centered()


func refresh() -> void:
	var count: int = AchievementManager.unlocked_count()
	var total: int = AchievementManager.DEFINITIONS.size()
	%Summary.text = LocaleManager.text("%d / %d unlocked") % [count, total]
	%Overall.max_value = total
	%Overall.value = count
	%Notifications.set_pressed_no_signal(StatisticsManager.achievement_notifications)
	for definition in AchievementManager.DEFINITIONS:
		var id: String = definition["id"]
		var card: VBoxContainer = %Rows.get_node(NodePath(id + "/Body")) as VBoxContainer
		var unlocked: bool = AchievementManager.is_unlocked(id)
		var goal: float = float(definition["target"])
		var value: float = minf(AchievementManager.get_progress(definition), goal)
		var bar: ProgressBar = card.get_node("Progress") as ProgressBar
		bar.theme_type_variation = &"UnlockedProgress" if unlocked else &""
		bar.max_value = goal
		bar.value = goal if unlocked else value
		var status: Label = card.get_node("Header/Status") as Label
		if unlocked:
			status.text = LocaleManager.text("Unlocked")
			status.add_theme_color_override("font_color", Color(0.95, 0.80, 0.48))
		else:
			status.text = _format_progress(value, goal, str(definition["unit"]))
			status.add_theme_color_override("font_color", Color(0.68, 0.75, 0.82))
	%SaveStatus.text = LocaleManager.text("Progress is saved automatically.") if StatisticsManager.last_save_error == OK else LocaleManager.text("Save error: %d") % StatisticsManager.last_save_error


func _format_progress(value: float, goal: float, unit: String) -> String:
	var suffix: String = " " + LocaleManager.text(unit) if not unit.is_empty() and unit != "%" else unit
	if unit == "MB" and goal >= 1024:
		return LocaleManager.text("%.2f / %.0f GB") % [value / 1024.0, goal / 1024.0]
	return "%d / %d%s" % [int(value), int(goal), suffix]


func _on_refresh_timer_timeout() -> void:
	if visible:
		refresh()


func _on_notifications_toggled(enabled: bool) -> void:
	AchievementManager.set_notifications(enabled)


func _on_close_requested() -> void:
	hide()


func _on_back_pressed() -> void:
	back_requested.emit()


func _sync_refresh_timer() -> void:
	if visible:
		$RefreshTimer.start()
	else:
		$RefreshTimer.stop()
