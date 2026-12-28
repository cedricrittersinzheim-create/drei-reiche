class_name Building
extends RefCounted
## Ein Gebäude auf der Karte. In M1 ist es stets eine abgesteckte Baustelle.

var id: int
var type: StringName
var node: int
var player: int


static func create(new_id: int, new_type: StringName, at_node: int, for_player: int) -> Building:
	var building: Building = Building.new()
	building.id = new_id
	building.type = new_type
	building.node = at_node
	building.player = for_player
	return building


func to_array() -> Array:
	return [id, String(type), node, player]


static func from_array(source: Array) -> Building:
	return create(source[0], StringName(str(source[1])), source[2], source[3])
