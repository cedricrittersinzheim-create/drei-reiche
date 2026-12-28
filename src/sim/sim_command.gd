class_name SimCommand
extends RefCounted
## Einzige Möglichkeit, von außen in die Simulation einzugreifen.
## Spieler und KI verwenden dieselben Befehle.

enum Kind { PLACE_FLAG, PLACE_BUILDING, DEMOLISH, DEV_ADD_SCOUT, DEV_REMOVE_SCOUTS }

var kind: int
var player: int
var node: int
var building: StringName


static func create(command_kind: int, by_player: int, at_node: int = 0, type: StringName = &"") -> SimCommand:
	var command: SimCommand = SimCommand.new()
	command.kind = command_kind
	command.player = by_player
	command.node = at_node
	command.building = type
	return command


func to_array() -> Array:
	return [kind, player, node, String(building)]


static func from_array(source: Array) -> SimCommand:
	return create(source[0], source[1], source[2], StringName(str(source[3])))
