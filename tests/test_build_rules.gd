extends TestCase

const C: Dictionary = BuildRules.BuildClass
const R: Dictionary = BuildRules.Reason


func _center(sim: GameSim) -> int:
	return sim.map.grid.index(12, 12)


func _paint(sim: GameSim, node: int, radius: int, kind: int) -> void:
	for near: int in sim.map.grid.nodes_in_radius(node, radius):
		for triangle: int in sim.map.grid.triangles_around(near):
			sim.map.set_terrain(triangle, kind)
	sim.rules.update()


func test_flat_meadow_allows_large_building() -> void:
	var sim: GameSim = flat_sim()
	check_eq(sim.rules.classes[_center(sim)], C.LARGE, "Ebene Wiese")
	check_eq(sim.rules.classes[0], C.NONE, "Kartenrand")


func test_slope_reduces_class_step_by_step() -> void:
	# Höhe des westlichen Nachbarn -> erwartete Klasse
	var expected: Dictionary[int, int] = {0: C.LARGE, 2: C.LARGE, 3: C.SMALL, 4: C.FLAG}
	for rise: int in expected:
		for sign: int in [-1, 1]:
			var sim: GameSim = flat_sim()
			var node: int = _center(sim)
			var west: int = sim.map.grid.neighbor(node, HexGrid.Dir.W)
			sim.map.set_height(west, sim.map.heights[west] + rise * sign)
			sim.rules.update()
			check_eq(sim.rules.classes[node], expected[rise], "Höhenunterschied %d" % (rise * sign))


func test_second_ring_limits_medium_and_large() -> void:
	var expected: Dictionary[int, int] = {2: C.LARGE, 3: C.MEDIUM, 4: C.SMALL}
	for rise: int in expected:
		var sim: GameSim = flat_sim()
		var node: int = _center(sim)
		var far: int = sim.map.grid.neighbor(sim.map.grid.neighbor(node, HexGrid.Dir.W), HexGrid.Dir.W)
		sim.map.set_height(far, sim.map.heights[far] + rise)
		sim.rules.update()
		check_eq(sim.rules.classes[node], expected[rise], "Zweiter Ring +%d" % rise)


func test_entrance_must_not_rise() -> void:
	var sim: GameSim = flat_sim()
	var node: int = _center(sim)
	var door: int = sim.map.grid.neighbor(node, HexGrid.Dir.SE)
	sim.map.set_height(door, sim.map.heights[door] + 2)
	sim.rules.update()
	check_eq(sim.rules.classes[node], C.FLAG, "Eingang liegt zu hoch")
	sim.map.set_height(door, sim.map.heights[node] - 2)
	sim.rules.update()
	check_eq(sim.rules.classes[node], C.LARGE, "Eingang darf tiefer liegen")


func test_every_terrain_gives_its_class() -> void:
	var expected: Dictionary[int, int] = {
		WorldMap.Terrain.MEADOW: C.LARGE,
		WorldMap.Terrain.FOREST: C.LARGE,
		WorldMap.Terrain.MOUNTAIN: C.MINE,
		WorldMap.Terrain.SAND: C.FLAG,
		WorldMap.Terrain.SWAMP: C.NONE,
		WorldMap.Terrain.WATER: C.NONE,
		WorldMap.Terrain.SNOW: C.NONE,
	}
	for kind: int in expected:
		var sim: GameSim = flat_sim()
		_paint(sim, _center(sim), 3, kind)
		check_eq(sim.rules.classes[_center(sim)], expected[kind], GameData.TERRAIN_IDS[kind])


func test_single_foreign_triangle_blocks_buildings_but_not_flags() -> void:
	var sim: GameSim = flat_sim()
	var node: int = _center(sim)
	sim.map.set_terrain(sim.map.grid.triangles_around(node)[2], WorldMap.Terrain.SWAMP)
	sim.rules.update()
	check_eq(sim.rules.classes[node], C.FLAG, "Ein Sumpfdreieck")
	check_eq(sim.rules.check_building(node, 0, C.SMALL), R.BAD_GROUND, "Begründung")


func test_neighbor_objects_limit_size() -> void:
	var sim: GameSim = flat_sim()
	var node: int = _center(sim)
	sim.map.set_object(sim.map.grid.neighbor(node, HexGrid.Dir.NW), WorldMap.Obj.TREE)
	sim.rules.update()
	check_eq(sim.rules.classes[node], C.MEDIUM, "Baum daneben")
	sim.map.set_object(sim.map.grid.neighbor(node, HexGrid.Dir.SE), WorldMap.Obj.ROCK, 3)
	sim.rules.update()
	check_eq(sim.rules.classes[node], C.FLAG, "Eingang verstellt")
	check_eq(sim.rules.check_building(node, 0, C.SMALL), R.NO_FLAG_SPOT, "Begründung")


func test_flags_keep_two_edges_distance() -> void:
	var sim: GameSim = flat_sim()
	var node: int = _center(sim)
	order(sim, SimCommand.Kind.PLACE_FLAG, node)
	check_eq(sim.map.object_kind[node], WorldMap.Obj.FLAG, "Flagge steht")
	for near: int in sim.map.grid.ring(node, 1):
		check_eq(sim.rules.check_flag(near, 0), R.FLAG_TOO_CLOSE, "Abstand 1")
	for far: int in sim.map.grid.ring(node, 2):
		check_eq(sim.rules.check_flag(far, 0), R.OK, "Abstand 2")


func test_territory_and_border() -> void:
	var sim: GameSim = flat_sim()
	var node: int = _center(sim)
	sim.map.owner.fill(WorldMap.NO_OWNER)
	for near: int in sim.map.grid.nodes_in_radius(node, 4):
		sim.map.set_owner(near, 0)
	sim.rules.recompute_all()
	check_eq(sim.rules.classes[node], C.LARGE, "Mitte des Gebiets")
	for near: int in sim.map.grid.ring(node, 4):
		check_eq(sim.rules.classes[near], C.NONE, "Grenzknoten")
		check_eq(sim.rules.check_flag(near, 0), R.BORDER, "Grenze")
	for near: int in sim.map.grid.ring(node, 5):
		check_eq(sim.rules.check_flag(near, 0), R.OUTSIDE_TERRITORY, "Außerhalb")
	check_eq(sim.rules.check_building(node, 1, C.SMALL), R.OUTSIDE_TERRITORY, "Fremder Spieler")


func test_harbor_needs_large_water() -> void:
	var sim: GameSim = flat_sim(32)
	var grid: HexGrid = sim.map.grid
	var node: int = grid.index(8, 15)
	# Kleiner Teich: zu wenig Wasser.
	for near: int in grid.nodes_in_radius(grid.index(12, 15), 1):
		for triangle: int in grid.triangles_around(near):
			sim.map.set_terrain(triangle, WorldMap.Terrain.WATER)
	var pond: BuildRules = BuildRules.new(sim.map, sim.data)
	check_eq(pond.check_building(node, 0, C.HARBOR), R.NO_COAST, "Teich genügt nicht")
	# Offenes Meer im Osten.
	for y: int in range(1, 31):
		for x: int in range(11, 31):
			for triangle: int in grid.triangles_around(grid.index(x, y)):
				sim.map.set_terrain(triangle, WorldMap.Terrain.WATER)
	var sea: BuildRules = BuildRules.new(sim.map, sim.data)
	check_eq(sea.classes[node], C.HARBOR, "Küste mit offenem Wasser")
	check_eq(sea.classes[grid.index(4, 15)], C.LARGE, "Weiter im Landesinneren")
	check(BuildRules.class_allows(C.HARBOR, C.LARGE), "Hafenplatz erlaubt auch große Gebäude")


## Die schrittweise Aktualisierung muss immer der Vollberechnung entsprechen.
func test_incremental_update_equals_full_recompute() -> void:
	var sim: GameSim = GameSim.new_game(GameData.load_default(), 5, 48, 2)
	var rng: SimRng = SimRng.new(99)
	var inside: PackedInt32Array = sim.map.grid.nodes_in_radius(sim.map.starts[0], 9)
	for round_index: int in 400:
		var node: int = inside[rng.below(inside.size())]
		match rng.below(6):
			0:
				sim.map.set_height(node, 10 + rng.below(8))
			1:
				sim.map.set_owner(node, 0 if rng.percent(80) else WorldMap.NO_OWNER)
			2:
				sim.map.set_terrain(node * 2 + rng.below(2), [0, 1, 2, 3, 4, 6][rng.below(6)])
			3:
				order(sim, SimCommand.Kind.PLACE_FLAG, node)
			4:
				order(sim, SimCommand.Kind.PLACE_BUILDING, node, sim.data.building_order[rng.below(29)])
			5:
				order(sim, SimCommand.Kind.DEMOLISH, node)
		sim.rules.update()
		if round_index % 20 == 0:
			var live: PackedByteArray = sim.rules.classes.duplicate()
			sim.rules.recompute_all()
			check(live == sim.rules.classes, "Abweichung in Runde %d" % round_index)
	check(not sim.buildings.is_empty(), "Test hat tatsächlich gebaut")


## Angezeigte Klasse und Prüfung beim Bauen dürfen sich nie widersprechen.
func test_displayed_class_matches_placement_check() -> void:
	var sim: GameSim = GameSim.new_game(GameData.load_default(), 11, 64, 2)
	for player: int in 2:
		for node: int in sim.map.grid.nodes_in_radius(sim.map.starts[player], 9):
			for size: int in [C.SMALL, C.MEDIUM, C.LARGE, C.MINE, C.HARBOR]:
				check_eq(sim.rules.check_building(node, player, size) == R.OK,
					BuildRules.class_allows(sim.rules.classes[node], size), "Knoten %d Größe %d" % [node, size])
