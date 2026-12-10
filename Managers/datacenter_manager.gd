extends Node

# Small bounded, purely fictional desktop infrastructure.
const MAX_SERVERS: int = 4
const COSTS: Array[int] = [256, 512, 1024]
const RACK_SCENE_PATH: String = "res://UI/server_rack.tscn"
const RACK_SIZE := Vector2i(116, 112)
var pending: Dictionary = {}
var _cooldown: float = 6.0
var _host: Node
var _racks: Dictionary = {}
var _visible: bool = false
var _topmost: bool = true

func attach(host: Node) -> void:
	if not SystemManager.instance_allowed:
		return
	_host = host
	if DisplayServer.get_name() != "headless":
		var changed: bool = false
		# Repair old overlapping/off-screen placements without changing IDs or levels.
		var placed: Array[Rect2i] = []
		for record in StatisticsManager.server_records:
			var safe: Vector2i = _safe_position(record["position"])
			var candidate: Variant = _find_free_position(safe, placed)
			if candidate != null:
				safe = Vector2i(candidate)
			placed.append(Rect2i(safe, RACK_SIZE))
			if safe != record["position"]:
				record["position"] = safe
				changed = true
		if changed:
			StatisticsManager.save_progress()
	_sync_racks()

func tick(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta * SettingsManager.activity_rate("desktop"))

func count() -> int:
	return StatisticsManager.server_records.size()

func total_level() -> int:
	var total: int = 0
	for record in StatisticsManager.server_records:
		total += int(record["level"])
	return total

func _find(id: int) -> int:
	for i in range(count()):
		if int(StatisticsManager.server_records[i]["id"]) == id:
			return i
	return -1

func next_upgrade_id(current_screen_only: bool = false) -> int:
	var best: int = -1
	var level: int = 3
	for record in StatisticsManager.server_records:
		if current_screen_only and not _screen().has_point(Vector2i(record["position"]) + Vector2i(58, 56)):
			continue
		if int(record["level"]) < level:
			level = int(record["level"])
			best = int(record["id"])
	return best

func upgrade_cost(id: int) -> int:
	var index: int = _find(id)
	if index < 0:
		return 0
	var level: int = int(StatisticsManager.server_records[index]["level"])
	return COSTS[level] if level < 3 else 0

func can_spend(cost: int) -> bool:
	return SystemManager.instance_allowed and not RamManager.real_mode and cost > 0 and RamManager.stolen_ram >= cost

func can_build() -> bool:
	return pending.is_empty() and count() < MAX_SERVERS and can_spend(COSTS[0]) and is_instance_valid(_host) and _new_position() != null

func can_upgrade(id: int) -> bool:
	return pending.is_empty() and can_spend(upgrade_cost(id)) and is_instance_valid(_host)

func _clamp_position(point: Vector2i, screen: Rect2i) -> Vector2i:
	return Vector2i(clampi(point.x, screen.position.x, maxi(screen.position.x, screen.end.x - RACK_SIZE.x)), clampi(point.y, screen.position.y, maxi(screen.position.y, screen.end.y - RACK_SIZE.y)))

func _screen() -> Rect2i:
	if is_instance_valid(_host) and _host.has_node("Sam"):
		var pet: Node = _host.get_node("Sam")
		var bounds: Rect2 = pet.call("get_body_bounds_in_window")
		return ScreenManager.current_area(get_tree().root, bounds)
	return DisplayServer.screen_get_usable_rect(get_tree().root.current_screen)

func _safe_position(point: Vector2i) -> Vector2i:
	for i in range(DisplayServer.get_screen_count()):
		var area: Rect2i = DisplayServer.screen_get_usable_rect(i)
		if area.has_point(point + Vector2i(58, 56)):
			return _clamp_position(point, area)
	return _clamp_position(point, _screen())

func _occupied(except_id: int = -1) -> Array[Rect2i]:
	var result: Array[Rect2i] = []
	for record in StatisticsManager.server_records:
		if int(record["id"]) != except_id:
			result.append(Rect2i(record["position"], RACK_SIZE))
	return result

func _is_free(point: Vector2i, occupied: Array[Rect2i]) -> bool:
	var rect := Rect2i(point, RACK_SIZE).grow(6)
	for other in occupied:
		if rect.intersects(other):
			return false
	return true

func _find_free_position(preferred: Vector2i, occupied: Array[Rect2i]) -> Variant:
	var safe: Vector2i = _safe_position(preferred)
	if _is_free(safe, occupied):
		return safe
	var area: Rect2i = _screen()
	for i in range(DisplayServer.get_screen_count()):
		var candidate_area: Rect2i = DisplayServer.screen_get_usable_rect(i)
		if candidate_area.has_point(safe + Vector2i(58, 56)):
			area = candidate_area
			break
	# Find the nearest free grid slot, not a shared fallback coordinate.
	var best: Variant = null
	var best_distance: float = INF
	var columns: int = maxi(1, ceili(float(area.size.x) / 128.0))
	var rows: int = maxi(1, ceili(float(area.size.y) / 124.0))
	for row in range(rows):
		for column in range(columns):
			var point: Vector2i = _clamp_position(area.end - Vector2i(16 + RACK_SIZE.x + column * 128, 12 + RACK_SIZE.y + row * 124), area)
			if _is_free(point, occupied):
				var distance: float = Vector2(point).distance_squared_to(Vector2(safe))
				if distance < best_distance:
					best = point
					best_distance = distance
	return best

func _new_position() -> Variant:
	var area: Rect2i = _screen()
	return _find_free_position(area.end - RACK_SIZE - Vector2i(16, 12), _occupied())

func begin_project() -> bool:
	if not StatisticsManager.auto_infrastructure or _cooldown > 0.0 or not pending.is_empty() or not is_instance_valid(_host) or RamManager.real_mode:
		return false
	if not bool(SettingsManager.values["movement_enabled"]):
		return false
	if can_build():
		pending = {"id": 0, "position": _new_position()}
	else:
		var id: int = next_upgrade_id(true)
		if not can_upgrade(id):
			return false
		pending = {"id": id, "position": StatisticsManager.server_records[_find(id)]["position"]}
	_cooldown = 22.0
	return true

func project_center() -> Vector2:
	return Vector2(pending.get("position", Vector2i.ZERO)) + Vector2(RACK_SIZE) * 0.5

func is_upgrade_project() -> bool:
	return int(pending.get("id", 0)) != 0

func cancel_project() -> void:
	pending.clear()

func complete_project() -> bool:
	if not StatisticsManager.auto_infrastructure or RamManager.real_mode or not bool(SettingsManager.values["movement_enabled"]):
		cancel_project()
		return false
	if pending.is_empty():
		return false
	var project: Dictionary = pending.duplicate()
	pending.clear()
	if int(project["id"]) == 0:
		return _build_at(_safe_position(project["position"]))
	return upgrade(int(project["id"]))

func build() -> bool:
	if not can_build():
		return false
	var point: Variant = _new_position()
	return _build_at(Vector2i(point)) if point != null else false

func _build_at(point: Vector2i) -> bool:
	if not can_build():
		return false
	var free_position: Variant = _find_free_position(point, _occupied())
	if free_position == null or not RamManager.spend_virtual_ram(COSTS[0]):
		return false
	point = Vector2i(free_position)
	var id: int = 1
	while _find(id) >= 0:
		id += 1
	StatisticsManager.server_records.append({"id": id, "level": 1, "position": point})
	StatisticsManager.increment("servers_built")
	StatisticsManager.values["infrastructure_spent_mb"] += COSTS[0]
	print("Virtual RAM spent: ", COSTS[0], " MB (server construction) | Balance: ", RamManager.stolen_ram, " MB")
	StatisticsManager.save_progress()
	_sync_racks()
	return true

func upgrade(id: int) -> bool:
	if not can_upgrade(id):
		return false
	var index: int = _find(id)
	var cost: int = upgrade_cost(id)
	if not RamManager.spend_virtual_ram(cost):
		return false
	StatisticsManager.server_records[index]["level"] = int(StatisticsManager.server_records[index]["level"]) + 1
	StatisticsManager.increment("server_upgrades")
	StatisticsManager.values["infrastructure_spent_mb"] += cost
	print("Virtual RAM spent: ", cost, " MB (server upgrade) | Balance: ", RamManager.stolen_ram, " MB")
	StatisticsManager.save_progress()
	_sync_racks()
	return true

func move_server(id: int, point: Vector2i) -> void:
	var index: int = _find(id)
	if index < 0:
		return
	var candidate: Variant = _find_free_position(point, _occupied(id))
	var safe: Vector2i = StatisticsManager.server_records[index]["position"]
	if candidate != null:
		safe = Vector2i(candidate)
	StatisticsManager.server_records[index]["position"] = safe
	if int(pending.get("id", -1)) == id:
		cancel_project()
	if _racks.has(id) and is_instance_valid(_racks[id]):
		_racks[id].position = safe
	StatisticsManager.save_progress()

func set_display(show_racks: bool, topmost: bool) -> void:
	if _visible == show_racks and _topmost == topmost:
		return
	_visible = show_racks
	_topmost = topmost
	_sync_racks()

func _sync_racks() -> void:
	if not is_instance_valid(_host) or DisplayServer.get_name() == "headless" or Engine.is_embedded_in_editor():
		return
	for record in StatisticsManager.server_records:
		var id: int = int(record["id"])
		if not _racks.has(id) or not is_instance_valid(_racks[id]):
			var scene: PackedScene = load(RACK_SCENE_PATH)
			var new_rack = scene.instantiate()
			new_rack.name = "ServerRack_%d" % id
			_host.add_child(new_rack)
			new_rack.setup(id, int(record["level"]))
			_racks[id] = new_rack
		var rack = _racks[id]
		rack.update_level(int(record["level"]))
		if rack.always_on_top != _topmost:
			rack.always_on_top = _topmost
		var should_show: bool = _visible and StatisticsManager.show_servers
		if should_show:
			var saved_position: Vector2i = _safe_position(record["position"])
			rack.show_at(saved_position)
		elif rack.visible:
			rack.hide()

func refresh_display() -> void:
	_sync_racks()


# Prepare imported positions before committing the replacement save.
func repair_imported_positions(records: Array[Dictionary]) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var placed: Array[Rect2i] = []
	for record in records:
		var safe: Vector2i = _safe_position(record["position"])
		var candidate: Variant = _find_free_position(safe, placed)
		if candidate != null:
			safe = Vector2i(candidate)
		record["position"] = safe
		placed.append(Rect2i(safe, RACK_SIZE))


func rebuild_after_progress_change() -> void:
	cancel_project()
	_cooldown = 6.0
	# Old rack IDs may be reused in an imported save. Dispose of the old
	# windows (and their drag callbacks) before instantiating the new ones.
	for rack in _racks.values():
		if is_instance_valid(rack):
			rack.hide()
			rack.set_process(false)
			if rack.get_parent() != null:
				rack.get_parent().remove_child(rack)
			rack.queue_free()
	_racks.clear()
	_sync_racks()
