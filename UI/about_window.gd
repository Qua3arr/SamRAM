extends Window
class_name SamAboutWindow

signal back_requested

var _repository: String = ""

func _ready() -> void:
	LocaleManager.language_changed.connect(_refresh_locale)
	_refresh_locale()

func open_about() -> void:
	_refresh_locale()
	popup_centered()

func _metadata(key: String) -> String:
	var value: String = str(ProjectSettings.get_setting("samram/about/" + key, "")).strip_edges()
	return value if not value.is_empty() else LocaleManager.text("Not specified")

func _refresh_locale() -> void:
	title = LocaleManager.text("About SamRAM")
	%Version.text = LocaleManager.text("Version %s (development)") % str(ProjectSettings.get_setting("application/config/version", "0.9.0"))
	%Author.text = LocaleManager.text("Author: %s") % _metadata("author")
	%License.text = LocaleManager.text("Project license: %s") % _metadata("license")
	%Engine.text = LocaleManager.text("Engine: Godot %s (MIT)") % str(Engine.get_version_info().get("string", "4.x"))
	_repository = str(ProjectSettings.get_setting("samram/about/repository", "")).strip_edges()
	# Only the project owner's explicit HTTPS GitHub link is used.
	%Repository.disabled = not _repository.begins_with("https://github.com/") or _repository.length() <= "https://github.com/".length()
	%Repository.tooltip_text = LocaleManager.text("Repository link has not been configured.") if %Repository.disabled else _repository

func _on_repository_pressed() -> void:
	if not %Repository.disabled:
		OS.shell_open(_repository)

func _on_engine_license_pressed() -> void:
	OS.shell_open("https://godotengine.org/license/")

func _on_close_requested() -> void:
	hide()

func _on_back_pressed() -> void:
	back_requested.emit()
