class_name RoadRules
extends RefCounted
## Wo eine Straße verlaufen darf, wie lange ein Schritt dauert und welcher
## Weg über das Gelände der schnellste ist. Vorschau und Bau nutzen dieselben
## Prüfungen.

const R: Dictionary = BuildRules.Reason
const WALK_SEARCH_LIMIT: int = 3000

var map: WorldMap
var grid: HexGrid
var data: GameData
var rules: BuildRules
## Alles, was die letzte Suche erreicht hat, wenn von dort kein Weg zum Ziel führt.
var dead_end: Dictionary[int, bool] = {}


func _init(build_rules: BuildRules) -> void:
	rules = build_rules
	map = rules.map
	grid = rules.grid
	data = rules.data


## Takte für eine Kante. Bergauf dauert länger, bergab so lange wie eben.
func step_ticks(from: int, to: int) -> int:
	return data.road_walk_ticks + data.road_uphill_ticks * maxi(0, map.heights[to] - map.heights[from])


func path_ticks(path: PackedInt32Array) -> int:
	var total: int = 0
	for i: int in range(1, path.size()):
		total += step_ticks(path[i - 1], path[i])
	return total


## Anfang und Ende: eigene Flagge oder ein Platz, an den eine passt.
func check_end(node: int, player: int) -> int:
	if grid.is_valid(node) and map.object_kind[node] == WorldMap.Obj.FLAG and map.owner[node] == player:
		return R.OK
	return rules.check_flag(node, player)


func check_path(path: PackedInt32Array, player: int) -> int:
	if path.size() < 3:
		return R.ROAD_TOO_SHORT
	if path.size() - 1 > data.road_max_edges:
		return R.ROAD_TOO_LONG
	var last: int = path.size() - 1
	for end: int in [path[0], path[last]]:
		var reason: int = check_end(end, player)
		if reason != R.OK:
			return reason
	if grid.distance(path[0], path[last]) < 2:
		return R.FLAG_TOO_CLOSE
	var seen: Dictionary[int, bool] = {path[0]: true}
	for i: int in range(1, path.size()):
		if seen.has(path[i]) or not grid.is_valid(path[i]):
			return R.NO_ROUTE
		seen[path[i]] = true
		if i < last and not _is_free(path[i], player):
			return R.OCCUPIED if map.owner[path[i]] == player else R.OUTSIDE_TERRITORY
		var dir: int = _direction(path[i - 1], path[i])
		if dir < 0 or not _edge_ok(path[i - 1], dir):
			return R.NO_ROUTE
	return R.OK


## Schnellster Weg für eine Straße, Hin- und Rückweg zusammen; leer, wenn es
## keinen gibt. Bei Gleichstand entscheidet die Knotennummer.
func find_path(from: int, to: int, player: int) -> PackedInt32Array:
	return _search(from, to, _is_free.bind(player), grid.count)


## Beste Straße von einer der Flaggen bis vor eine Tür, in einer einzigen Suche.
## flags: Knoten -> Gehzeit ab dort, die zum Weg hinzukommt. blocked bleibt frei.
## Leer, wenn unter den nächsten limit Knoten keine Flagge erreichbar ist.
func find_connection(door: int, flags: Dictionary[int, int], player: int, blocked: PackedInt32Array, limit: int) -> PackedInt32Array:
	var cost: Dictionary[int, int] = {door: 0}
	var previous: Dictionary[int, int] = {}
	var closed: Dictionary[int, bool] = {}
	var queue: IntHeap = IntHeap.new()
	queue.push(0, door)
	var best: int = HexGrid.NONE
	var best_total: int = 0
	while not queue.is_empty() and closed.size() < limit:
		var node: int = queue.pop().y
		if closed.has(node):
			continue
		if best != HexGrid.NONE and cost[node] >= best_total:
			break
		closed[node] = true
		if flags.has(node) and node != door:
			var total: int = cost[node] + flags[node]
			if best == HexGrid.NONE or total < best_total:
				best = node
				best_total = total
			continue
		for dir: int in HexGrid.DIR_COUNT:
			var next: int = grid.neighbor(node, dir)
			if next == HexGrid.NONE or closed.has(next) or (not flags.has(next) and not _is_free(next, player)) or blocked.has(next) or not _edge_ok(node, dir):
				continue
			var through: int = cost[node] + step_ticks(node, next) + step_ticks(next, node)
			if not cost.has(next) or through < cost[next]:
				cost[next] = through
				previous[next] = node
				queue.push(through, next)
	var path: PackedInt32Array = PackedInt32Array()
	while best != HexGrid.NONE:
		path.append(best)
		best = previous.get(best, HexGrid.NONE)
	return path


## Fußweg querfeldein: Nur Gebäude, Wasser und Steilhänge versperren ihn.
## reach begrenzt die Suche auf Ziele in der Nähe; so kostet ein unerreichbares wenig.
func find_walk(from: int, to: int, reach: int = 0) -> PackedInt32Array:
	if from == to:
		return PackedInt32Array([from])
	return _search(from, to, _is_open, WALK_SEARCH_LIMIT if reach == 0 else 6 * reach * (reach + 1))


## Alle Knoten im Umkreis, die von hier aus zu Fuß erreichbar sind, ohne den
## Umkreis zu verlassen.
func walkable_area(from: int, radius: int) -> Dictionary[int, bool]:
	var area: Dictionary[int, bool] = {from: true}
	var queue: PackedInt32Array = PackedInt32Array([from])
	var at: int = 0
	while at < queue.size():
		var node: int = queue[at]
		at += 1
		for dir: int in HexGrid.DIR_COUNT:
			var next: int = grid.neighbor(node, dir)
			if next != HexGrid.NONE and not area.has(next) and grid.distance(from, next) <= radius and _is_open(next) and _edge_ok(node, dir):
				area[next] = true
				queue.append(next)
	return area


func _search(from: int, to: int, passable: Callable, limit: int) -> PackedInt32Array:
	if not grid.is_valid(from) or not grid.is_valid(to) or from == to:
		return PackedInt32Array()
	var per_edge: int = data.road_walk_ticks * 2
	var cost: Dictionary[int, int] = {from: 0}
	var previous: Dictionary[int, int] = {}
	var closed: Dictionary[int, bool] = {}
	var queue: IntHeap = IntHeap.new()
	queue.push(grid.distance(from, to) * per_edge, from)
	while not queue.is_empty() and closed.size() < limit:
		var node: int = queue.pop().y
		if node == to:
			break
		if closed.has(node):
			continue
		closed[node] = true
		for dir: int in HexGrid.DIR_COUNT:
			var next: int = grid.neighbor(node, dir)
			if next == HexGrid.NONE or closed.has(next) or not _edge_ok(node, dir) or (next != to and not passable.call(next)):
				continue
			var total: int = cost[node] + step_ticks(node, next) + step_ticks(next, node)
			if not cost.has(next) or total < cost[next]:
				cost[next] = total
				previous[next] = node
				queue.push(total + grid.distance(next, to) * per_edge, next)
	dead_end.clear()
	if not previous.has(to):
		if queue.is_empty():
			dead_end = closed
		return PackedInt32Array()
	var path: PackedInt32Array = PackedInt32Array([to])
	while path[path.size() - 1] != from:
		path.append(previous[path[path.size() - 1]])
	path.reverse()
	return path


func _is_open(node: int) -> bool:
	var kind: int = map.object_kind[node]
	return kind != WorldMap.Obj.BUILDING and kind != WorldMap.Obj.BUILDING_PART


## Zwischenknoten müssen frei sein und im eigenen Gebiet liegen.
func _is_free(node: int, player: int) -> bool:
	return map.owner[node] == player and not grid.is_edge(node) and map.object_kind[node] == WorldMap.Obj.NONE


func _direction(from: int, to: int) -> int:
	for dir: int in HexGrid.DIR_COUNT:
		if grid.neighbor(from, dir) == to:
			return dir
	return -1


## Eine Kante ist begehbar, wenn wenigstens ein Dreieck daneben es ist.
## Ist die Kante zu Fuß begehbar? Der Nachbar muss auf der Karte liegen.
func can_step(node: int, dir: int) -> bool:
	return _edge_ok(node, dir)


func _edge_ok(node: int, dir: int) -> bool:
	var next: int = grid.neighbor(node, dir)
	if absi(map.heights[next] - map.heights[node]) > data.road_max_step:
		return false
	var left: int
	var right: int
	match dir:
		HexGrid.Dir.E:
			left = grid.neighbor(node, HexGrid.Dir.NE) * 2
			right = node * 2 + 1
		HexGrid.Dir.SE:
			left = node * 2
			right = node * 2 + 1
		HexGrid.Dir.SW:
			left = node * 2
			right = grid.neighbor(node, HexGrid.Dir.W) * 2 + 1
		_:
			return _edge_ok(next, dir - 3)
	return (left >= 0 and rules.is_walkable(left)) or (right >= 0 and rules.is_walkable(right))
