class_name PlayerSettings
extends RefCounted
## Wirtschaftsvorgaben eines Spielers.

const NO_LIMIT: int = -1

var data: GameData
## Warenart -> Bestand, ab dem Betriebe pausieren.
var limits: PackedInt32Array = PackedInt32Array()
## Warenart -> gewünschter Werkzeugvorrat.
var tool_targets: PackedInt32Array = PackedInt32Array()
## "ware:gebäude" -> Anteil, nur wo er vom Standard abweicht.
var shares: Dictionary[String, int] = {}


## Besatzung an der Grenze und im Hinterland, 0 = ein Mann bis max_level = voll.
var border_level: int
var interior_level: int
## So viele freie Siedler bleiben je Lager vom Militär verschont.
var reserve: int
## So viele Schiffe sollen fahren; so lange bauen die Werften.
var ships: int


func _init(game_data: GameData) -> void:
	data = game_data
	limits.resize(data.wares.size())
	limits.fill(NO_LIMIT)
	tool_targets.resize(data.wares.size())
	border_level = data.border_level
	interior_level = data.interior_level
	reserve = data.reserve
	ships = data.default_ships


func share(type: int, consumer: StringName) -> int:
	return shares.get(_key(type, consumer), data.default_share)


func set_share(type: int, consumer: StringName, value: int) -> void:
	shares[_key(type, consumer)] = clampi(value, 0, data.max_share)


func _key(type: int, consumer: StringName) -> String:
	return "%s:%s" % [data.wares[type].id, consumer]


func to_array() -> Array:
	return [limits, tool_targets, shares, border_level, interior_level, reserve, ships]


static func from_array(game_data: GameData, source: Array) -> PlayerSettings:
	var settings: PlayerSettings = PlayerSettings.new(game_data)
	settings.limits = source[0]
	settings.tool_targets = source[1]
	settings.shares.assign(source[2])
	settings.border_level = source[3]
	settings.interior_level = source[4]
	settings.reserve = source[5]
	settings.ships = source[6]
	return settings
