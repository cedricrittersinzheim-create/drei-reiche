class_name Forest
extends RefCounted
## Lässt Bäume und Felder wachsen. Die Wartezeit hängt nur von Knoten und Takt ab,
## nicht von der Reihenfolge der Bearbeitung.

## Wuchsstufe eines erntereifen Felds.
const RIPE: int = 3

var _map: WorldMap
var _data: GameData
var _seed: int
## Takt -> Bäume, die dann eine Stufe wachsen.
var _due: Dictionary[int, PackedInt32Array] = {}


func _init(map: WorldMap, data: GameData, map_seed: int) -> void:
	_map = map
	_data = data
	_seed = map_seed


## Für neue Karten: Alle jungen Bäume beginnen zu wachsen.
func schedule_all(tick: int) -> void:
	for node: int in _map.grid.count:
		if _map.object_kind[node] == WorldMap.Obj.TREE:
			_schedule(node, tick)


## Nach dem Laden stehen die Zeitpunkte schon in der Karte.
func restore() -> void:
	for node: int in _map.grid.count:
		if _map.growth_tick[node] > 0:
			_enqueue(node, _map.growth_tick[node])


func plant(node: int, tick: int) -> void:
	var species: int = SimRng.hash3(_seed, node, 41) % _data.tree_species
	if _map.landscape == WorldMap.Landscape.RIVER and SimRng.hash3(_seed, node, 42) % 100 < _data.palm_percent:
		species = _data.palm_species()
	_map.set_object(node, WorldMap.Obj.TREE, species)
	_schedule(node, tick)


func sow(node: int, tick: int) -> void:
	_map.set_object(node, WorldMap.Obj.FIELD, 0)
	_schedule_field(node, tick)


## Ein reifes Feld, das niemand erntet, verdorrt.
func _schedule_field(node: int, tick: int) -> void:
	var wait: int = _data.field_wither
	if _map.object_data[node] < RIPE:
		wait = _data.field_growth_min + SimRng.hash3(_seed, node, tick) % (_data.field_growth_max - _data.field_growth_min + 1)
	_map.growth_tick[node] = tick + wait
	_enqueue(node, tick + wait)


func step(tick: int) -> void:
	if not _due.has(tick):
		return
	for node: int in _due[tick]:
		if _map.object_kind[node] == WorldMap.Obj.FIELD and _map.growth_tick[node] == tick:
			if _map.object_data[node] == RIPE:
				_map.clear_object(node)
			else:
				_map.set_object(node, WorldMap.Obj.FIELD, _map.object_data[node] + 1)
				_schedule_field(node, tick)
			continue
		# Der Baum kann inzwischen gefällt oder ersetzt worden sein.
		if _map.object_kind[node] != WorldMap.Obj.TREE or _map.growth_tick[node] != tick:
			continue
		_map.set_object(node, WorldMap.Obj.TREE, _map.object_data[node] + 16)
		_schedule(node, tick)
	_due.erase(tick)


func _schedule(node: int, tick: int) -> void:
	if _map.tree_stage(node) >= _data.tree_stages - 1:
		return
	var spread: int = _data.tree_growth_max - _data.tree_growth_min + 1
	var due: int = tick + _data.tree_growth_min + SimRng.hash3(_seed, node, tick) % spread
	_map.growth_tick[node] = due
	_enqueue(node, due)


func _enqueue(node: int, due: int) -> void:
	if not _due.has(due):
		_due[due] = PackedInt32Array()
	_due[due].append(node)
