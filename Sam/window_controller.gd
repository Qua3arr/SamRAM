extends Node
# Read-only foreground window geometry. Never activates, moves or clicks other windows.
const State = SamStateMachine.State
const QUERY = """
$ErrorActionPreference = 'Stop'
$out = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('__PATH__'))
try {
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class SamWindowBounds {
 [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L,T,R,B; }
 [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
 [DllImport("user32.dll")] public static extern IntPtr GetShellWindow();
 [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr h);
 [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
 [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
 [DllImport("user32.dll")] public static extern bool IsZoomed(IntPtr h);
 [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
 [DllImport("dwmapi.dll")] public static extern int DwmGetWindowAttribute(IntPtr h,int a,out RECT r,int size);
 [DllImport("dwmapi.dll", EntryPoint="DwmGetWindowAttribute")] public static extern int GetCloaked(IntPtr h,int a,out int r,int size);
}
'@
$h = [SamWindowBounds]::GetForegroundWindow()
[uint32]$owner = 0
[void][SamWindowBounds]::GetWindowThreadProcessId($h,[ref]$owner)
if ($h -eq [IntPtr]::Zero -or $h -eq [SamWindowBounds]::GetShellWindow() -or $owner -eq __PID__ -or $owner -eq 0) { return }
$until = [DateTime]::UtcNow.AddSeconds(35)
while ([DateTime]::UtcNow -lt $until) {
 if (-not [SamWindowBounds]::IsWindow($h) -or -not [SamWindowBounds]::IsWindowVisible($h) -or [SamWindowBounds]::IsIconic($h) -or [SamWindowBounds]::IsZoomed($h) -or [SamWindowBounds]::GetForegroundWindow() -ne $h) { break }
 [uint32]$currentOwner=0
 [void][SamWindowBounds]::GetWindowThreadProcessId($h,[ref]$currentOwner)
 if ($currentOwner -ne $owner) { break }
 [int]$cloaked=0
 if ([SamWindowBounds]::GetCloaked($h,14,[ref]$cloaked,4) -ne 0 -or $cloaked -ne 0) { break }
 $r = New-Object SamWindowBounds+RECT
 if ([SamWindowBounds]::DwmGetWindowAttribute($h,9,[ref]$r,16) -ne 0) { break }
 try {
  [IO.File]::WriteAllText(($out + '.new'), ('{0},{1},{2},{3}' -f $r.L,$r.T,$r.R,$r.B))
  if ([IO.File]::Exists($out)) { [IO.File]::Replace(($out + '.new'),$out,[NullString]::Value) } else { [IO.File]::Move(($out + '.new'),$out) }
 } catch [IO.IOException] { } 
 Start-Sleep -Milliseconds 180
}
} finally { foreach ($file in @($out, ($out + '.new'))) { if ([IO.File]::Exists($file)) { [IO.File]::Delete($file) } } }
"""
@onready var sam: Sam = $"../Sam"
var _pid: int = -1
var _path: String = ""
var _cooldown: float = 6.0
var _elapsed: float = 0.0
var _poll: float = 0.0
var _last_good: float = 0.0
var _rect: Rect2i
var _screen: Rect2i
var _position: Vector2
var _destination: float = 0.0
var _sit_time: float = 0.0
var _sit_offset: float = 0.0
var _counted: bool = false
var _edge_walking: bool = false

func is_active() -> bool:
	return sam.state_machine.current_state in [State.WINDOW_FIND, State.WINDOW_WALK, State.WINDOW_SIT]

func update(delta: float, allowed: bool) -> bool:
	var enabled: bool = OS.get_name() == "Windows" and not Engine.is_embedded_in_editor() and DisplayServer.get_name() != "headless" and bool(SettingsManager.values["window_interactions_enabled"]) and bool(SettingsManager.values["movement_enabled"]) and bool(SettingsManager.values["always_on_top"])
	if not allowed or not enabled or SettingsManager.activity_rate("desktop") <= 0.0 or DisplayServer.mouse_get_button_state() != 0:
		if _pid > 0 or is_active():
			cancel()
		return false
	if not is_active():
		if _pid > 0:
			_cleanup()
		_cooldown = maxf(0.0, _cooldown - delta * SettingsManager.activity_rate("desktop"))
		if _cooldown <= 0.0 and sam.state_machine.current_state == State.IDLE and not sam.rig.has_rotated_bounds():
			_cooldown = randf_range(24.0, 40.0)
			return _start()
		return false
	_elapsed += delta
	if _pid <= 0 or _elapsed > 30.0 or ScreenManager.current_area(get_window(), sam.get_body_bounds_in_window()) != _screen:
		cancel()
		return true
	_poll -= delta
	if _poll <= 0.0:
		_poll = 0.18
		if not OS.is_process_running(_pid):
			cancel()
			return true
		var next_rect: Rect2i = _read_rect()
		if next_rect.has_area():
			if not _valid_rect(next_rect):
				cancel()
				return true
			if _rect.has_area() and Vector2(next_rect.position - _rect.position).length() > 250.0:
				cancel()
				return true
			if _rect.has_area() and _edge_walking:
				_destination += float(next_rect.position.x - _rect.position.x)
				_position += Vector2(next_rect.position - _rect.position)
			_rect = next_rect
			_last_good = _elapsed
		elif _elapsed - _last_good > (8.0 if sam.state_machine.current_state == State.WINDOW_FIND else 0.7):
			cancel()
			return true
	if sam.state_machine.current_state == State.WINDOW_FIND:
		if _rect.has_area():
			_position = Vector2(get_window().position)
			_destination = clampf(_position.x + sam.position.x, _left(), _right())
			sam.state_machine.set_state(State.WINDOW_WALK)
		return true
	if sam.state_machine.current_state == State.WINDOW_WALK:
		var bounds: Rect2 = sam.get_body_bounds_in_window()
		_destination = clampf(_destination, _left(), _right())
		var goal := Vector2(_destination - sam.position.x, float(_rect.position.y) - bounds.end.y)
		if _edge_walking:
			_position.y = goal.y
		sam.set_direction(goal.x - _position.x)
		_position = _position.move_toward(goal, 150.0 * delta)
		get_window().position = Vector2i(_position.round())
		if _position.distance_to(goal) < 1.0:
			if not _edge_walking:
				_edge_walking = true
				var edge: float = _right() if _right() - _destination >= _destination - _left() else _left()
				_destination = move_toward(_destination, edge, randf_range(130.0, 300.0))
			else:
				_sit_time = 0.0
				_sit_offset = _destination - float(_rect.position.x)
				sam.state_machine.set_state(State.WINDOW_SIT)
				sam.speech_bubble.say_auto("Nice view from here.")
				if not _counted:
					_counted = true
					StatisticsManager.increment("window_visits")
					StatisticsManager.save_progress()
	elif sam.state_machine.current_state == State.WINDOW_SIT:
		_sit_time += delta
		var bounds: Rect2 = sam.get_body_bounds_in_window()
		var hip: float = (sam.rig.get_node("Skeleton2D/Root/Hips") as Bone2D).global_position.y + 4.0 * sam.get_character_scale()
		var support: float = lerpf(bounds.end.y, hip, smoothstep(0.0, 0.22, _sit_time))
		_position = Vector2(clampf(float(_rect.position.x) + _sit_offset, _left(), _right()) - sam.position.x, float(_rect.position.y) - support)
		get_window().position = Vector2i(_position.round())
		if _sit_time >= 4.5:
			var host: Node = get_parent()
			_cleanup()
			sam.state_machine.set_state(State.IDLE)
			host.call("start_window_drop")
	return true

func _left() -> float:
	return float(maxi(_rect.position.x, _screen.position.x)) + 60.0 * sam.get_character_scale()

func _right() -> float:
	return float(mini(_rect.end.x, _screen.end.x)) - 60.0 * sam.get_character_scale()

func _valid_rect(rect: Rect2i) -> bool:
	var scale_factor: float = sam.get_character_scale()
	return rect.size.x >= 220 and rect.size.y >= 120 and rect.position.y >= _screen.position.y + ceili(190.0 * scale_factor) and rect.position.y < _screen.end.y - ceili(75.0 * scale_factor) and mini(rect.end.x, _screen.end.x) - maxi(rect.position.x, _screen.position.x) >= ceili(140.0 * scale_factor)

func _read_rect() -> Rect2i:
	if not FileAccess.file_exists(_path):
		return Rect2i()
	var parts: PackedStringArray = FileAccess.get_file_as_string(_path).strip_edges().split(",")
	if parts.size() != 4:
		return Rect2i()
	for part in parts:
		if not part.is_valid_int() or abs(int(part)) > 100000:
			return Rect2i()
	var a := Vector2i(int(parts[0]), int(parts[1]))
	var b := Vector2i(int(parts[2]), int(parts[3]))
	return Rect2i(a, b - a) if b.x > a.x and b.y > a.y else Rect2i()

func _start() -> bool:
	var exe: String = OS.get_environment("SystemRoot").path_join("System32/WindowsPowerShell/v1.0/powershell.exe")
	if not exe.is_absolute_path() or not FileAccess.file_exists(exe):
		return false
	_path = ProjectSettings.globalize_path("user://window_bounds_%d_%d.tmp" % [OS.get_process_id(), Time.get_ticks_usec()])
	var script: String = QUERY.replace("__PATH__", Marshalls.utf8_to_base64(_path)).replace("__PID__", str(OS.get_process_id()))
	_pid = OS.create_process(exe, PackedStringArray(["-NoProfile", "-NonInteractive", "-EncodedCommand", Marshalls.raw_to_base64(script.to_utf16_buffer())]), false)
	if _pid <= 0:
		_cleanup()
		return false
	_screen = ScreenManager.current_area(get_window(), sam.get_body_bounds_in_window())
	_rect = Rect2i()
	_elapsed = 0.0
	_last_good = 0.0
	_poll = 0.0
	_counted = false
	_edge_walking = false
	sam.state_machine.set_state(State.WINDOW_FIND)
	return true

func cancel() -> void:
	_cleanup()
	if is_active():
		sam.state_machine.set_state(State.IDLE)

func _cleanup() -> void:
	if _pid > 0 and OS.is_process_running(_pid):
		OS.kill(_pid)
	_pid = -1
	if not _path.is_empty():
		for file in [_path, _path + ".new"]:
			if FileAccess.file_exists(file):
				DirAccess.remove_absolute(file)
	_path = ""

func _exit_tree() -> void:
	_cleanup()
