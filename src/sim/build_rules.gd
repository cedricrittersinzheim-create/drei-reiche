class_name BuildRules
extends RefCounted
## Bestimmt live, was an einem Knoten gebaut werden darf, und warum nicht.
## Es gibt nur eine Regelquelle: Die angezeigte Klasse und die Prüfung beim
## Bauen verwenden dieselben Funktionen.

enum BuildClass { NONE, FLAG, SMALL, MEDIUM, LARGE, MINE, HARBOR }
enum Reason {
	OK, OUTSIDE_TERRITORY, BORDER, OCCUPIED, BAD_GROUND, NEEDS_MOUNTAIN,
	TOO_STEEP, TOO_CRAMPED, FLAG_TOO_CLOSE, NO_FLAG_SPOT, NO_COAST,
	NO_ROUTE, ROAD_TOO_LONG, ROAD_TOO_SHORT, NEEDS_FLAG,
	MILITARY_TOO_CLOSE, FOREIGN_BUILDING, UNKNOWN_LAND, OWNED_LAND,
}

const REASON_TEXT: Dictionary[int, String] = {
	Reason.OK: "Bauplatz geeignet",
	Reason.OUTSIDE_TERRITORY: "Außerhalb deines Gebiets",
	Reason.BORDER: "Zu nah an der Grenze",
	Reason.OCCUPIED: "Der Platz ist belegt",
	Reason.BAD_GROUND: "Ungeeigneter Untergrund",
	Reason.NEEDS_MOUNTAIN: "Bergwerke brauchen reinen Fels",
	Reason.TOO_STEEP: "Das Gelände ist zu steil",
	Reason.TOO_CRAMPED: "Zu wenig Platz ringsum",
	Reason.FLAG_TOO_CLOSE: "Zu nah an einer anderen Flagge",
	Reason.NO_FLAG_SPOT: "Kein Platz für die Flagge am Eingang",
	Reason.NO_COAST: "Kein offenes Gewässer in der Nähe",
	Reason.NO_ROUTE: "Kein begehbarer Weg dorthin",
	Reason.ROAD_TOO_LONG: "Die Straße wäre zu lang",
	Reason.ROAD_TOO_SHORT: "Die Straße braucht mindestens zwei Kanten",
	Reason.NEEDS_FLAG: "Wähle eine eigene Flagge am Berg",
	Reason.MILITARY_TOO_CLOSE: "Zu nah an einem anderen Militärgebäude",
	Reason.FOREIGN_BUILDING: "Dieses Gebäude kennt dein Volk nicht",
	Reason.UNKNOWN_LAND: "Dieses Ufer ist noch nicht erkundet",
	Reason.OWNED_LAND: "Dieses Land gehört schon jemandem",
}

## Diese Nachbarn belegt ein großes Gebäude zusätzlich.
const LARGE_FOOTPRINT: PackedInt32Array = [HexGrid.Dir.W, HexGrid.Dir.NW, HexGrid.Dir.NE]

var map: WorldMap
var data: GameData
var grid: HexGrid
var classes: PackedByteArray
var changed_classes: Dictionary[int, bool] = {}

## Nummer des schiffbaren Gewässers je Knoten, 0 = keines.
var seas: PackedByteArray

var _coast: PackedByteArray
var _walkable: PackedByteArray = PackedByteArray()
var _buildable: PackedByteArray = PackedByteArray()
var _minable: PackedByteArray = PackedByteArray()


func _init(world: WorldMap, game_data: GameData) -> void:
	map = world
	data = game_data
	grid = map.grid
	for def: GameData.TerrainDef in data.terrains:
		_walkable.append(1 if def.walkable else 0)
		_buildable.append(1 if def.use == "building" else 0)
		_minable.append(1 if def.use == "mine" else 0)
	classes = PackedByteArray()
	classes.resize(grid.count)
	_find_coast()
	recompute_all()


func recompute_all() -> void:
	map.dirty_classes.clear()
	for node: int in grid.count:
		_store(node)


## Berechnet nur Knoten neu, deren Umgebung sich geändert hat.
func update() -> void:
	if map.dirty_classes.is_empty():
		return
	for node: int in map.dirty_classes:
		_store(node)
	map.dirty_classes.clear()


func _store(node: int) -> void:
	var value: int = evaluate(node)
	if classes[node] != value:
		classes[node] = value
		changed_classes[node] = true


## Beste Bauklasse eines Knotens für seinen Besitzer.
func evaluate(node: int) -> int:
	var player: int = map.owner[node]
	if player == WorldMap.NO_OWNER or grid.is_edge(node):
		return BuildClass.NONE
	if _check_small(node, player) == Reason.OK:
		if _check_medium(node) != Reason.OK:
			return BuildClass.SMALL
		if _check_large(node) != Reason.OK:
			return BuildClass.MEDIUM
		return BuildClass.HARBOR if _coast[node] == 1 else BuildClass.LARGE
	if _check_mine(node, player) == Reason.OK:
		return BuildClass.MINE
	return BuildClass.FLAG if check_flag(node, player) == Reason.OK else BuildClass.NONE


## Prüft eine gewünschte Gebäudegröße und nennt den ersten Hinderungsgrund.
func check_building(node: int, player: int, size: int) -> int:
	if size == BuildClass.MINE:
		return _check_mine(node, player)
	var reason: int = _check_small(node, player)
	if reason == Reason.OK and size >= BuildClass.MEDIUM:
		reason = _check_medium(node)
	if reason == Reason.OK and size >= BuildClass.LARGE:
		reason = _check_large(node)
	if reason == Reason.OK and size == BuildClass.HARBOR and _coast[node] == 0:
		reason = Reason.NO_COAST
	return reason


## Liegt der Knoten an einem Ufer, an dem Schiffe anlegen können?
func is_at_coast(node: int) -> bool:
	return _coast[node] == 1


## Auf einer Straße darf eine Flagge stehen; sie teilt den Abschnitt.
func check_flag(node: int, player: int) -> int:
	var reason: int = _check_site(node, player, true)
	if reason != Reason.OK:
		return reason
	var usable: bool = false
	for triangle: int in grid.triangles_around(node):
		usable = usable or _walkable[map.terrain[triangle]] == 1
	if not usable:
		return Reason.BAD_GROUND
	for dir: int in HexGrid.DIR_COUNT:
		if map.object_kind[grid.neighbor(node, dir)] == WorldMap.Obj.FLAG:
			return Reason.FLAG_TOO_CLOSE
	return Reason.OK


func is_walkable(triangle: int) -> bool:
	return _walkable[map.terrain[triangle]] == 1


## Zusätzlich belegte Knoten einer Gebäudegröße.
func footprint(node: int, size: int) -> PackedInt32Array:
	var result: PackedInt32Array = PackedInt32Array()
	if size == BuildClass.LARGE or size == BuildClass.HARBOR:
		for dir: int in LARGE_FOOTPRINT:
			result.append(grid.neighbor(node, dir))
	return result


## Kurzform für die Anzeige: Passt ein Gebäude der Größe in die Klasse?
static func class_allows(node_class: int, size: int) -> bool:
	if size == BuildClass.MINE or node_class == BuildClass.MINE:
		return node_class == size
	if size == BuildClass.HARBOR:
		return node_class == BuildClass.HARBOR
	return node_class >= size


func _check_site(node: int, player: int, road_allowed: bool = false) -> int:
	if not grid.is_valid(node) or map.owner[node] != player:
		return Reason.OUTSIDE_TERRITORY
	if grid.is_edge(node):
		return Reason.BORDER
	for dir: int in HexGrid.DIR_COUNT:
		if map.owner[grid.neighbor(node, dir)] != player:
			return Reason.BORDER
	var kind: int = map.object_kind[node]
	if kind != WorldMap.Obj.NONE and not (road_allowed and kind == WorldMap.Obj.ROAD):
		return Reason.OCCUPIED
	return Reason.OK


## Der Eingang liegt immer im Südosten; dort steht die Flagge.
func _check_entrance(node: int, player: int) -> int:
	var spot: int = grid.neighbor(node, HexGrid.Dir.SE)
	if map.object_kind[spot] == WorldMap.Obj.FLAG and map.owner[spot] == player:
		return Reason.OK
	return Reason.OK if check_flag(spot, player) == Reason.OK else Reason.NO_FLAG_SPOT


func _check_small(node: int, player: int) -> int:
	var reason: int = _check_site(node, player)
	if reason != Reason.OK:
		return reason
	if not _surrounded_by(node, _buildable):
		return Reason.BAD_GROUND
	if not _slope_ok(node, data.slopes["small"]):
		return Reason.TOO_STEEP
	return _check_entrance(node, player)


func _check_mine(node: int, player: int) -> int:
	var reason: int = _check_site(node, player)
	if reason != Reason.OK:
		return reason
	if not _surrounded_by(node, _minable):
		return Reason.NEEDS_MOUNTAIN
	if not _slope_ok(node, data.slopes["mine"]):
		return Reason.TOO_STEEP
	return _check_entrance(node, player)


func _check_medium(node: int) -> int:
	return Reason.OK if _slope_ok(node, data.slopes["medium"]) else Reason.TOO_STEEP


func _check_large(node: int) -> int:
	if not _slope_ok(node, data.slopes["large"]):
		return Reason.TOO_STEEP
	for dir: int in HexGrid.DIR_COUNT:
		var kind: int = map.object_kind[grid.neighbor(node, dir)]
		var is_entrance: bool = dir == HexGrid.Dir.SE and kind == WorldMap.Obj.FLAG
		# Straßen stören nur dort, wo das Gebäude selbst steht.
		var is_passing_road: bool = kind == WorldMap.Obj.ROAD and not LARGE_FOOTPRINT.has(dir)
		if kind != WorldMap.Obj.NONE and not is_entrance and not is_passing_road:
			return Reason.TOO_CRAMPED
	return Reason.OK


func _surrounded_by(node: int, allowed: PackedByteArray) -> bool:
	for triangle: int in grid.triangles_around(node):
		if allowed[map.terrain[triangle]] == 0:
			return false
	return true


func _slope_ok(node: int, rule: GameData.SlopeRule) -> bool:
	var base: int = map.heights[node]
	if map.heights[grid.neighbor(node, HexGrid.Dir.SE)] - base > rule.door_rise:
		return false
	for near: int in grid.nodes_in_radius(node, 2):
		var limit: int = rule.direct if grid.distance(node, near) == 1 else rule.ring2
		if absi(map.heights[near] - base) > limit:
			return false
	return true


## Markiert Knoten nahe großer, zusammenhängender Gewässer.
## Wasser ändert sich im Spiel nie, daher genügt eine einmalige Suche.
func _find_coast() -> void:
	_coast = PackedByteArray()
	_coast.resize(grid.count)
	seas = PackedByteArray()
	seas.resize(grid.count)
	var count: int = 0
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(grid.count)
	for start: int in grid.count:
		if seen[start] == 1 or not _is_open_water(start):
			continue
		var body: PackedInt32Array = PackedInt32Array([start])
		seen[start] = 1
		var head: int = 0
		while head < body.size():
			for dir: int in HexGrid.DIR_COUNT:
				var next: int = grid.neighbor(body[head], dir)
				if next != HexGrid.NONE and seen[next] == 0 and _is_open_water(next):
					seen[next] = 1
					body.append(next)
			head += 1
		# Jeder offene Wasserknoten steht für zwei Dreiecke.
		if body.size() * 2 < data.harbor_min_water:
			continue
		count = mini(count + 1, 255)
		for water: int in body:
			seas[water] = count
			if _touches_land(water):
				for near: int in grid.nodes_in_radius(water, data.harbor_coast_radius):
					_coast[near] = 1


func _is_open_water(node: int) -> bool:
	if grid.is_edge(node):
		return false
	for triangle: int in grid.triangles_around(node):
		if map.terrain[triangle] != WorldMap.Terrain.WATER:
			return false
	return true


func _touches_land(node: int) -> bool:
	for dir: int in HexGrid.DIR_COUNT:
		if not _is_open_water(grid.neighbor(node, dir)):
			return true
	return false
