extends Node
class_name SamDesktopController

# Read-only desktop icon lookup via Windows UI Automation, in a separate process.
# Only an explicitly allowed folder name is searched. No synthetic mouse clicks.
const State = SamStateMachine.State
const LOOKUP_TIMEOUT: float = 25.0
const QUERY_SCRIPT: String = """
$ErrorActionPreference = 'Stop'
$resultPath = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('__RESULT__'))
$name = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('__NAME__'))
function Write-Result([string]$value) {
    [IO.File]::WriteAllText($resultPath, $value, [Text.UTF8Encoding]::new($false))
}
try {
    Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, WindowsBase
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
public static class SamDesktopNative {
    private delegate bool EnumProc(IntPtr hwnd, IntPtr param);
	[DllImport("user32.dll")]
    private static extern bool EnumWindows(EnumProc callback, IntPtr param);
	[DllImport("user32.dll")]
    private static extern bool EnumChildWindows(IntPtr parent, EnumProc callback, IntPtr param);
	[DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetClassName(IntPtr hwnd, StringBuilder name, int maxCount);
	[DllImport("user32.dll")]
    private static extern bool IsWindowVisible(IntPtr hwnd);
    private static string Kind(IntPtr hwnd) {
        var name = new StringBuilder(256);
        GetClassName(hwnd, name, name.Capacity);
        return name.ToString();
    }
    public static IntPtr[] FindDesktopViews() {
        var views = new HashSet<IntPtr>();
        EnumWindows(delegate(IntPtr host, IntPtr ignored) {
            string kind = Kind(host);
			if (kind != "Progman" && kind != "WorkerW") return true;
            EnumChildWindows(host, delegate(IntPtr child, IntPtr unused) {
				if (Kind(child) == "SHELLDLL_DefView" && IsWindowVisible(child))
                    views.Add(child);
                return true;
            }, IntPtr.Zero);
            return true;
        }, IntPtr.Zero);
        var output = new IntPtr[views.Count];
        views.CopyTo(output);
        return output;
    }
    public static IntPtr[] FindIconLists(IntPtr view) {
        var lists = new HashSet<IntPtr>();
        EnumChildWindows(view, delegate(IntPtr child, IntPtr unused) {
			if (Kind(child) == "SysListView32" && IsWindowVisible(child))
                lists.Add(child);
            return true;
        }, IntPtr.Zero);
        var output = new IntPtr[lists.Count];
        lists.CopyTo(output);
        return output;
    }
}
'@
    $views = @([SamDesktopNative]::FindDesktopViews())
    if ($views.Count -eq 0) {
        Write-Result 'ERROR: no visible SHELLDLL_DefView under Progman/WorkerW (check Show desktop icons)'
        exit 2
    }
    $handles = @()
    $listCount = 0
    foreach ($view in $views) {
        $lists = @([SamDesktopNative]::FindIconLists($view))
        $listCount += $lists.Count
        # Some shell providers expose the items directly under the desktop view.
        if ($lists.Count -eq 0) { $lists = @($view) }
        foreach ($list in $lists) {
            if ($handles -notcontains $list) { $handles += $list }
        }
    }
    # First try UIA by exact name, without requiring the ListItem control type.
    $ae = [System.Windows.Automation.AutomationElement]
    $desc = [System.Windows.Automation.TreeScope]::Descendants
    $nameCondition = [System.Windows.Automation.PropertyCondition]::new($ae::NameProperty, $name, [System.Windows.Automation.PropertyConditionFlags]::IgnoreCase)
    $rects = @()
    $uiaCount = 0
    $uiaError = ''
    foreach ($handle in $handles) {
        try {
            $root = $ae::FromHandle($handle)
            $items = $root.FindAll($desc, $nameCondition)
            foreach ($item in $items) {
                $uiaCount++
                $r = $item.Current.BoundingRectangle
                if ($item.Current.IsOffscreen -or $r.IsEmpty -or $r.Width -le 0 -or $r.Height -le 0) { continue }
                $line = '{0},{1},{2},{3}' -f [int]$r.X,[int]$r.Y,[int]$r.Width,[int]$r.Height
                if ($rects -notcontains $line) { $rects += $line }
            }
        } catch { $uiaError = $_.Exception.Message }
    }
    # The classic SysListView32 may expose its icons through MSAA instead.
    # Use read-only accessibility calls, without process-memory access.
    if ($uiaCount -eq 0) {
        Add-Type -AssemblyName Accessibility
        $accessibilityAssembly = [Accessibility.IAccessible].Assembly.Location
        Add-Type -ReferencedAssemblies @('System.dll', $accessibilityAssembly) -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using Accessibility;
public static class SamDesktopAccessible {
	[DllImport("oleacc.dll")]
    private static extern int AccessibleObjectFromWindow(IntPtr hwnd, uint objectId,
        ref Guid iid, [MarshalAs(UnmanagedType.Interface)] out IAccessible accessible);
	[DllImport("oleacc.dll")]
    private static extern int AccessibleChildren(IAccessible container, int start,
        int count, [Out, MarshalAs(UnmanagedType.LPArray, SizeParamIndex=2, ArraySubType=UnmanagedType.Struct)] object[] children,
        out int obtained);
    public static string[] Find(IntPtr hwnd, string wanted) {
		Guid iid = new Guid("618736E0-3C3D-11CF-810C-00AA00389B71");
        IAccessible root;
        int hr = AccessibleObjectFromWindow(hwnd, unchecked((uint)-4), ref iid, out root);
		if (hr < 0 || root == null) return new string[] {"ERROR: MSAA object HRESULT=" + hr};
        int count = root.accChildCount;
		if (count < 0 || count > 4096) return new string[] {"ERROR: MSAA unsupported child count=" + count};
        var children = new object[count];
        int obtained = 0;
        if (count > 0) {
            hr = AccessibleChildren(root, 0, count, children, out obtained);
			if (hr < 0 || obtained != count) return new string[] {"ERROR: MSAA children HRESULT=" + hr + "; obtained=" + obtained + "/" + count};
        }
        var result = new List<string>();
        int matches = 0, errors = 0;
        for (int i = 0; i < obtained; i++) {
            try {
                IAccessible item = children[i] as IAccessible;
                object child = item != null ? (object)0 : children[i];
                if (item == null) item = root;
                if (!(child is int)) { errors++; continue; }
                if (!String.Equals(item.accName[child], wanted, StringComparison.OrdinalIgnoreCase)) continue;
                matches++;
                int state = Convert.ToInt32(item.accState[child]);
                if ((state & (0x8000 | 0x10000)) != 0) continue;
                int x, y, w, h;
                item.accLocation(out x, out y, out w, out h, child);
				if (w > 0 && h > 0) result.Add(String.Format("{0},{1},{2},{3}", x, y, w, h));
            } catch { errors++; }
        }
		result.Insert(0, "MSAA children=" + obtained + "; matches=" + matches + "; errors=" + errors);
        if (errors > 0 || matches != 1 || result.Count != 2) {
            return new string[] {result[0]};
        }
        return result.ToArray();
    }
}
'@
        $msaaStats = @()
        $msaaFailures = 0
        foreach ($handle in $handles) {
            try {
                $answer = @([SamDesktopAccessible]::Find($handle, $name))
                $msaaStats += $answer[0]
                if ($answer.Count -eq 2) { $rects += $answer[1] }
                elseif ($answer[0] -notmatch '^MSAA children=\\d+; matches=0; errors=0$') { $msaaFailures++ }
            } catch { $msaaStats += $_.Exception.Message; $msaaFailures++ }
        }
        if ($rects.Count -ne 1 -or $msaaFailures -ne 0) {
            Write-Result ('ERROR: UIA matches=' + $uiaCount + '; MSAA: ' + ($msaaStats -join ' | ') + '; UIA error=' + $uiaError)
            exit 2
        }
    } elseif ($uiaCount -ne 1 -or $rects.Count -ne 1 -or $uiaError) {
        Write-Result ('ERROR: UIA matches=' + $uiaCount + '; visible rectangles=' + $rects.Count + '; UIA error=' + $uiaError)
        exit 2
    }
    Write-Result $rects[0]
    exit 0
} catch {
    Write-Result ('ERROR: PowerShell/UIA: ' + $_.Exception.Message + '; line=' + $_.InvocationInfo.ScriptLineNumber)
    exit 3
}
"""

@export_range(2.0, 120.0, 1.0) var first_visit_delay: float = 15.0
@export_range(2.0, 120.0, 1.0) var retry_delay: float = 30.0
@export var visit_speed: float = 160.0
@onready var sam: Sam = $"../Sam"

var _countdown: float = 0.0
var _visited: bool = false
var _folder_name: String = ""
var _pid: int = -1
var _result_path: String = ""
var _elapsed: float = 0.0
var _lookup_poll: float = 0.0
var _destination: Vector2
var _position_float: Vector2
var _screen: Rect2i
var _walk_timeout: float = 0.0
var _was_enabled: bool = false


func is_active() -> bool:
	return sam.state_machine.current_state in [State.FIND_FOLDER, State.WALK_TO_FOLDER, State.OPEN_FOLDER]


func update(delta: float, allowed: bool) -> bool:
	var enabled: bool = SettingsManager.desktop_folder_open_enabled and bool(SettingsManager.values["movement_enabled"]) and OS.get_name() == "Windows"
	if enabled and not _was_enabled:
		_countdown = first_visit_delay
	_was_enabled = enabled
	if not allowed or not enabled or SettingsManager.activity_rate("desktop") <= 0.0:
		if is_active() or _pid > 0:
			cancel()
		return false
	if is_active():
		if _folder_name != str(SettingsManager.values["desktop_folder_name"]) or DesktopManager.get_allowed_folder(_folder_name).is_empty():
			cancel()
			return true
		_elapsed += delta
		match sam.state_machine.current_state:
			State.FIND_FOLDER:
				_lookup_poll -= delta
				if _lookup_poll <= 0.0:
					_lookup_poll = 0.15
					_poll_lookup()
			State.WALK_TO_FOLDER:
				_walk(delta)
			State.OPEN_FOLDER:
				if _elapsed >= 1.2:
					# One opening attempt per session, even on failure.
					_visited = true
					var success: bool = DesktopManager.open_allowed_folder(_folder_name)
					cancel()
					if success:
						sam.speech_bubble.say_auto("Investigation complete!")
						print("[Desktop] Folder opened")
		return true
	if _pid > 0:
		_cleanup_lookup()
	if _visited:
		return false
	_countdown = maxf(0.0, _countdown - delta * SettingsManager.activity_rate("desktop"))
	if _countdown > 0.0 or sam.state_machine.current_state != State.IDLE:
		return false
	_countdown = retry_delay
	_folder_name = str(SettingsManager.values["desktop_folder_name"])
	if DesktopManager.get_allowed_folder(_folder_name).is_empty():
		return false
	return _start_lookup()


func _start_lookup() -> bool:
	var powershell: String = OS.get_environment("SystemRoot").path_join("System32/WindowsPowerShell/v1.0/powershell.exe")
	if not powershell.is_absolute_path() or not FileAccess.file_exists(powershell):
		print("[Desktop] Windows PowerShell unavailable")
		return false
	_result_path = ProjectSettings.globalize_path("user://desktop_icon_%d_%d.tmp" % [OS.get_process_id(), Time.get_ticks_usec()])
	var script: String = QUERY_SCRIPT.replace("__NAME__", Marshalls.utf8_to_base64(_folder_name)).replace("__RESULT__", Marshalls.utf8_to_base64(_result_path))
	# -EncodedCommand requires UTF-16LE. Only a fixed read-only query is executed;
	# the folder name and output path are encoded as data, not executable input.
	var command: String = Marshalls.raw_to_base64(script.to_utf16_buffer())
	_pid = OS.create_process(powershell, PackedStringArray(["-NoProfile", "-NonInteractive", "-MTA", "-EncodedCommand", command]), false)
	if _pid <= 0:
		_cleanup_lookup()
		print("[Desktop] Unable to start icon lookup")
		return false
	_elapsed = 0.0
	_lookup_poll = 0.0
	sam.state_machine.set_state(State.FIND_FOLDER)
	print("[Desktop] Looking for allowed folder icon: ", _folder_name)
	return true


func _poll_lookup() -> void:
	if _pid <= 0:
		cancel()
		return
	if OS.is_process_running(_pid):
		if _elapsed > LOOKUP_TIMEOUT:
			print("[Desktop] Icon lookup timed out")
			cancel()
		return
	var exit_code: int = OS.get_process_exit_code(_pid)
	_pid = -1
	var result: String = ""
	if FileAccess.file_exists(_result_path):
		result = FileAccess.get_file_as_string(_result_path).strip_edges()
	_cleanup_lookup()
	if result.begins_with("ERROR:"):
		print("[Desktop] ", result)
		cancel()
		return
	if result.is_empty():
		print("[Desktop] Lookup returned no result; PowerShell exit code: ", exit_code)
		cancel()
		return
	var parts: PackedStringArray = result.split(",")
	if parts.size() != 4:
		print("[Desktop] Unexpected lookup response; exit code: ", exit_code)
		cancel()
		return
	for part in parts:
		if not part.is_valid_int():
			print("[Desktop] Invalid icon coordinates")
			cancel()
			return
	var rect := Rect2i(int(parts[0]), int(parts[1]), int(parts[2]), int(parts[3]))
	_screen = ScreenManager.current_area(get_window(), sam.get_body_bounds_in_window())
	if ScreenManager.enabled():
		_screen = ScreenManager.area_at(Vector2(rect.get_center()))
	if rect.size.x <= 0 or rect.size.y <= 0 or not _screen.has_point(rect.get_center()):
		print("[Desktop] Icon outside current screen; skipping")
		cancel()
		return
	_position_float = Vector2(get_window().position)
	# Try every side, allowing the perpendicular coordinate to be clamped.
	# This matters for icons on the first row or at a screen edge.
	var character_bounds: Rect2 = _character_bounds()
	var center: Vector2 = Vector2(rect.get_center())
	var horizontal_offset: float = float(rect.size.x) / 2.0 + character_bounds.size.x / 2.0 + 8.0
	var vertical_offset: float = float(rect.size.y) / 2.0 + character_bounds.size.y / 2.0 + 8.0
	var offsets: Array[Vector2] = [Vector2(-horizontal_offset, 0), Vector2(horizontal_offset, 0), Vector2(0, -vertical_offset), Vector2(0, vertical_offset)]
	var icon_bounds: Rect2 = Rect2(rect).grow(4.0)
	var best_distance: float = INF
	for offset in offsets:
		var candidate: Vector2 = _clamp(center + offset - character_bounds.get_center(), character_bounds)
		var placed := Rect2(candidate + character_bounds.position, character_bounds.size)
		if placed.intersects(icon_bounds) or ScreenManager.destination(_position_float, candidate, character_bounds, _screen).distance_to(candidate) > 1.0:
			continue
		var distance: float = _position_float.distance_to(candidate)
		if distance < best_distance:
			best_distance = distance
			_destination = candidate
	if best_distance == INF:
		print("[Desktop] No space beside icon; skipping")
		cancel()
		return
	_walk_timeout = _position_float.distance_to(_destination) / maxf(visit_speed, 1.0) * (2.5 if ScreenManager.enabled() else 1.0) + 3.0
	_elapsed = 0.0
	sam.state_machine.set_state(State.WALK_TO_FOLDER)
	print("[Desktop] Walking to folder icon: ", rect)


func _character_bounds() -> Rect2:
	return sam.get_body_bounds_in_window()


func _clamp(point: Vector2, bounds: Rect2) -> Vector2:
	var minimum: Vector2 = Vector2(_screen.position) - bounds.position
	var maximum: Vector2 = Vector2(_screen.end) - bounds.end
	return Vector2(clampf(point.x, minimum.x, maxf(minimum.x, maximum.x)), clampf(point.y, minimum.y, maxf(minimum.y, maximum.y)))


func _walk(delta: float) -> void:
	if _elapsed > _walk_timeout or (not ScreenManager.enabled() and ScreenManager.current_area(get_window(), sam.get_body_bounds_in_window()) != _screen):
		cancel()
		return
	var old: Vector2 = _position_float
	if ScreenManager.enabled():
		_position_float = ScreenManager.walk_step(_position_float, _destination, maxf(visit_speed, 1.0) * delta, _character_bounds(), _screen)
	else:
		_position_float = _position_float.move_toward(_destination, maxf(visit_speed, 1.0) * delta)
	sam.set_direction((_position_float - old).x if ScreenManager.enabled() else _destination.x - old.x)
	get_window().position = Vector2i(_position_float.round())
	if _position_float.distance_to(_destination) < 1.0:
		_elapsed = 0.0
		sam.state_machine.set_state(State.OPEN_FOLDER)


func cancel() -> void:
	_cleanup_lookup()
	_countdown = retry_delay
	if is_active():
		sam.speech_bubble._on_speech_timer_timeout()
		sam.state_machine.set_state(State.IDLE)


func _cleanup_lookup() -> void:
	if _pid > 0 and OS.is_process_running(_pid):
		OS.kill(_pid)
	_pid = -1
	if not _result_path.is_empty() and FileAccess.file_exists(_result_path):
		DirAccess.remove_absolute(_result_path)
	_result_path = ""


func _exit_tree() -> void:
	_cleanup_lookup()
