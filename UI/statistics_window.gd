extends Window
class_name SamStatisticsWindow

signal back_requested

const ProgressTransfer = preload("res://Managers/progress_transfer.gd")
var _pending_backup: Dictionary = {}
var _pending_operation: String = ""
var _status_message: String = ""
var _status_error: bool = false
var _dialog_transition: bool = false

var _server_signature: String = ""
var _pet_performance: Dictionary = {}
var _next_performance_sample_ms: int = 0


func _ready() -> void:
	visibility_changed.connect(_sync_refresh_timer)
	_sync_refresh_timer()
	LocaleManager.language_changed.connect(_refresh_locale)
	_refresh_locale()


func open_statistics() -> void:
	title = LocaleManager.text("SamRAM Statistics")
	refresh()
	popup_centered()


func refresh() -> void:
	var data: Dictionary = StatisticsManager.values
	%VirtualCurrent.text = LocaleManager.text("%d / %d MB") % [int(data["virtual_current_mb"]), RamManager.MAX_RAM_MB]
	%Greed.text = "%d%%" % int(data["greed"])
	%VirtualTotal.text = _format_memory(int(data["virtual_total_mb"]))
	%VirtualPeak.text = _format_memory(int(data["virtual_peak_mb"]))
	%RealTotal.text = _format_memory(int(data["real_total_mb"]))
	%RealPeak.text = _format_memory(int(data["real_peak_mb"]))
	var system_usage: float = RamManager.get_system_ram_usage_percent()
	%SystemRamUsage.text = "%.1f%%" % system_usage if system_usage >= 0.0 else "—"
	var stress_peak: float = RamManager.stress_peak_percent
	%StressRamPeak.text = "%.1f%%" % stress_peak if stress_peak >= 0.0 else "—"
	%Thefts.text = str(data["thefts"])
	%Confiscations.text = str(data["confiscations"])
	%Throws.text = str(data["throws"])
	%Distance.text = LocaleManager.text("%.1f px") % float(data["distance_px"])
	%Notes.text = str(data["notes"])
	%CursorGrabs.text = str(data["cursor_grabs"])
	%Folders.text = str(data["folders"])
	%Events.text = str(data["events"])
	%Sessions.text = str(data["sessions"])
	%Runtime.text = _format_time(float(data["runtime_seconds"]))
	_refresh_infrastructure()
	_refresh_performance()
	if StatisticsManager.last_save_error != OK:
		%SaveStatus.text = LocaleManager.text("Save error: %d") % StatisticsManager.last_save_error
	elif not StatisticsManager.load_warning.is_empty():
		%SaveStatus.text = LocaleManager.text(StatisticsManager.load_warning)
	else:
		%SaveStatus.text = LocaleManager.text("Autosave every 15 seconds and on exit.")


func _format_memory(mb: int) -> String:
	if mb >= 1024:
		return LocaleManager.text("%.2f GB") % (float(mb) / 1024.0)
	return LocaleManager.text("%d MB") % mb


func _format_time(seconds: float) -> String:
	var total: int = int(seconds)
	var hours: int = floori(total / 3600.0)
	var minutes: int = floori((total % 3600) / 60.0)
	return LocaleManager.text("%dh %02dm %02ds") % [hours, minutes, total % 60]


func _on_refresh_timer_timeout() -> void:
	if visible:
		refresh()


func _on_close_requested() -> void:
	if not has_active_dialog():
		hide()


func _on_back_pressed() -> void:
	if not has_active_dialog():
		back_requested.emit()


func _refresh_infrastructure() -> void:
	%AGIProgress.value = AgiManager.progress()
	%AGIStatus.text = LocaleManager.text("AGI %.1f%% — %s") % [AgiManager.progress(), AgiManager.status()]
	%RackSummary.text = LocaleManager.text("Servers: %d / %d | Compute level: %d") % [DatacenterManager.count(), DatacenterManager.MAX_SERVERS, DatacenterManager.total_level()]
	%SpentSummary.text = LocaleManager.text("Infrastructure: %s | Research: %s") % [_format_memory(int(StatisticsManager.values["infrastructure_spent_mb"])), _format_memory(int(StatisticsManager.values["research_spent_mb"]))]
	%AutoInfrastructure.set_pressed_no_signal(StatisticsManager.auto_infrastructure)
	%ShowServers.set_pressed_no_signal(StatisticsManager.show_servers)
	var choice: OptionButton = %ServerChoice
	var signature: String = LocaleManager.language + ":"
	for record in StatisticsManager.server_records:
		signature += "%d:%d;" % [int(record["id"]), int(record["level"])]
	if signature != _server_signature:
		var previous_id: int = _selected_server()
		_server_signature = signature
		choice.clear()
		var selected_index: int = 0
		for record in StatisticsManager.server_records:
			var id: int = int(record["id"])
			choice.add_item(LocaleManager.text("Server %02d / T%d") % [id, int(record["level"])], id)
			if id == previous_id:
				selected_index = choice.item_count - 1
		if choice.item_count > 0:
			choice.select(selected_index)
	choice.disabled = choice.item_count == 0
	%BuildServer.disabled = not DatacenterManager.can_build()
	var selected_id: int = _selected_server()
	var cost: int = DatacenterManager.upgrade_cost(selected_id)
	%UpgradeServer.text = LocaleManager.text("Upgrade (%d MB)") % cost if cost > 0 else LocaleManager.text("Upgrade")
	%UpgradeServer.disabled = not DatacenterManager.can_upgrade(selected_id)
	if RamManager.real_mode:
		%InfrastructureHint.text = LocaleManager.text("Unavailable in real RAM demo. No real memory is spent.")
	elif not DatacenterManager.pending.is_empty():
		%InfrastructureHint.text = LocaleManager.text("Sam is working on a project. Close Statistics to resume.")
	elif Engine.is_embedded_in_editor():
		%InfrastructureHint.text = LocaleManager.text("Run in a separate native window to see and drag the desktop racks.")
	else:
		%InfrastructureHint.text = LocaleManager.text("Virtual resources only. Drag racks to move them.")

func _selected_server() -> int:
	var choice: OptionButton = %ServerChoice
	return choice.get_item_id(choice.selected) if choice.selected >= 0 else -1

func _on_server_selected(_index: int) -> void:
	_refresh_infrastructure()

func _on_auto_infrastructure_toggled(enabled: bool) -> void:
	StatisticsManager.auto_infrastructure = enabled
	if not enabled:
		DatacenterManager.cancel_project()
	StatisticsManager.save_progress()
	_refresh_infrastructure()

func _on_show_servers_toggled(enabled: bool) -> void:
	StatisticsManager.show_servers = enabled
	StatisticsManager.save_progress()
	DatacenterManager.refresh_display()
	_refresh_infrastructure()

func _on_build_server_pressed() -> void:
	DatacenterManager.build()
	refresh()

func _on_upgrade_server_pressed() -> void:
	DatacenterManager.upgrade(_selected_server())
	refresh()


func has_active_dialog() -> bool:
	return _dialog_transition or %ExportDialog.visible or %ImportDialog.visible or %ChangeConfirmation.visible or %ResultDialog.visible


func _refresh_locale() -> void:
	title = LocaleManager.text("SamRAM Statistics")
	%ExportDialog.title = LocaleManager.text("Export progress")
	%ImportDialog.title = LocaleManager.text("Import progress")
	var filters := PackedStringArray(["*.samram.json ; " + LocaleManager.text("SamRAM backup")])
	%ExportDialog.filters = filters
	%ImportDialog.filters = filters
	%ExportDialog.ok_button_text = LocaleManager.text("Export progress")
	%ImportDialog.ok_button_text = LocaleManager.text("Import progress")
	%ExportDialog.get_cancel_button().text = LocaleManager.text("Cancel")
	%ImportDialog.get_cancel_button().text = LocaleManager.text("Cancel")
	%ChangeConfirmation.get_cancel_button().text = LocaleManager.text("Cancel")
	%ResultDialog.ok_button_text = LocaleManager.text("OK")
	_update_status()
	if visible:
		refresh()


func _on_export_pressed() -> void:
	if has_active_dialog():
		return
	%ExportDialog.current_dir = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	%ExportDialog.current_file = "SamRAM-" + Time.get_date_string_from_system() + ".samram.json"
	%ExportDialog.popup_centered_clamped(Vector2i(680, 480), 0.9)


func _on_import_pressed() -> void:
	if has_active_dialog():
		return
	%ImportDialog.current_dir = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	%ImportDialog.current_file = ""
	%ImportDialog.popup_centered_clamped(Vector2i(680, 480), 0.9)


func _on_export_file_selected(path: String) -> void:
	if not visible:
		return
	var error: Error = ProgressTransfer.write_backup(path)
	if error == OK:
		_report("Progress exported successfully.", false)
	elif error == ERR_INVALID_PARAMETER:
		_report("Choose a filename ending in .samram.json.", true)
	else:
		_report("Could not export progress. Check the destination and permissions.", true)


func _on_import_file_selected(path: String) -> void:
	if not visible:
		return
	_pending_backup = ProgressTransfer.read_backup(path)
	if _pending_backup.is_empty():
		_report("Invalid or unsupported SamRAM backup. Current progress has not changed.", true)
		return
	_pending_operation = "import"
	_show_confirmation.call_deferred()
	_dialog_transition = true


func _on_reset_pressed() -> void:
	if has_active_dialog():
		return
	_pending_operation = "reset"
	_pending_backup.clear()
	_show_confirmation()


func _show_confirmation() -> void:
	_dialog_transition = false
	var is_import: bool = _pending_operation == "import"
	%ChangeConfirmation.title = LocaleManager.text("Import progress" if is_import else "Reset progress")
	%ChangeConfirmation.ok_button_text = LocaleManager.text("Replace progress" if is_import else "Reset progress")
	if is_import:
		var values: Dictionary = _pending_backup["values"]
		var servers: Array = _pending_backup["servers"]
		var summary: String = LocaleManager.text("Backup: %d MB virtual RAM, %d servers, %.1f%% AGI.") % [int(values["virtual_current_mb"]), servers.size(), float(values["agi_progress"])]
		%ChangeConfirmation.dialog_text = summary + "\n\n" + LocaleManager.text("Replace your current progress with this backup? Settings and existing notes will be kept. Export current progress first if you need it.")
	else:
		%ChangeConfirmation.dialog_text = LocaleManager.text("Reset all statistics, virtual RAM, servers, AGI and achievements? This cannot be undone without a backup. Settings and existing notes will be kept.")
	%ChangeConfirmation.popup_centered(Vector2i(490, 250))


func _on_change_confirmed() -> void:
	if _pending_operation.is_empty():
		return
	var is_import: bool = _pending_operation == "import"
	var values: Dictionary = StatisticsManager.DEFAULTS.duplicate()
	var servers: Array[Dictionary] = []
	var unlocks: Dictionary = {}
	if is_import:
		if _pending_backup.is_empty():
			_on_change_canceled()
			return
		values = _pending_backup["values"]
		servers = _pending_backup["servers"]
		unlocks = _pending_backup["unlocks"]
		DatacenterManager.repair_imported_positions(servers)
	_on_change_canceled()
	var error: Error = StatisticsManager.replace_progress(values, servers, unlocks)
	if error == OK:
		_report("Progress imported successfully." if is_import else "Progress reset successfully.", false)
	else:
		_report("Could not save replacement progress. Current progress has not changed.", true)
	refresh()


func _on_change_canceled() -> void:
	_pending_backup = {}
	_pending_operation = ""
	_dialog_transition = false


func _report(message: String, failed: bool) -> void:
	_status_message = message
	_status_error = failed
	_update_status()
	# FileDialog/ConfirmationDialog may still be closing during the signal.
	_dialog_transition = true
	_show_result.call_deferred()


func _show_result() -> void:
	_dialog_transition = false
	%ResultDialog.title = LocaleManager.text("Progress error" if _status_error else "Progress and backups")
	%ResultDialog.dialog_text = LocaleManager.text(_status_message)
	%ResultDialog.popup_centered(Vector2i(460, 165))


func _update_status() -> void:
	%OperationStatus.visible = not _status_message.is_empty()
	%OperationStatus.text = LocaleManager.text(_status_message)
	%OperationStatus.add_theme_color_override("font_color", Color(1.0, 0.62, 0.57) if _status_error else Color(0.45, 0.90, 0.82))


func _sync_refresh_timer() -> void:
	if visible:
		$RefreshTimer.start()
	else:
		$RefreshTimer.stop()


func capture_pet_performance() -> void:
	if not bool(SettingsManager.values["performance_monitor"]):
		_pet_performance.clear()
		return
	var now: int = Time.get_ticks_msec()
	if now < _next_performance_sample_ms:
		return
	_next_performance_sample_ms = now + 1000
	_pet_performance = _sample_performance()


func _sample_performance() -> Dictionary:
	return {
		"fps": Engine.get_frames_per_second(),
		"cap": Engine.max_fps,
		"frame_ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		"memory": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"windows": DisplayServer.get_window_list().size(),
		"draws": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	}


func _format_performance(data: Dictionary) -> String:
	var memory: String = LocaleManager.text("%.1f MB") % float(data["memory"]) if float(data["memory"]) > 0.0 else "—"
	return LocaleManager.text("FPS: %.0f / %d | Frame: %.2f ms") % [data["fps"], data["cap"], data["frame_ms"]] + "\n" + LocaleManager.text("Engine memory: %s | Nodes: %d | Objects: %d") % [memory, data["nodes"], data["objects"]] + "\n" + LocaleManager.text("Native windows: %d | Draw calls: %d") % [data["windows"], data["draws"]]


func _refresh_performance() -> void:
	%PerformancePanel.visible = bool(SettingsManager.values["performance_monitor"])
	if not %PerformancePanel.visible:
		return
	%PerformanceCurrent.text = LocaleManager.text("Current (Statistics open)") + "\n" + _format_performance(_sample_performance())
	%PerformanceLast.text = LocaleManager.text("Last pet sample") + "\n" + (_format_performance(_pet_performance) if not _pet_performance.is_empty() else LocaleManager.text("No sample yet. Close Statistics and let Sam run."))
