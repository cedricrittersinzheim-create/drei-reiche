class_name Wildlife
extends RefCounted
## Wild zieht umher und wird vom Jäger erlegt. Neue Tiere wandern zu,
## solange es weniger gibt, als die Karte trägt. Fische vermehren sich.

const SPAWN_ATTEMPTS: int = 12


class Animal:
	extends RefCounted
	var id: int
	var node: int
	## Nächster Knoten; gleich node, wenn es steht.
	var next: int
	var progress: int = 0
	var rest: int = 0
	## Siedler, der es verfolgt; so lange grast es am Ort.
	var hunter: int = 0

	func to_array() -> Array:
		return [id, node, next, progress, rest, hunter]


var animals: Dictionary[int, Animal] = {}
var next_id: int = 1

var _rules: RoadRules
var _map: WorldMap
var _data: GameData
var _seed: int
## Takt innerhalb der Wuchszeit -> Fischgründe, die dann nachwachsen.
var _shoals: Dictionary[int, PackedInt32Array] = {}


func _init(rules: RoadRules, map_seed: int) -> void:
	_rules = rules
	_map = rules.map
	_data = rules.data
	_seed = map_seed
	for node: int in _map.grid.count:
		if _map.deposit_kind(node) == WorldMap.Deposit.FISH:
			var turn: int = SimRng.hash3(_seed, 54, node) % _data.fish_growth
			if not _shoals.has(turn):
				_shoals[turn] = PackedInt32Array()
			_shoals[turn].append(node)


func capacity() -> int:
	return _map.grid.count / _data.nodes_per_animal


func populate() -> void:
	for i: int in capacity():
		_spawn(i)


func step(tick: int, settlers: Dictionary[int, Settler]) -> void:
	if tick % _data.animal_return == 0 and animals.size() < capacity():
		_spawn(tick)
	for node: int in _shoals.get(tick % _data.fish_growth, PackedInt32Array()):
		if _map.deposit_amount(node) < _data.fish_max:
			_map.set_deposit(node, WorldMap.Deposit.FISH, _map.deposit_amount(node) + 1)
	for animal: Animal in animals.values():
		if animal.hunter != 0 and (not settlers.has(animal.hunter) or settlers[animal.hunter].prey != animal.id):
			animal.hunter = 0
		if animal.next != animal.node:
			animal.progress += 1
			if animal.progress >= _rules.step_ticks(animal.node, animal.next):
				animal.node = animal.next
				animal.progress = 0
				animal.rest = SimRng.hash3(_seed + animal.id, 51, tick) % _data.animal_rest
		elif animal.rest > 0:
			animal.rest -= 1
		elif animal.hunter == 0:
			_wander(animal, tick)


func _wander(animal: Animal, tick: int) -> void:
	var dir: int = SimRng.hash3(_seed + animal.id, 52, tick) % HexGrid.DIR_COUNT
	var next: int = _map.grid.neighbor(animal.node, dir)
	if next != HexGrid.NONE and _is_wild(next) and _rules.can_step(animal.node, dir):
		animal.next = next
	else:
		animal.rest = 10


func _is_wild(node: int) -> bool:
	return not _map.grid.is_edge(node) and _map.object_kind[node] in [WorldMap.Obj.NONE, WorldMap.Obj.TREE, WorldMap.Obj.FIELD, WorldMap.Obj.ROAD]


## Erscheint im Wald, möglichst außerhalb fremder Gebiete.
func _spawn(salt: int) -> void:
	for i: int in SPAWN_ATTEMPTS:
		var node: int = SimRng.hash3(_seed, salt, 53 + i) % _map.grid.count
		if _is_wild(node) and _map.is_surrounded_by(node, WorldMap.Terrain.FOREST) and (_map.owner[node] == WorldMap.NO_OWNER or i > SPAWN_ATTEMPTS / 2):
			var animal: Animal = Animal.new()
			animal.id = next_id
			animal.node = node
			animal.next = node
			next_id += 1
			animals[animal.id] = animal
			return


## Nächstes freies Tier im Umkreis oder null.
func nearest(center: int, radius: int) -> Animal:
	var best: Animal = null
	for animal: Animal in animals.values():
		var away: int = _map.grid.distance(center, animal.next)
		if animal.hunter == 0 and away <= radius and (best == null or away < _map.grid.distance(center, best.next)):
			best = animal
	return best


func to_dict() -> Dictionary:
	var list: Array[Array] = []
	for animal: Animal in animals.values():
		list.append(animal.to_array())
	return {"animals": list, "next_id": next_id}


func restore(source: Dictionary) -> void:
	next_id = source["next_id"]
	for entry: Array in source["animals"]:
		var animal: Animal = Animal.new()
		animal.id = entry[0]
		animal.node = entry[1]
		animal.next = entry[2]
		animal.progress = entry[3]
		animal.rest = entry[4]
		animal.hunter = entry[5]
		animals[animal.id] = animal
