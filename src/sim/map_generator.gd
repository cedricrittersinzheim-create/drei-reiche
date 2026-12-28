class_name MapGenerator
extends RefCounted
## Erzeugt eine Karte aus einem Startwert. Rechnet ausschließlich ganzzahlig,
## damit jede Plattform exakt dieselbe Karte erhält.

const ONE: int = 65536
const COAST: int = 25000
const MOUNTAIN_LEVEL: int = 41500
## So weit liegt der garantierte Berg vom Startplatz; sein Fuß reicht ins Startgebiet.
const RIDGE_DISTANCE: int = 16
## Bis zu dieser Nähe zum Startplatz darf er sich ausbreiten, siehe _pad.
const RIDGE_PAD: int = 200
## Startplätze in Prozent der Kartengröße: x und y je Spieler.
const STARTS_1: PackedInt32Array = [32, 34]
const STARTS_2: PackedInt32Array = [29, 31, 71, 69]
const STARTS_3: PackedInt32Array = [28, 30, 72, 32, 50, 73]
const STARTS_4: PackedInt32Array = [28, 28, 72, 72, 72, 28, 28, 72]

var _data: GameData
var _seed: int
var _map: WorldMap
var _grid: HexGrid
var _rng: SimRng
var _layer: int = 0
## Je Knoten: Nähe zum nächsten Startplatz, 0 (fern) bis 256 (Zentrum).
var _pad: PackedInt32Array
var _mountain: PackedInt32Array
## Kern der garantierten Berge, 0 bis 256.
var _ridge: PackedInt32Array


static func generate(game_data: GameData, map_seed: int, size: int, players: int) -> WorldMap:
	var generator: MapGenerator = MapGenerator.new()
	generator._data = game_data
	generator._seed = map_seed
	generator._rng = SimRng.new(SimRng.hash3(map_seed, size, players))
	generator._map = WorldMap.new(size, size)
	generator._grid = generator._map.grid
	generator._place_starts(players)
	generator._shape_heights()
	generator._assign_terrain()
	generator._place_objects()
	generator._guarantee_resources()
	var result: WorldMap = generator._map
	result.changed_ground.clear()
	result.changed_objects.clear()
	return result


func _place_starts(players: int) -> void:
	assert(players >= 1 and players <= 4)
	var spots: PackedInt32Array = STARTS_4
	match players:
		1:
			spots = STARTS_1
		2:
			spots = STARTS_2
		3:
			spots = STARTS_3
	for i: int in players:
		var x: int = spots[i * 2] * _grid.width / 100 + _rng.between(-2, 2)
		var y: int = spots[i * 2 + 1] * _grid.height / 100 + _rng.between(-2, 2)
		_map.starts.append(_grid.index(x, y))
	_pad = PackedInt32Array()
	_pad.resize(_grid.count)
	for node: int in _grid.count:
		var nearest: int = 999
		for start: int in _map.starts:
			nearest = mini(nearest, _grid.distance(node, start))
		_pad[node] = clampi((14 - nearest) * 256 / 7, 0, 256)


## Summe mehrerer Rauschebenen, Werte 0 bis 65535.
func _noise(cell: int, octaves: int) -> PackedInt32Array:
	var total: PackedInt32Array = PackedInt32Array()
	total.resize(_grid.count)
	var weight: int = 1 << (octaves - 1)
	var weight_sum: int = (1 << octaves) - 1
	var cell_units: int = cell * 256
	for octave: int in octaves:
		_layer += 1
		var columns: int = (_grid.width + 1) * 256 / cell_units + 3
		var rows: int = _grid.height * 222 / cell_units + 3
		var lattice: PackedInt32Array = PackedInt32Array()
		lattice.resize(columns * rows)
		for i: int in lattice.size():
			lattice[i] = SimRng.hash3(_seed, _layer, i) & 0xFFFF
		var node: int = 0
		for y: int in _grid.height:
			var py: int = y * 222
			var row: int = py / cell_units
			var fy: int = _smooth((py % cell_units) * 256 / cell_units)
			for x: int in _grid.width:
				var px: int = (2 * x + (y & 1)) * 128
				var fx: int = _smooth((px % cell_units) * 256 / cell_units)
				var i: int = row * columns + px / cell_units
				var top: int = lattice[i] * (256 - fx) + lattice[i + 1] * fx
				var bottom: int = lattice[i + columns] * (256 - fx) + lattice[i + columns + 1] * fx
				total[node] += ((top * (256 - fy) + bottom * fy) >> 16) * weight
				node += 1
		weight >>= 1
		cell_units = maxi(cell_units / 2, 256)
	for node: int in _grid.count:
		total[node] /= weight_sum
	return total


static func _smooth(t: int) -> int:
	return (t * t * (768 - 2 * t)) >> 16


func _shape_heights() -> void:
	var land: PackedInt32Array = _noise(26, 4)
	var hills: PackedInt32Array = _noise(9, 3)
	_mountain = _noise(20, 3)
	_raise_guaranteed_mountains()
	var sea: int = _data.sea_level
	var rim: int = maxi(8, _grid.width / 7)
	for node: int in _grid.count:
		var border: int = _border_distance(node)
		var pad: int = _pad[node]
		var level: int = land[node] * mini(border, rim) / rim
		if border >= 5:
			level = maxi(level, 34000 * maxi(pad, _ridge[node]) / 256)
		var value: int
		if level < COAST:
			value = maxi(0, sea - 1 - (COAST - level) / 2600)
		else:
			var inland: int = mini(level - COAST, 6000)
			value = sea + (level - COAST) / 7000 + hills[node] * 4 * inland / 6000 / ONE
			var rough: int = value
			var flat: int = sea + 3 + hills[node] * 3 / ONE
			value = (rough * (256 - pad) + flat * pad + 128) / 256
			var rock: int = maxi(0, _mountain[node] - 38000)
			value += rock / 1150 * inland / 6000 * (256 - pad) / 256
		_map.heights[node] = mini(value, _data.max_height)
	_limit_slopes(4)


## Jeder Startplatz bekommt einen erreichbaren Berg auf festem Land, damit
## kein Spieler ohne Erz und Kohle festsitzt.
func _raise_guaranteed_mountains() -> void:
	_ridge = PackedInt32Array()
	_ridge.resize(_grid.count)
	for start: int in _map.starts:
		var ring: PackedInt32Array = _grid.ring(start, RIDGE_DISTANCE)
		var scores: PackedInt32Array = PackedInt32Array()
		var best: int = 0
		for node: int in ring:
			var score: int = mini(_border_distance(node), 14)
			for other: int in _map.starts:
				if other != start:
					score = mini(score, _grid.distance(node, other) - 4)
			scores.append(score)
			best = maxi(best, score)
		var candidates: PackedInt32Array = PackedInt32Array()
		for i: int in ring.size():
			if scores[i] >= best - 1:
				candidates.append(ring[i])
		var center: int = candidates[_rng.below(candidates.size())]
		for node: int in _grid.nodes_in_radius(center, 9):
			var away: int = _grid.distance(center, node)
			var boost: int = 60000 - away * 2300 + (_mountain[node] - 32768) / 4
			_mountain[node] = maxi(_mountain[node], boost)
			_ridge[node] = maxi(_ridge[node], mini(256, (10 - away) * 64))


func _border_distance(node: int) -> int:
	var x: int = node % _grid.width
	var y: int = node / _grid.width
	return mini(mini(x, _grid.width - 1 - x), mini(y, _grid.height - 1 - y))


## Senkt Knoten, bis kein Nachbarpaar steiler als der Grenzwert ist.
func _limit_slopes(limit: int) -> void:
	var changed: bool = true
	while changed:
		changed = false
		for node: int in _grid.count:
			for dir: int in HexGrid.DIR_COUNT:
				var near: int = _grid.neighbor(node, dir)
				if near != HexGrid.NONE and _map.heights[node] > _map.heights[near] + limit:
					_map.heights[node] = _map.heights[near] + limit
					changed = true


func _assign_terrain() -> void:
	var forest: PackedInt32Array = _noise(10, 2)
	var moisture: PackedInt32Array = _noise(9, 2)
	var sea: int = _data.sea_level
	var shore: PackedByteArray = PackedByteArray()
	shore.resize(_grid.count)
	for node: int in _grid.count:
		if _map.heights[node] < sea:
			for near: int in _grid.nodes_in_radius(node, 1):
				shore[near] = 1
	for triangle: int in _grid.count * 2:
		var corners: PackedInt32Array = _grid.triangle_nodes(triangle)
		if corners.is_empty():
			_map.terrain[triangle] = WorldMap.Terrain.WATER
			continue
		var lowest: int = 999
		var height_sum: int = 0
		var beach: int = 0
		var rock: int = 0
		var wood: int = 0
		var wet: int = 0
		var pad: int = 0
		var ridge: int = 256
		for node: int in corners:
			lowest = mini(lowest, _map.heights[node])
			height_sum += _map.heights[node]
			beach += shore[node]
			rock += _mountain[node]
			wood += forest[node]
			wet += moisture[node]
			pad = maxi(pad, _pad[node])
			ridge = mini(ridge, _ridge[node])
		var kind: int = WorldMap.Terrain.MEADOW
		if lowest < sea:
			kind = WorldMap.Terrain.WATER
		elif height_sum > (sea + 19) * 3:
			kind = WorldMap.Terrain.SNOW
		elif rock > MOUNTAIN_LEVEL * 3 and pad < 80 and height_sum >= (sea + 4) * 3:
			kind = WorldMap.Terrain.MOUNTAIN
		elif ridge > 0 and pad < RIDGE_PAD and height_sum >= (sea + 2) * 3:
			kind = WorldMap.Terrain.MOUNTAIN
		elif beach > 0:
			kind = WorldMap.Terrain.SAND
		elif wet > 45500 * 3 and height_sum <= (sea + 3) * 3 and pad < 128:
			kind = WorldMap.Terrain.SWAMP
		elif wood > 37500 * 3 and pad < 200:
			kind = WorldMap.Terrain.FOREST
		_map.terrain[triangle] = kind


func _place_objects() -> void:
	var stones: PackedInt32Array = _noise(6, 2)
	for node: int in _grid.count:
		if _grid.is_edge(node):
			continue
		var forest: int = 0
		var meadow: int = 0
		var blocked: bool = false
		for triangle: int in _grid.triangles_around(node):
			match _map.terrain[triangle]:
				WorldMap.Terrain.FOREST:
					forest += 1
				WorldMap.Terrain.MEADOW:
					meadow += 1
				WorldMap.Terrain.WATER, WorldMap.Terrain.SNOW, WorldMap.Terrain.SWAMP:
					blocked = true
		# Der Kern des Startgebiets bleibt frei.
		if blocked or _pad[node] >= 256:
			continue
		var scatter: int = 100 if _pad[node] == 0 else 50
		if meadow >= 3 and stones[node] > 49500 and _rng.percent(70):
			_put_rock(node)
		elif forest >= 4 and _rng.percent(64 * scatter / 100):
			_put_tree(node)
		elif forest + meadow >= 4 and _rng.percent(6 * scatter / 100):
			_put_tree(node)


## Wald und Fels in Reichweite jedes Startplatzes.
func _guarantee_resources() -> void:
	for start: int in _map.starts:
		var wood: int = _best_soil(start, HexGrid.NONE)
		for node: int in _soil_near(wood):
			if _rng.percent(80):
				_put_tree(node)
		var stone: int = _best_soil(start, wood)
		for node: int in _soil_near(stone).slice(0, 7):
			_put_rock(node)


## Platz im Abstand 7 bis 8 mit dem meisten freien Boden.
func _best_soil(start: int, avoid: int) -> int:
	var spots: PackedInt32Array = _grid.ring(start, 7)
	spots.append_array(_grid.ring(start, 8))
	var shift: int = _rng.below(spots.size())
	var best: int = spots[0]
	var best_count: int = -1
	for i: int in spots.size():
		var spot: int = spots[(i + shift) % spots.size()]
		if avoid != HexGrid.NONE and _grid.distance(spot, avoid) < 7:
			continue
		var amount: int = _soil_near(spot).size()
		if amount > best_count:
			best = spot
			best_count = amount
	return best


func _soil_near(center: int) -> PackedInt32Array:
	var result: PackedInt32Array = PackedInt32Array()
	for node: int in _grid.nodes_in_radius(center, 2):
		if _is_soil(node):
			result.append(node)
	return result


func _is_soil(node: int) -> bool:
	if _grid.is_edge(node) or _map.object_kind[node] != WorldMap.Obj.NONE:
		return false
	for triangle: int in _grid.triangles_around(node):
		var kind: int = _map.terrain[triangle]
		if kind != WorldMap.Terrain.MEADOW and kind != WorldMap.Terrain.FOREST:
			return false
	return true


func _put_rock(node: int) -> void:
	var amount: int = _rng.between(_data.rock_max_amount / 2, _data.rock_max_amount)
	_map.set_object(node, WorldMap.Obj.ROCK, amount | _rng.below(3) << 4)


func _put_tree(node: int) -> void:
	# Benachbarte Bäume ähneln sich, Höhenlagen tragen Nadelholz.
	var species: int = SimRng.hash3(_seed, 77, node / _grid.width / 6 * 100 + node % _grid.width / 6) % _data.tree_species
	if _rng.percent(30):
		species = _rng.below(_data.tree_species)
	if _map.heights[node] > _data.sea_level + 8:
		species = 0
	var stage: int = _data.tree_stages - 1
	if _rng.percent(18):
		stage = _rng.below(_data.tree_stages - 1)
	_map.set_object(node, WorldMap.Obj.TREE, species | stage << 4)
