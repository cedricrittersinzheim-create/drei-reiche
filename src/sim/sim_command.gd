class_name SimCommand
extends RefCounted
## Einzige Möglichkeit, von außen in die Simulation einzugreifen.
## Spieler und KI verwenden dieselben Befehle.

enum Kind { PLACE_FLAG, PLACE_BUILDING, DEMOLISH, DEV_ADD_SCOUT, DEV_REMOVE_SCOUTS,
	BUILD_ROAD, SET_TRANSPORT_RANK, DEV_SET_SOURCE, DEV_SET_SINK, DEV_CLEAR_DEPOT,
	SEND_GEOLOGIST, SET_STOCK_LIMIT, SET_TOOL_TARGET, SET_SHARE,
	ATTACK, SET_COINS, SET_MILITARY,
	SET_SHIPS, SETTLE, EXPLORE_SEA, CANCEL_VOYAGE, RAID }

var kind: int
var player: int
var node: int
## Kennung eines Gebäudes oder einer Ware, je nach Befehl. SET_SHARE: "ware:gebäude".
var building: StringName
## BUILD_ROAD: alle Knoten von der ersten bis zur letzten Flagge.
var path: PackedInt32Array = PackedInt32Array()
## BUILD_ROAD: 1 = Flaggen entlang der Straße. SET_TRANSPORT_RANK: neuer Rang, 0 = zuerst.
## SET_STOCK_LIMIT: Obergrenze, -1 = keine. SET_TOOL_TARGET, SET_SHARE: gewünschter Wert.
## ATTACK: Zahl der Soldaten. SET_COINS: 1 = Münzen annehmen.
## SET_SHIPS: gewünschte Zahl der Schiffe. SETTLE: node ist der Bauplatz.
## EXPLORE_SEA, CANCEL_VOYAGE: node ist der Hafen. RAID: Zahl der Soldaten.
## SET_MILITARY: Wert zur Vorgabe "border", "interior" oder "reserve".
var value: int = 0


static func create(command_kind: int, by_player: int, at_node: int = 0, type: StringName = &"") -> SimCommand:
	var command: SimCommand = SimCommand.new()
	command.kind = command_kind
	command.player = by_player
	command.node = at_node
	command.building = type
	return command


static func road(by_player: int, along: PackedInt32Array, with_flags: bool = false) -> SimCommand:
	var command: SimCommand = create(Kind.BUILD_ROAD, by_player, along[0] if not along.is_empty() else 0)
	command.path = along
	command.value = 1 if with_flags else 0
	return command


static func transport_rank(by_player: int, ware: StringName, rank: int) -> SimCommand:
	var command: SimCommand = create(Kind.SET_TRANSPORT_RANK, by_player, 0, ware)
	command.value = rank
	return command


static func setting(command_kind: int, by_player: int, id: StringName, new_value: int) -> SimCommand:
	var command: SimCommand = create(command_kind, by_player, 0, id)
	command.value = new_value
	return command


static func at_house(command_kind: int, by_player: int, at_node: int, new_value: int) -> SimCommand:
	var command: SimCommand = create(command_kind, by_player, at_node)
	command.value = new_value
	return command


func to_array() -> Array:
	return [kind, player, node, String(building), path, value]


static func from_array(source: Array) -> SimCommand:
	var command: SimCommand = create(source[0], source[1], source[2], StringName(str(source[3])))
	command.path = source[4]
	command.value = source[5]
	return command
