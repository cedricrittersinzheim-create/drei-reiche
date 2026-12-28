class_name SeaRoutes
extends RefCounted
## Ankerplätze, Stege und kürzeste Kurse über offenes Wasser. Wasser ändert sich
## im Spiel nie, daher bleibt alles einmal Berechnete gültig.

## So viele Entfernungskarten werden behalten.
const KEEP: int = 32

var rules: BuildRules
var grid: HexGrid

## Ziel -> Entfernung je Wasserknoten, -1 = unerreichbar.
var _fields: Dictionary[int, PackedInt32Array] = {}
var _anchors: Dictionary[int, int] = {}


func _init(build_rules: BuildRules) -> void:
	rules = build_rules
	grid = rules.grid


## Nummer des Meeres am Knoten, 0 = kein schiffbares Wasser.
func sea_at(node: int) -> int:
	return rules.seas[node] if node != HexGrid.NONE else 0


## Ankerplatz vor einem Gebäude am Ufer oder NONE.
func anchor_of(node: int) -> int:
	if not _anchors.has(node):
		var best: int = HexGrid.NONE
		for near: int in grid.nodes_in_radius(node, rules.data.harbor_coast_radius):
			if rules.seas[near] > 0 and (best == HexGrid.NONE or grid.distance(node, near) < grid.distance(node, best)):
				best = near
		_anchors[node] = best
	return _anchors[node]


## Gerader Weg vom Gebäude zum Schiff.
func gangway(from: int, anchor: int) -> PackedInt32Array:
	var path: PackedInt32Array = PackedInt32Array([from])
	var here: int = from
	while here != anchor:
		var best: int = here
		for dir: int in HexGrid.DIR_COUNT:
			var next: int = grid.neighbor(here, dir)
			if next != HexGrid.NONE and grid.distance(next, anchor) < grid.distance(best, anchor):
				best = next
		here = best
		path.append(here)
	return path


## Entfernung in Knoten oder -1.
func distance(from: int, to: int) -> int:
	if sea_at(from) == 0 or sea_at(from) != sea_at(to):
		return -1
	return _field(to)[from]


## Kürzester Kurs; leer, wenn es keinen gibt.
func course(from: int, to: int) -> PackedInt32Array:
	if distance(from, to) < 0:
		return PackedInt32Array()
	var field: PackedInt32Array = _field(to)
	var path: PackedInt32Array = PackedInt32Array([from])
	var here: int = from
	var last_dir: int = 0
	while here != to:
		# Wenn möglich geradeaus, das sieht ruhiger aus.
		for turn: int in HexGrid.DIR_COUNT:
			var dir: int = (last_dir + turn) % HexGrid.DIR_COUNT
			var next: int = grid.neighbor(here, dir)
			if next != HexGrid.NONE and field[next] == field[here] - 1:
				last_dir = dir
				here = next
				break
		path.append(here)
	return path


## Nächster Wasserknoten desselben Meeres, der die Bedingung erfüllt, oder NONE.
func nearest(from: int, accepts: Callable) -> int:
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(grid.count)
	var queue: PackedInt32Array = PackedInt32Array([from])
	seen[from] = 1
	var head: int = 0
	while head < queue.size():
		var node: int = queue[head]
		head += 1
		if accepts.call(node):
			return node
		for dir: int in HexGrid.DIR_COUNT:
			var next: int = grid.neighbor(node, dir)
			if next != HexGrid.NONE and seen[next] == 0 and rules.seas[next] > 0:
				seen[next] = 1
				queue.append(next)
	return HexGrid.NONE


func _field(to: int) -> PackedInt32Array:
	if _fields.has(to):
		return _fields[to]
	if _fields.size() >= KEEP:
		_fields.erase(_fields.keys()[0])
	var field: PackedInt32Array = PackedInt32Array()
	field.resize(grid.count)
	field.fill(-1)
	field[to] = 0
	var queue: PackedInt32Array = PackedInt32Array([to])
	var head: int = 0
	while head < queue.size():
		var node: int = queue[head]
		head += 1
		for dir: int in HexGrid.DIR_COUNT:
			var next: int = grid.neighbor(node, dir)
			if next != HexGrid.NONE and field[next] < 0 and rules.seas[next] > 0:
				field[next] = field[node] + 1
				queue.append(next)
	_fields[to] = field
	return field
