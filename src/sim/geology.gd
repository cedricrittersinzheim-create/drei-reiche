class_name Geology
extends RefCounted
## Schilder, die Geologen in den Bergen aufstellen. Sie verschwinden von selbst.


class Sign:
	extends RefCounted
	var node: int
	var player: int
	var kind: int
	## 0 = nichts gefunden, 1 wenig, 2 mittel, 3 viel.
	var level: int
	var until: int

	func to_array() -> Array:
		return [node, player, kind, level, until]


## Knoten -> Schild; das neueste ersetzt ältere.
var signs: Dictionary[int, Sign] = {}

var _map: WorldMap
var _data: GameData


func _init(map: WorldMap, data: GameData) -> void:
	_map = map
	_data = data


func step(tick: int) -> void:
	for sign: Sign in signs.values():
		if tick >= sign.until:
			signs.erase(sign.node)
			_map.touch(sign.node)


func examine(node: int, player: int, tick: int) -> Sign:
	var sign: Sign = Sign.new()
	sign.node = node
	sign.player = player
	sign.until = tick + _data.sign_ticks
	var amount: int = _map.deposit_amount(node)
	if amount > 0:
		sign.kind = _map.deposit_kind(node)
		sign.level = 1 if amount < _data.deposit_medium else (2 if amount < _data.deposit_rich else 3)
	signs[node] = sign
	_map.touch(node)
	return sign


## Lohnt sich hier eine Probe?
func is_open(node: int, player: int) -> bool:
	return _map.is_surrounded_by(node, WorldMap.Terrain.MOUNTAIN) \
		and _map.object_kind[node] not in [WorldMap.Obj.BUILDING, WorldMap.Obj.BUILDING_PART] \
		and not (signs.has(node) and signs[node].player == player)


func to_array() -> Array:
	var list: Array[Array] = []
	for sign: Sign in signs.values():
		list.append(sign.to_array())
	return list


func restore(source: Array) -> void:
	for entry: Array in source:
		var sign: Sign = Sign.new()
		sign.node = entry[0]
		sign.player = entry[1]
		sign.kind = entry[2]
		sign.level = entry[3]
		sign.until = entry[4]
		signs[sign.node] = sign
