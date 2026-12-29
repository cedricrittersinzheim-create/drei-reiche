class_name UserSettings
extends RefCounted
## Vorlieben des Spielers, unabhängig von Spielständen. Lautstärken in Prozent.

signal changed

## Für Tests umstellbar.
static var path: String = "user://einstellungen.cfg"

var effects: int = 80:
	set(value):
		effects = clampi(value, 0, 100)
		changed.emit()
var music: int = 50:
	set(value):
		music = clampi(value, 0, 100)
		changed.emit()


static func load_or_default() -> UserSettings:
	var result: UserSettings = UserSettings.new()
	var file: ConfigFile = ConfigFile.new()
	# Fehlt die Datei oder ist sie unlesbar, gelten die Vorgaben.
	if file.load(path) != OK:
		return result
	result.effects = _percent(file.get_value("ton", "effekte", result.effects), result.effects)
	result.music = _percent(file.get_value("ton", "musik", result.music), result.music)
	return result


static func _percent(value: Variant, fallback: int) -> int:
	return value if value is int else fallback


func save() -> void:
	var file: ConfigFile = ConfigFile.new()
	file.set_value("ton", "effekte", effects)
	file.set_value("ton", "musik", music)
	if file.save(path) != OK:
		push_warning("Einstellungen konnten nicht gespeichert werden.")
