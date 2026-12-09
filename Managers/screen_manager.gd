extends Node

# Work in native virtual-desktop coordinates, including negative origins.
# Only bridge touching usable rectangles with enough overlap for the body.
var _areas: Array[Rect2] = []
var _next_refresh: int = 0
var _regions_cache: Array[Rect2] = []
var _cache_bounds: Rect2
var _cache_single: Rect2i
var _cache_multi: bool = false

func areas() -> Array[Rect2]:
	if _areas.is_empty() or Time.get_ticks_msec() >= _next_refresh:
		_next_refresh = Time.get_ticks_msec() + 500
		_regions_cache.clear()
		_areas.clear()
		for index in range(DisplayServer.get_screen_count()):
			var area := Rect2(DisplayServer.screen_get_usable_rect(index))
			if area.has_area():
				_areas.append(area)
		if _areas.is_empty():
			_areas.append(Rect2(Vector2.ZERO, Vector2(1920, 1080)))
	return _areas

func enabled() -> bool:
	return bool(SettingsManager.values["multi_monitor"]) and not Engine.is_embedded_in_editor() and areas().size() > 1

func clamp_point(point: Vector2, region: Rect2) -> Vector2:
	return Vector2(clampf(point.x, region.position.x, region.end.x), clampf(point.y, region.position.y, region.end.y))

func contains(region: Rect2, point: Vector2) -> bool:
	return point.x >= region.position.x - 0.001 and point.x <= region.end.x + 0.001 and point.y >= region.position.y - 0.001 and point.y <= region.end.y + 0.001

func area_at(point: Vector2) -> Rect2i:
	var best: Rect2 = areas()[0]
	var distance: float = INF
	for region in areas():
		var d: float = clamp_point(point, region).distance_squared_to(point)
		if d < distance:
			best = region
			distance = d
	return Rect2i(best)

func current_area(window: Window, bounds: Rect2) -> Rect2i:
	if not enabled():
		return DisplayServer.screen_get_usable_rect(window.current_screen)
	return area_at(Vector2(window.position) + bounds.get_center())

func _fit(area: Rect2, bounds: Rect2) -> Rect2:
	var start: Vector2 = area.position - bounds.position
	return Rect2(start, (area.size - bounds.size).max(Vector2.ZERO))

func _regions(bounds: Rect2, single: Rect2i) -> Array[Rect2]:
	var multi: bool = enabled()
	if not _regions_cache.is_empty() and _cache_bounds == bounds and _cache_single == single and _cache_multi == multi:
		return _regions_cache
	_cache_bounds = bounds
	_cache_single = single
	_cache_multi = multi
	_regions_cache = _build_regions(bounds, single, multi)
	return _regions_cache

func _build_regions(bounds: Rect2, single: Rect2i, multi: bool) -> Array[Rect2]:
	var result: Array[Rect2] = []
	if not multi:
		result.append(_fit(Rect2(single), bounds))
		return result
	var screens: Array[Rect2] = areas()
	for a in screens:
		if a.size.x >= bounds.size.x and a.size.y >= bounds.size.y:
			result.append(_fit(a, bounds))
	for i in range(screens.size()):
		for j in range(i + 1, screens.size()):
			var a: Rect2 = screens[i]
			var b: Rect2 = screens[j]
			if is_equal_approx(a.end.x, b.position.x) or is_equal_approx(b.end.x, a.position.x):
				var top: float = maxf(a.position.y, b.position.y)
				var bottom: float = minf(a.end.y, b.end.y)
				if bottom - top >= bounds.size.y and minf(a.size.x, b.size.x) >= bounds.size.x:
					var seam: float = maxf(a.position.x, b.position.x)
					result.append(Rect2(Vector2(seam - bounds.end.x, top - bounds.position.y), Vector2(bounds.size.x, bottom - top - bounds.size.y)))
			elif is_equal_approx(a.end.y, b.position.y) or is_equal_approx(b.end.y, a.position.y):
				var left: float = maxf(a.position.x, b.position.x)
				var right: float = minf(a.end.x, b.end.x)
				if right - left >= bounds.size.x and minf(a.size.y, b.size.y) >= bounds.size.y:
					var seam: float = maxf(a.position.y, b.position.y)
					result.append(Rect2(Vector2(left - bounds.position.x, seam - bounds.end.y), Vector2(right - left - bounds.size.x, bounds.size.y)))
	if result.is_empty():
		result.append(_fit(Rect2(single), bounds))
	return result

func _nearest(point: Vector2, regions: Array[Rect2]) -> Vector2:
	var best: Vector2 = clamp_point(point, regions[0])
	for region in regions:
		var candidate: Vector2 = clamp_point(point, region)
		if candidate.distance_squared_to(point) < best.distance_squared_to(point):
			best = candidate
	return best

func clamp_position(point: Vector2, bounds: Rect2, single: Rect2i) -> Vector2:
	return _nearest(point, _regions(bounds, single))

func _touch(a: Rect2, b: Rect2) -> bool:
	return a.position.x <= b.end.x + 0.001 and b.position.x <= a.end.x + 0.001 and a.position.y <= b.end.y + 0.001 and b.position.y <= a.end.y + 0.001

func _reachable(origin: Vector2, regions: Array[Rect2]) -> Dictionary:
	var parents: Dictionary = {}
	var queue: Array[int] = []
	for i in range(regions.size()):
		if contains(regions[i], origin):
			parents[i] = -1
			queue.append(i)
	var head: int = 0
	while head < queue.size():
		var index: int = queue[head]
		head += 1
		for j in range(regions.size()):
			if not parents.has(j) and _touch(regions[index], regions[j]):
				parents[j] = index
				queue.append(j)
	return parents

func destination(origin: Vector2, desired: Vector2, bounds: Rect2, single: Rect2i) -> Vector2:
	var regions: Array[Rect2] = _regions(bounds, single)
	var start: Vector2 = _nearest(origin, regions)
	var parents: Dictionary = _reachable(start, regions)
	var best: Vector2 = start
	for index in parents:
		var candidate: Vector2 = clamp_point(desired, regions[int(index)])
		if candidate.distance_squared_to(desired) < best.distance_squared_to(desired):
			best = candidate
	return best

func walk_step(origin: Vector2, goal: Vector2, distance: float, bounds: Rect2, single: Rect2i) -> Vector2:
	var regions: Array[Rect2] = _regions(bounds, single)
	var start: Vector2 = _nearest(origin, regions)
	for region in regions:
		if contains(region, start) and contains(region, goal):
			return start.move_toward(goal, distance)
	var parents: Dictionary = _reachable(start, regions)
	var end_index: int = -1
	var best_distance: float = INF
	var end_point: Vector2 = start
	for index in parents:
		var candidate: Vector2 = clamp_point(goal, regions[int(index)])
		var d: float = candidate.distance_squared_to(goal)
		if d < best_distance:
			end_index = int(index)
			best_distance = d
			end_point = candidate
	if end_index < 0:
		return start
	var first: int = end_index
	var previous: int = int(parents[first])
	if previous < 0:
		return start.move_toward(end_point, distance)
	while int(parents[previous]) >= 0:
		first = previous
		previous = int(parents[first])
	var a: Rect2 = regions[previous]
	var b: Rect2 = regions[first]
	var portal_min: Vector2 = a.position.max(b.position)
	var portal_max: Vector2 = a.end.min(b.end).max(portal_min)
	var portal: Vector2 = (portal_min + portal_max) * 0.5
	return start.move_toward(portal, distance)

# Integrate along one axis without tunnelling into a gap or taskbar.
func axis_step(origin: Vector2, amount: float, axis: int, bounds: Rect2, single: Rect2i) -> Vector2:
	var regions: Array[Rect2] = _regions(bounds, single)
	var start: Vector2 = _nearest(origin, regions)
	var low: float = start[axis]
	var high: float = low
	var other: int = 1 - axis
	for _pass in range(regions.size()):
		for region in regions:
			if start[other] < region.position[other] - 0.001 or start[other] > region.end[other] + 0.001:
				continue
			if region.position[axis] <= high + 0.001 and region.end[axis] >= low - 0.001:
				low = minf(low, region.position[axis])
				high = maxf(high, region.end[axis])
	start[axis] = clampf(start[axis] + amount, low, high)
	return start
