class_name VisualConfig
extends RefCounted
## Farben der Darstellung aus data/visuals.json. Ohne Einfluss auf Spielregeln.

var terrain_colors: PackedColorArray = PackedColorArray()
var player_colors: PackedColorArray = PackedColorArray()
var errors: PackedStringArray = PackedStringArray()


static func load_default() -> VisualConfig:
	var config: VisualConfig = VisualConfig.new()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/visuals.json"))
	var source: Dictionary = parsed if parsed is Dictionary else {}
	var terrain: Dictionary = source.get("terrain_colors", {})
	for id: String in GameData.TERRAIN_IDS:
		config.terrain_colors.append(config._color(terrain.get(id), "terrain_colors." + id))
	for value: Variant in source.get("player_colors", []):
		config.player_colors.append(config._color(value, "player_colors"))
	if config.player_colors.size() < 4:
		config.errors.append("visuals.player_colors: Vier Spielerfarben nötig.")
	return config


func _color(value: Variant, path: String) -> Color:
	if value is String and Color.html_is_valid(str(value)):
		return Color.html(str(value))
	errors.append("visuals.%s: Ungültige Farbe." % path)
	return Color.MAGENTA
