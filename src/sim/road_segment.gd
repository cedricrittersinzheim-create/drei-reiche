class_name RoadSegment
extends RefCounted
## Straßenabschnitt zwischen zwei Flaggen.

var id: int
var player: int
## Alle Knoten einschließlich beider Flaggen.
var path: PackedInt32Array
var carriers: PackedInt32Array = PackedInt32Array()
## Takte im laufenden Messfenster, in denen der Träger beschäftigt war.
var busy: int = 0
## Siedler, die als Träger oder mit einem Lasttier hierher unterwegs sind.
var recruit: int = 0
var animal_recruit: int = 0
var wants_animal: bool = false

## Gehzeiten je Kante; folgen aus dem Gelände und werden nicht gespeichert.
var _ahead: PackedInt32Array = PackedInt32Array()
var _back: PackedInt32Array = PackedInt32Array()
var _ahead_total: int = 0
var _back_total: int = 0


static func create(new_id: int, for_player: int, along: PackedInt32Array) -> RoadSegment:
	var segment: RoadSegment = RoadSegment.new()
	segment.id = new_id
	segment.player = for_player
	segment.path = along
	return segment


func first() -> int:
	return path[0]


func last() -> int:
	return path[path.size() - 1]


func other_end(node: int) -> int:
	return last() if node == first() else first()


func end_index(node: int) -> int:
	return 0 if node == first() else path.size() - 1


func middle() -> int:
	return path.size() / 2


func measure(rules: RoadRules) -> void:
	_ahead.clear()
	_back.clear()
	for i: int in range(1, path.size()):
		_ahead.append(rules.step_ticks(path[i - 1], path[i]))
		_back.append(rules.step_ticks(path[i], path[i - 1]))
	_ahead_total = rules.path_ticks(path)
	_back_total = 0
	for ticks: int in _back:
		_back_total += ticks


## Gehzeit über den ganzen Abschnitt, beginnend an dieser Flagge.
func ticks_from(node: int) -> int:
	return _ahead_total if node == first() else _back_total


func edge_ticks(index: int, heading: int) -> int:
	return _ahead[index] if heading > 0 else _back[index - 1]


func to_array() -> Array:
	return [id, player, path, carriers, busy, recruit, animal_recruit, wants_animal]


static func from_array(source: Array) -> RoadSegment:
	var segment: RoadSegment = create(source[0], source[1], source[2])
	segment.carriers = source[3]
	segment.busy = source[4]
	segment.recruit = source[5]
	segment.animal_recruit = source[6]
	segment.wants_animal = source[7]
	return segment
