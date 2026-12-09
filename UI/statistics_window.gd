extends Window
class_name SamStatisticsWindow

signal back_requested

var _server_signature: String = ""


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
	hide()


func _on_back_pressed() -> void:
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
