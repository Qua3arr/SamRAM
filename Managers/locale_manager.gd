extends Node

signal language_changed
var language: String = "en"

func _ready() -> void:
	# Godot imports and registers the CSV translations via project.godot.
	# Read only the saved language before SystemManager can show an OS alert.
	var config := ConfigFile.new()
	var saved: String = "en"
	if config.load("user://settings.cfg") == OK:
		saved = str(config.get_value("Settings", "language", "en"))
	set_language(saved)

func set_language(value: String) -> void:
	var next: String = "ru" if value == "ru" else "en"
	var changed: bool = language != next
	language = next
	if TranslationServer.get_locale() != language:
		TranslationServer.set_locale(language)
	if changed:
		language_changed.emit()

func text(source: String) -> String:
	return String(TranslationServer.translate(source)) if not source.is_empty() else ""
