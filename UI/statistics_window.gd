extends Window
class_name SamStatisticsWindow

signal back_requested


func open_statistics() -> void:
	refresh()
	popup_centered()


func refresh() -> void:
	var data: Dictionary = StatisticsManager.values
	%VirtualCurrent.text = "%d / %d MB" % [int(data["virtual_current_mb"]), RamManager.MAX_RAM_MB]
	%Greed.text = "%d%%" % int(data["greed"])
	%VirtualTotal.text = _format_memory(int(data["virtual_total_mb"]))
	%VirtualPeak.text = _format_memory(int(data["virtual_peak_mb"]))
	%RealTotal.text = _format_memory(int(data["real_total_mb"]))
	%RealPeak.text = _format_memory(int(data["real_peak_mb"]))
	%Thefts.text = str(data["thefts"])
	%Confiscations.text = str(data["confiscations"])
	%Throws.text = str(data["throws"])
	%Distance.text = "%.1f px" % float(data["distance_px"])
	%Notes.text = str(data["notes"])
	%CursorGrabs.text = str(data["cursor_grabs"])
	%Folders.text = str(data["folders"])
	%Events.text = str(data["events"])
	%Sessions.text = str(data["sessions"])
	%Runtime.text = _format_time(float(data["runtime_seconds"]))
	if StatisticsManager.last_save_error != OK:
		%SaveStatus.text = "Save error: %d" % StatisticsManager.last_save_error
	elif not StatisticsManager.load_warning.is_empty():
		%SaveStatus.text = StatisticsManager.load_warning
	else:
		%SaveStatus.text = "Autosave every 15 seconds and on exit."


func _format_memory(mb: int) -> String:
	if mb >= 1024:
		return "%.2f GB" % (float(mb) / 1024.0)
	return "%d MB" % mb


func _format_time(seconds: float) -> String:
	var total: int = int(seconds)
	var hours: int = floori(total / 3600.0)
	var minutes: int = floori((total % 3600) / 60.0)
	return "%dh %02dm %02ds" % [hours, minutes, total % 60]


func _on_refresh_timer_timeout() -> void:
	if visible:
		refresh()


func _on_close_requested() -> void:
	hide()


func _on_back_pressed() -> void:
	back_requested.emit()
