class_name RoadNetwork
extends RefCounted
## Flaggen, Abschnitte und schnellste Routen zwischen Flaggen.
## Je Ziel wird eine Routentabelle gemerkt. Änderungen am Netz verwerfen nur
## Tabellen, deren Ergebnis sich ändern kann. Bei Gleichstand gewinnt der
## Abschnitt mit der kleinsten Kennung; dadurch liefert eine gemerkte Tabelle
## dasselbe wie eine neu berechnete, auch nach dem Laden.


class RouteTable:
	extends RefCounted
	## Flagge -> Gehzeit bis zum Ziel
	var ticks: Dictionary[int, int] = {}
	## Flagge -> nächster Abschnitt
	var next: Dictionary[int, int] = {}


var rules: RoadRules
var flags: Dictionary[int, RoadFlag] = {}
var segments: Dictionary[int, RoadSegment] = {}
var next_segment_id: int = 1
## Ändert sich mit jedem Umbau; Reisende planen dann neu. Wird nicht gespeichert.
var version: int = 0
## Zähler für Tests und Messungen.
var tables_built: int = 0

var _tables: Dictionary[int, RouteTable] = {}


func _init(road_rules: RoadRules) -> void:
	rules = road_rules


func add_flag(node: int, player: int) -> RoadFlag:
	var flag: RoadFlag = RoadFlag.create(node, player)
	flags[node] = flag
	_tables.erase(node)
	return flag


## Die Abschnitte der Flagge müssen vorher entfernt sein.
func remove_flag(node: int) -> void:
	assert(flags[node].segments.is_empty())
	flags.erase(node)
	_tables.erase(node)


func add_segment(player: int, path: PackedInt32Array) -> RoadSegment:
	var segment: RoadSegment = RoadSegment.create(next_segment_id, player, path)
	next_segment_id += 1
	version += 1
	segments[segment.id] = segment
	segment.measure(rules)
	flags[segment.first()].segments.append(segment.id)
	flags[segment.last()].segments.append(segment.id)
	for target: int in _tables.keys():
		if _shortens(_tables[target], segment):
			_tables.erase(target)
	return segment


## Straßenrichtungen eines Knotens: 1, 2, 4 = nach O, SO, SW; 8 = Straße hier.
func road_bits(node: int, map: WorldMap) -> int:
	var ids: Array[int] = []
	if map.object_kind[node] == WorldMap.Obj.ROAD:
		ids.append(map.object_ref[node])
	elif flags.has(node):
		ids.assign(flags[node].segments)
	var bits: int = 0
	for id: int in ids:
		var path: PackedInt32Array = segments[id].path
		var i: int = path.find(node)
		bits |= 8
		for dir: int in 3:
			var near: int = map.grid.neighbor(node, dir)
			if (i > 0 and near == path[i - 1]) or (i < path.size() - 1 and near == path[i + 1]):
				bits |= 1 << dir
	return bits


func remove_segment(id: int) -> void:
	var segment: RoadSegment = segments[id]
	segments.erase(id)
	version += 1
	for end: int in [segment.first(), segment.last()]:
		var list: PackedInt32Array = flags[end].segments
		list.remove_at(list.find(id))
		flags[end].segments = list
		for target: int in _tables.keys():
			if _tables[target].next.get(end, 0) == id:
				_tables.erase(target)


## Nächster Abschnitt auf dem Weg zum Ziel; 0 = nicht erreichbar oder schon da.
func next_segment(from: int, target: int) -> int:
	return _table(target).next.get(from, 0)


## Gehzeit bis zum Ziel oder -1.
func ticks_between(from: int, target: int) -> int:
	return _table(target).ticks.get(from, -1)


## Rechnet Gehzeiten nach einer Geländeänderung nach.
func ground_changed(nodes: Array[int]) -> void:
	var touched: Dictionary[int, bool] = {}
	for node: int in nodes:
		if flags.has(node):
			for id: int in flags[node].segments:
				touched[id] = true
		elif rules.map.object_kind[node] == WorldMap.Obj.ROAD:
			touched[rules.map.object_ref[node]] = true
	for id: int in touched:
		segments[id].measure(rules)
	if not touched.is_empty():
		_tables.clear()


func _shortens(table: RouteTable, segment: RoadSegment) -> bool:
	var a: int = segment.first()
	var b: int = segment.last()
	return _improves(table, a, b, segment.ticks_from(a)) or _improves(table, b, a, segment.ticks_from(b))


## Auch Gleichstand zählt, weil er die Wahl des Abschnitts ändern kann.
static func _improves(table: RouteTable, from: int, to: int, ticks: int) -> bool:
	if not table.ticks.has(to):
		return false
	return not table.ticks.has(from) or table.ticks[to] + ticks <= table.ticks[from]


func _table(target: int) -> RouteTable:
	if not _tables.has(target):
		_tables[target] = _build_table(target)
	return _tables[target]


func _build_table(target: int) -> RouteTable:
	tables_built += 1
	var table: RouteTable = RouteTable.new()
	if not flags.has(target):
		return table
	var closed: Dictionary[int, bool] = {}
	var queue: IntHeap = IntHeap.new()
	table.ticks[target] = 0
	queue.push(0, target)
	while not queue.is_empty():
		var node: int = queue.pop().y
		if closed.has(node):
			continue
		closed[node] = true
		for id: int in flags[node].segments:
			var segment: RoadSegment = segments[id]
			var near: int = segment.other_end(node)
			var total: int = table.ticks[node] + segment.ticks_from(near)
			if not table.ticks.has(near) or total < table.ticks[near]:
				table.ticks[near] = total
				queue.push(total, near)
	for node: int in table.ticks:
		if node == target:
			continue
		var best: int = 0
		for id: int in flags[node].segments:
			var segment: RoadSegment = segments[id]
			var through: int = table.ticks[segment.other_end(node)] + segment.ticks_from(node)
			if through == table.ticks[node] and (best == 0 or id < best):
				best = id
		table.next[node] = best
	return table


func to_dict() -> Dictionary:
	var flag_list: Array[Array] = []
	for flag: RoadFlag in flags.values():
		flag_list.append(flag.to_array())
	var segment_list: Array[Array] = []
	for segment: RoadSegment in segments.values():
		segment_list.append(segment.to_array())
	return {"flags": flag_list, "segments": segment_list, "next_segment_id": next_segment_id}


static func from_dict(road_rules: RoadRules, source: Dictionary) -> RoadNetwork:
	var network: RoadNetwork = RoadNetwork.new(road_rules)
	network.next_segment_id = source["next_segment_id"]
	for entry: Array in source["flags"]:
		var flag: RoadFlag = RoadFlag.from_array(entry)
		network.flags[flag.node] = flag
	for entry: Array in source["segments"]:
		var segment: RoadSegment = RoadSegment.from_array(entry)
		segment.measure(road_rules)
		network.segments[segment.id] = segment
	return network
