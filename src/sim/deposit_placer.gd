class_name DepositPlacer
extends RefCounted
## Verteilt Kohle, Eisen, Gold und Granit in den Bergen und Fische im Wasser.
## Hängt nur von Karte und Startwert ab, daher auch für alte Spielstände nutzbar.

const CELL: int = 6
## Anteile in Prozent: Kohle, Eisen, Gold; der Rest ist Granit.
const COAL: int = 38
const IRON: int = 70
const GOLD: int = 85
## Knoten ohne Vorkommen, je hundert.
const BARREN: int = 12


## Die Bauklassen müssen aktuell sein.
static func place(rules: BuildRules, map_seed: int) -> void:
	var map: WorldMap = rules.map
	var data: GameData = rules.data
	var grid: HexGrid = map.grid
	for node: int in grid.count:
		if map.is_surrounded_by(node, WorldMap.Terrain.MOUNTAIN):
			_put(map, data, map_seed, node, _vein(node % grid.width, node / grid.width, map_seed))
		elif not grid.is_edge(node) and map.is_surrounded_by(node, WorldMap.Terrain.WATER) \
				and SimRng.hash3(map_seed, 93, node / grid.width / 5 * 1000 + node % grid.width / 5) % 100 < 60:
			map.set_deposit(node, WorldMap.Deposit.FISH, 1 + SimRng.hash3(map_seed, 94, node) % data.fish_max)
	for player: int in map.starts.size():
		_share_out_home_mountain(rules, map_seed, player)


## Art der nächstgelegenen Ader; je Zelle gibt es eine.
static func _vein(x: int, y: int, map_seed: int) -> int:
	var best: int = 0
	var best_distance: int = 1 << 30
	for cy: int in range(y / CELL - 1, y / CELL + 2):
		for cx: int in range(x / CELL - 1, x / CELL + 2):
			var roll: int = SimRng.hash3(map_seed, 91, (cy + 1) * 1000 + cx + 1)
			var dx: int = cx * CELL + roll % CELL - x
			var dy: int = cy * CELL + roll / CELL % CELL - y
			var distance: int = dx * dx + dy * dy
			if distance < best_distance:
				best_distance = distance
				best = roll / 1000 % 100
	if best < COAL:
		return WorldMap.Deposit.COAL
	if best < IRON:
		return WorldMap.Deposit.IRON
	return WorldMap.Deposit.GOLD if best < GOLD else WorldMap.Deposit.GRANITE


static func _put(map: WorldMap, data: GameData, map_seed: int, node: int, kind: int, barren: int = BARREN) -> void:
	var roll: int = SimRng.hash3(map_seed, 92, node)
	if roll % 100 >= barren:
		map.set_deposit(node, kind, data.deposit_max / 3 + roll / 100 % (data.deposit_max - data.deposit_max / 3) + 1)


## Der Berg im Startgebiet enthält von allem etwas: Was seine Bergwerksplätze
## erreichen, wird vom Startplatz aus gesehen von links nach rechts geteilt.
static func _share_out_home_mountain(rules: BuildRules, map_seed: int, player: int) -> void:
	var map: WorldMap = rules.map
	var data: GameData = rules.data
	var start: int = map.starts[player]
	var reach: Dictionary[int, bool] = {}
	for site: int in map.grid.nodes_in_radius(start, data.start_territory_radius):
		if rules.classes[site] == BuildRules.BuildClass.MINE and map.owner[site] == player:
			for node: int in map.grid.nodes_in_radius(site, _mine_radius(data)):
				reach[node] = true
	var home: PackedInt32Array = PackedInt32Array()
	var toward: Vector2i = Vector2i.ZERO
	for node: int in reach:
		if map.is_surrounded_by(node, WorldMap.Terrain.MOUNTAIN):
			home.append(node)
			toward += _place_of(map.grid, node) - _place_of(map.grid, start)
	if home.is_empty():
		return
	toward /= home.size()
	var ranked: Array[Vector2i] = []
	for node: int in home:
		var from: Vector2i = _place_of(map.grid, node) - _place_of(map.grid, start)
		ranked.append(Vector2i(toward.x * from.y - toward.y * from.x, node))
	ranked.sort()
	for i: int in ranked.size():
		var part: int = i * 100 / ranked.size()
		var kind: int = WorldMap.Deposit.GRANITE
		if part < 30:
			kind = WorldMap.Deposit.COAL
		elif part < 50:
			kind = WorldMap.Deposit.GOLD
		elif part >= 70:
			kind = WorldMap.Deposit.IRON
		map.set_deposit(ranked[i].y, 0, 0)
		_put(map, data, map_seed, ranked[i].y, kind, 0)


static func _mine_radius(data: GameData) -> int:
	var radius: int = 0
	for def: GameData.BuildingDef in data.buildings.values():
		if def.work != null and def.work.deposit != 0:
			radius = maxi(radius, def.work.radius)
	return radius


static func _place_of(grid: HexGrid, node: int) -> Vector2i:
	var y: int = node / grid.width
	return Vector2i((node % grid.width * 2 + (y & 1)) * 128, y * 222)
