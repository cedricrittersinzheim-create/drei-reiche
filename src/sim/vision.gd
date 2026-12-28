class_name Vision
extends RefCounted
## Nebel des Krieges für einen Spieler.
## Jede Sichtquelle erhöht einen Zähler je Knoten; so bleibt überlappende
## Sicht erhalten, wenn eine Quelle wegfällt.

enum State { UNKNOWN, EXPLORED, VISIBLE }

var grid: HexGrid
var explored: PackedByteArray
var changed: Dictionary[int, bool] = {}
## Quellenkennung -> [Knoten, Radius]
var sources: Dictionary[int, Vector2i] = {}

## Was zuletzt auf erkundeten, gerade unsichtbaren Knoten stand: Besitzer,
## Bauwerk, dessen Aussehen und Straßenrichtungen. Siehe GameSim.
var known_owner: PackedByteArray
var known_kind: PackedByteArray
var known_look: PackedByteArray
var known_road: PackedByteArray
## Knoten, die in diesem Takt außer Sicht gerieten.
var forgotten: Dictionary[int, bool] = {}

var _seen_by: PackedInt32Array


func _init(hex_grid: HexGrid) -> void:
	grid = hex_grid
	explored = PackedByteArray()
	explored.resize(grid.count)
	_seen_by = PackedInt32Array()
	_seen_by.resize(grid.count)
	known_owner = PackedByteArray()
	known_owner.resize(grid.count)
	known_owner.fill(WorldMap.NO_OWNER)
	known_kind = PackedByteArray()
	known_kind.resize(grid.count)
	known_look = known_kind.duplicate()
	known_road = known_kind.duplicate()


func state_of(node: int) -> int:
	if _seen_by[node] > 0:
		return State.VISIBLE
	return State.EXPLORED if explored[node] == 1 else State.UNKNOWN


func sees(node: int) -> bool:
	return _seen_by[node] > 0


func add_source(id: int, node: int, radius: int) -> void:
	assert(not sources.has(id))
	sources[id] = Vector2i(node, radius)
	for near: int in grid.nodes_in_radius(node, radius):
		_seen_by[near] += 1
		explored[near] = 1
		changed[near] = true


func remove_source(id: int) -> void:
	if not sources.has(id):
		return
	var source: Vector2i = sources[id]
	sources.erase(id)
	for near: int in grid.nodes_in_radius(source.x, source.y):
		_seen_by[near] -= 1
		if _seen_by[near] == 0:
			forgotten[near] = true
		changed[near] = true


func to_dict() -> Dictionary:
	var list: PackedInt32Array = PackedInt32Array()
	for id: int in sources:
		list.append_array([id, sources[id].x, sources[id].y])
	return {"explored": explored, "sources": list, "known_owner": known_owner, "known_kind": known_kind,
		"known_look": known_look, "known_road": known_road}


static func from_dict(hex_grid: HexGrid, source: Dictionary) -> Vision:
	var vision: Vision = Vision.new(hex_grid)
	var list: PackedInt32Array = source["sources"]
	for i: int in range(0, list.size(), 3):
		vision.add_source(list[i], list[i + 1], list[i + 2])
	vision.explored = source["explored"]
	vision.known_owner = source["known_owner"]
	vision.known_kind = source["known_kind"]
	vision.known_look = source["known_look"]
	vision.known_road = source["known_road"]
	return vision
