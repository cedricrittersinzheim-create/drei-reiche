extends TransportCase
## Straßen, Routen, Träger und Waren auf ebenen Karten.

const R: Dictionary = BuildRules.Reason


func test_road_sets_flags_and_blocks_buildings() -> void:
	var sim: GameSim = flat_sim()
	var grid: HexGrid = sim.map.grid
	var a: int = grid.index(6, 12)
	var b: int = grid.index(12, 12)
	_road(sim, a, b)
	check_eq(sim.transport.network.segments.size(), 1, "Ein Abschnitt")
	check_eq(sim.map.object_kind[a], WorldMap.Obj.FLAG, "Flagge am Anfang entsteht mit")
	check_eq(sim.map.object_kind[b], WorldMap.Obj.FLAG, "Flagge am Ende entsteht mit")
	check_eq(sim.map.object_kind[a + 3], WorldMap.Obj.ROAD, "Straße belegt Knoten")
	check_eq(sim.rules.check_building(a + 3, 0, BuildRules.BuildClass.SMALL), R.OCCUPIED, "Kein Gebäude auf der Straße")
	check_eq(sim.rules.classes[a + 3], BuildRules.BuildClass.FLAG, "Eine Flagge darf dorthin")
	var above: int = grid.neighbor(a + 3, HexGrid.Dir.NW)
	check(sim.rules.classes[above] >= BuildRules.BuildClass.LARGE, "Neben der Straße passt ein großes Gebäude")
	order(sim, K.PLACE_BUILDING, above, &"bauernhof")
	check_eq(sim.transport.network.segments.size(), 2, "Seine Flagge teilt die Straße")
	_check_all(sim, "Nach dem Bau")
	order(sim, K.DEMOLISH, a + 3)
	check_eq(sim.transport.network.segments.size(), 0, "Flagge weg, beide Abschnitte weg")
	order(sim, K.DEMOLISH, a)
	order(sim, K.DEMOLISH, b)
	check_eq(sim.map.object_kind.count(WorldMap.Obj.NONE), grid.count, "Karte wieder leer")
	_check_all(sim, "Nach dem Abriss")


func test_invalid_roads_are_rejected() -> void:
	var sim: GameSim = flat_sim()
	var grid: HexGrid = sim.map.grid
	var a: int = grid.index(6, 12)
	var road_rules: RoadRules = sim.transport.rules
	var cases: Array[Array] = [
		[PackedInt32Array(), R.ROAD_TOO_SHORT], [PackedInt32Array([a, a + 1]), R.ROAD_TOO_SHORT],
		[PackedInt32Array([a, a + 1, a + 3]), R.NO_ROUTE], [PackedInt32Array([a, a + 1, a + 2, a + 1]), R.FLAG_TOO_CLOSE],
		[PackedInt32Array([a, a + 1, a, a + 1, a + 2]), R.NO_ROUTE], [PackedInt32Array([a, -7, 999999]), R.OUTSIDE_TERRITORY],
	]
	for entry: Array in cases:
		check_eq(road_rules.check_path(entry[0], 0), entry[1], "Weg %s" % [entry[0]])
		sim.queue(SimCommand.road(0, entry[0]))
		sim.step()
	check_eq(sim.map.object_kind.count(WorldMap.Obj.NONE), grid.count, "Nichts gebaut")
	check(road_rules.check_path(PackedInt32Array([a, a + 1, a + 2]), 1) != R.OK, "Fremdes Gebiet")
	var long: PackedInt32Array = PackedInt32Array()
	for y: int in [4, 5, 6]:
		for x: int in range(2, 21):
			long.append(grid.index(x if y != 5 else 22 - x, y))
	check_eq(road_rules.check_path(long, 0), R.ROAD_TOO_LONG, "Zu lang")


func test_path_avoids_obstacles_water_and_steps() -> void:
	var sim: GameSim = flat_sim()
	var grid: HexGrid = sim.map.grid
	var a: int = grid.index(6, 12)
	var b: int = grid.index(12, 12)
	check_eq(sim.transport.rules.find_path(a, b, 0).size(), 7, "Gerader Weg")
	# Eine Wand aus Bäumen, einer Stufe und Wasser mit einer Lücke bei Reihe 18.
	for y: int in range(1, 23):
		if y == 18:
			continue
		var node: int = grid.index(9, y)
		match y % 3:
			0:
				sim.map.set_object(node, WorldMap.Obj.TREE)
			1:
				sim.map.set_height(node, sim.map.heights[node] + 9)
			2:
				for triangle: int in grid.triangles_around(node):
					sim.map.set_terrain(triangle, WorldMap.Terrain.WATER)
	sim.rules.update()
	var path: PackedInt32Array = sim.transport.rules.find_path(a, b, 0)
	check(path.has(grid.index(9, 18)), "Weg führt durch die Lücke")
	check_eq(sim.transport.rules.check_path(path, 0), R.OK, "Gefundener Weg ist baubar")
	sim.map.set_object(grid.index(9, 18), WorldMap.Obj.ROCK, 3)
	sim.map.set_object(grid.index(8, 18), WorldMap.Obj.ROCK, 3)
	sim.map.set_object(grid.index(10, 18), WorldMap.Obj.ROCK, 3)
	check(sim.transport.rules.find_path(a, b, 0).is_empty(), "Geschlossene Wand")


func test_path_goes_around_a_hill_and_uphill_costs_time() -> void:
	var sim: GameSim = flat_sim()
	var grid: HexGrid = sim.map.grid
	var a: int = grid.index(6, 12)
	for near: int in grid.nodes_in_radius(grid.index(9, 12), 1):
		sim.map.set_height(near, sim.map.heights[near] + 4)
	var road_rules: RoadRules = sim.transport.rules
	var path: PackedInt32Array = road_rules.find_path(a, a + 6, 0)
	for node: int in path:
		check_eq(sim.map.heights[node], sim.map.heights[a], "Weg bleibt unten")
	check_eq(road_rules.step_ticks(a + 1, a + 2), sim.data.road_walk_ticks + 4 * sim.data.road_uphill_ticks, "Bergauf")
	check_eq(road_rules.step_ticks(a + 2, a + 1), sim.data.road_walk_ticks, "Bergab")


func test_wares_are_carried_step_by_step() -> void:
	var sim: GameSim = flat_sim()
	var a: int = sim.map.grid.index(4, 12)
	_road(sim, a, a + 4)
	_road(sim, a + 4, a + 8)
	_depot(sim, K.DEV_SET_SINK, a + 8)
	_depot(sim, K.DEV_SET_SOURCE, a)
	var first: Ware = sim.transport.wares.values()[0]
	check_eq(first.target, a + 8, "Ziel ist der Abnehmer")
	var flags_seen: Dictionary[int, bool] = {}
	var begin: int = sim.tick
	while sim.transport.wares.has(first.id) and sim.tick < 5000:
		if first.node != Ware.NOWHERE:
			flags_seen[first.node] = true
		sim.step()
	check_eq(flags_seen.keys(), [a, a + 4], "Die Ware lag an jeder Flagge des Wegs")
	check(sim.tick - begin >= 8 * sim.data.road_walk_ticks, "Sie brauchte mindestens die Gehzeit")
	_run(sim, 3000)
	check(sim.transport.delivered[0][0] > 10, "Es kommt laufend etwas an (%d)" % sim.transport.delivered[0][0])
	_check_all(sim, "Laufender Betrieb")


func test_carrier_takes_a_ware_back() -> void:
	var sim: GameSim = flat_sim()
	var a: int = sim.map.grid.index(8, 12)
	_road(sim, a, a + 4)
	_road(sim, a - 4, a)
	_road(sim, a + 4, a + 8)
	# Zwei getrennte Ströme über den mittleren Abschnitt.
	_depot(sim, K.DEV_SET_SOURCE, a, &"staemme")
	_depot(sim, K.DEV_SET_SOURCE, a + 4, &"steine")
	_depot(sim, K.DEV_SET_SINK, a - 4)
	_run(sim, 200)
	var middle: RoadSegment = sim.transport.network.segments[1]
	var carrier: Carrier = sim.transport.carriers[middle.carriers[0]]
	# Stämme nach Osten zwingen, Steine laufen weiter nach Westen.
	_depot(sim, K.DEV_SET_SINK, a + 8)
	for ware: Ware in sim.transport.wares.values():
		if ware.carrier == 0:
			ware.target = a + 8 if ware.type == 0 else a - 4
	var both_ways: int = 0
	var before: int = 0
	for i: int in 400:
		sim.step()
		if carrier.load != 0 and before != 0 and carrier.load != before:
			both_ways += 1
		before = carrier.load
	check(both_ways > 0, "Der Träger tauscht am Ende Ware gegen Ware")
	_check_all(sim, "Gegenverkehr")


func test_cached_routes_match_fresh_ones() -> void:
	var sim: GameSim = flat_sim(32)
	var grid: HexGrid = sim.map.grid
	var rng: SimRng = SimRng.new(5)
	var rebuilt_all: int = 0
	for round_index: int in 150:
		var from: int = grid.index(rng.between(3, 28), rng.between(3, 28))
		var to: int = grid.index(rng.between(3, 28), rng.between(3, 28))
		if rng.percent(70):
			_road(sim, from, to, rng.percent(50))
		else:
			order(sim, K.DEMOLISH, from)
		var network: RoadNetwork = sim.transport.network
		var fresh: RoadNetwork = RoadNetwork.from_dict(sim.transport.rules, network.to_dict())
		rebuilt_all += network.flags.size()
		var different: int = 0
		for a: int in network.flags:
			for b: int in network.flags:
				if network.next_segment(a, b) != fresh.next_segment(a, b) or network.ticks_between(a, b) != fresh.ticks_between(a, b):
					different += 1
		check_eq(different, 0, "Abweichende Routen in Runde %d" % round_index)
	check(sim.transport.network.flags.size() > 15, "Netz ist gewachsen")
	check(sim.transport.network.tables_built < rebuilt_all * 9 / 10, "Unbeteiligte Tabellen bleiben erhalten (%d von %d neu)" % [sim.transport.network.tables_built, rebuilt_all])


func test_shorter_road_changes_the_route() -> void:
	var sim: GameSim = flat_sim()
	var grid: HexGrid = sim.map.grid
	var a: int = grid.index(5, 12)
	var b: int = grid.index(13, 12)
	var detour: int = grid.index(9, 18)
	_road(sim, a, detour)
	_road(sim, detour, b)
	var long: int = sim.transport.network.ticks_between(a, b)
	check_eq(sim.transport.network.next_segment(a, b), 1, "Umweg")
	_road(sim, a, b)
	check(sim.transport.network.ticks_between(a, b) < long, "Direkte Straße ist schneller")
	check_eq(sim.transport.network.next_segment(a, b), 3, "Route wechselt")
	var on_road: int = sim.transport.network.segments[3].path[4]
	sim.map.set_height(on_road, sim.map.heights[on_road] + 2)
	var flat: int = sim.transport.network.ticks_between(a, b)
	sim.step()
	check(sim.transport.network.ticks_between(a, b) > flat, "Geländeänderung wirkt auf die Gehzeit")


func test_demolition_reroutes_or_loses_wares() -> void:
	var sim: GameSim = flat_sim()
	var grid: HexGrid = sim.map.grid
	var a: int = grid.index(5, 12)
	var b: int = grid.index(13, 12)
	var detour: int = grid.index(9, 18)
	_road(sim, a, b)
	_road(sim, a, detour)
	_road(sim, detour, b)
	_depot(sim, K.DEV_SET_SINK, b)
	_depot(sim, K.DEV_SET_SOURCE, a)
	var carrier: Carrier = sim.transport.carriers[1]
	while carrier.load == 0:
		sim.step()
	var waiting: int = sim.transport.wares.size() - 1
	check(waiting > 0, "An der Flagge warten weitere Waren")
	order(sim, K.DEMOLISH, a + 4)
	check_eq(_sum(sim.transport.lost[0]), 1, "Nur die getragene Ware geht verloren")
	_check_all(sim, "Nach dem Abriss")
	_run(sim, 2500)
	check(sim.transport.delivered[0][0] >= waiting, "Die übrigen nehmen den Umweg")
	# Jetzt ganz abschneiden: Erst warten sie, dann gehen sie verloren.
	order(sim, K.DEMOLISH, detour)
	var stranded: int = sim.transport.wares.size()
	check(stranded > 0, "Gestrandete Waren bleiben zunächst liegen")
	_run(sim, sim.data.lost_after_ticks - 100)
	check_eq(sim.transport.wares.size(), stranded, "Noch da")
	_run(sim, 200)
	check_eq(sim.transport.wares.size(), 0, "Nach der Wartezeit verloren")
	_check_all(sim, "Am Ende")


func test_new_road_rescues_stranded_wares() -> void:
	var sim: GameSim = flat_sim()
	var a: int = sim.map.grid.index(5, 12)
	_road(sim, a, a + 6)
	_depot(sim, K.DEV_SET_SINK, a + 6)
	_depot(sim, K.DEV_SET_SOURCE, a)
	_run(sim, 200)
	_depot(sim, K.DEV_CLEAR_DEPOT, a)
	order(sim, K.DEMOLISH, a + 3)
	var lost: int = _sum(sim.transport.lost[0])
	var waiting: int = sim.transport.wares.size()
	_run(sim, 1000)
	_road(sim, a, a + 6)
	_run(sim, 3000)
	check(waiting > 0 and sim.transport.wares.is_empty(), "Alle wartenden Waren angekommen")
	check_eq(_sum(sim.transport.lost[0]), lost, "Keine weitere verloren")


## Ring aus fünf Flaggen, jede voll mit Waren, die zwei Flaggen weiter wollen.
## Ohne Auflösung würde dieser Stau für immer stehen.
## Zufälliges Bauen und Abreißen unter Last, mit Speichern unterwegs.
func test_version_1_save_is_converted() -> void:
	var data: GameData = GameData.load_default()
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes("res://tests/fixtures/stand_v1.sav")
	var result: SaveGame.LoadResult = SaveGame.decode(data, bytes)
	check_eq(result.error, "", "Alter Spielstand lässt sich laden")
	var sim: GameSim = result.sim
	check_eq(sim.tick, 503, "Takt")
	check_eq(sim.buildings.size(), 5, "Drei Baustellen und zwei neue Hauptquartiere")
	check_eq(sim.transport.network.flags.size(), 5, "Flaggen übernommen")
	_check_all(sim, "Umgewandelter Stand")
	sim.take_events()
	sim.step()
	# Er zielt auf den Platz, an dem jetzt das Hauptquartier steht.
	check_eq(sim.take_events().size(), 1, "Der wartende Befehl wird ausgeführt und abgelehnt")
	var copy: SaveGame.LoadResult = SaveGame.decode(data, SaveGame.encode(sim))
	check_eq(copy.sim.checksum(), sim.checksum(), "Lässt sich im neuen Format speichern")


func test_version_2_save_is_converted() -> void:
	var data: GameData = GameData.load_default()
	var result: SaveGame.LoadResult = SaveGame.decode(data, FileAccess.get_file_as_bytes("res://tests/fixtures/stand_v2.sav"))
	check_eq(result.error, "", "Alter Spielstand lässt sich laden")
	var sim: GameSim = result.sim
	check_eq(sim.tick, 1504, "Takt")
	check_eq(sim.buildings.size(), 4, "Zwei Baustellen und zwei neue Hauptquartiere")
	check_eq(sim.transport.wares.size(), 14, "Waren unterwegs übernommen")
	check_eq(sim.transport.delivered[0][4], 9, "Gelieferte Kohle")
	_check_all(sim, "Umgewandelter Stand")
	var flags: int = sim.transport.network.flags.size()
	sim.step()
	check_eq(sim.transport.network.flags.size(), flags + 1, "Der wartende Befehl wird ausgeführt")
	_run(sim, 2000)
	check(sim.transport.delivered[0][4] > 20, "Der Verkehr läuft weiter")
	_check_all(sim, "2000 Takte später")
	var copy: SaveGame.LoadResult = SaveGame.decode(data, SaveGame.encode(sim))
	check_eq(copy.sim.checksum(), sim.checksum(), "Lässt sich im neuen Format speichern")


## Ist rund um den Start alles verbaut, wird der Startplatz selbst geräumt.
func test_old_save_without_free_site_clears_the_start() -> void:
	var sim: GameSim = flat_sim()
	var start: int = sim.map.starts[0]
	for node: int in sim.map.grid.nodes_in_radius(start, sim.data.start_territory_radius):
		if sim.rules.check_flag(node, 0) == BuildRules.Reason.OK:
			order(sim, K.PLACE_FLAG, node)
	check_eq(sim._free_site(0), HexGrid.NONE, "Kein Platz frei")
	sim.add_missing_headquarters()
	check_eq(sim.map.object_kind[start], WorldMap.Obj.BUILDING, "Hauptquartier am Startplatz")
	_check_all(sim, "Geräumt")


func test_version_3_save_is_converted() -> void:
	var data: GameData = GameData.load_default()
	var result: SaveGame.LoadResult = SaveGame.decode(data, FileAccess.get_file_as_bytes("res://tests/fixtures/stand_v3.sav"))
	check_eq(result.error, "", "Alter Spielstand lässt sich laden")
	var sim: GameSim = result.sim
	check_eq(sim.tick, 4134, "Takt")
	check_eq(sim.buildings.size(), 7, "Gebäude")
	var axe: int = data.ware_index(&"axt")
	for building: Building in sim.buildings.values():
		if building.type == &"holzfaeller":
			check_eq(sim.economy.settlers[building.crew].tool, axe, "Der Holzfäller hat seine Axt")
		if building.type == &"hauptquartier":
			check_eq(building.stock[axe], data.start_wares[axe], "Neue Anfangswaren")
	_check_all(sim, "Umgewandelter Stand")
	check(not sim.economy.wildlife.animals.is_empty(), "Es gibt Wild")
	var boards: int = sim.transport.created[0][1]
	for i: int in 20:
		_run(sim, 200)
		_check_all(sim, "Takt %d" % sim.tick)
	check(sim.transport.created[0][1] > boards, "Das Sägewerk arbeitet weiter")
	var copy: SaveGame.LoadResult = SaveGame.decode(data, SaveGame.encode(sim))
	check_eq(copy.sim.checksum(), sim.checksum(), "Lässt sich im neuen Format speichern")


## Stand aus M4: Zwei Militärgebäude ohne Besatzung, eines noch im Bau.
func test_version_4_save_is_converted() -> void:
	var data: GameData = GameData.load_default()
	var result: SaveGame.LoadResult = SaveGame.decode(data, FileAccess.get_file_as_bytes("res://tests/fixtures/stand_v4.sav"))
	check_eq(result.error, "", "Alter Spielstand lässt sich laden")
	var sim: GameSim = result.sim
	_check_all(sim, "Umgewandelter Stand")
	var post: Building = null
	for building: Building in sim.buildings.values():
		if building.type == &"militaer_1":
			post = building
		if building.type == &"hauptquartier":
			check(building.holds_land, "Das Hauptquartier hält das Gebiet")
			check_eq(building.soldiers[0], data.start_soldiers, "Anfangsbesatzung")
	check(not post.holds_land, "Noch unbesetzt")
	for i: int in 20:
		_run(sim, 100)
		_check_all(sim, "Takt %d" % sim.tick)
	check(post.holds_land, "Jetzt zieht ein Soldat ein")
	var copy: SaveGame.LoadResult = SaveGame.decode(data, SaveGame.encode(sim))
	check_eq(copy.sim.checksum(), sim.checksum(), "Lässt sich im neuen Format speichern")


## Stand aus M5: Das zweite Reich war untätig und erwacht nun.
func test_version_5_save_is_converted() -> void:
	var data: GameData = GameData.load_default()
	var result: SaveGame.LoadResult = SaveGame.decode(data, FileAccess.get_file_as_bytes("res://tests/fixtures/stand_v5.sav"))
	check_eq(result.error, "", "Alter Spielstand lässt sich laden")
	var sim: GameSim = result.sim
	_check_all(sim, "Umgewandelter Stand")
	check_eq(sim.ai.size(), 1, "Ein Computergegner")
	check_eq(sim.ai[0].player, 1, "Das zweite Reich")
	var before: int = _count_houses(sim, 1)
	_run(sim, 1500)
	_check_all(sim, "Nach dem Erwachen")
	check(_count_houses(sim, 1) > before, "Der Gegner baut")
	var copy: SaveGame.LoadResult = SaveGame.decode(data, SaveGame.encode(sim))
	check_eq(copy.sim.checksum(), sim.checksum(), "Lässt sich im neuen Format speichern")


## Stand aus M6: beide Reiche gehören zum ersten Volk, neue Waren und Schiffe fehlen noch.
func test_version_6_save_is_converted() -> void:
	var data: GameData = GameData.load_default()
	var result: SaveGame.LoadResult = SaveGame.decode(data, FileAccess.get_file_as_bytes("res://tests/fixtures/stand_v6.sav"))
	check_eq(result.error, "", "Alter Spielstand lässt sich laden")
	var sim: GameSim = result.sim
	_check_all(sim, "Umgewandelter Stand")
	check_eq(sim.transport.houses.peoples, [&"eichmark", &"eichmark"] as Array[StringName], "Das erste Volk")
	check_eq(sim.map.landscape, WorldMap.Landscape.MIXED, "Gewöhnliche Landschaft")
	check_eq(sim.buildings.size(), 19, "Alle Gebäude")
	check_eq(sim.transport.transport_order(0).size(), data.wares.size(), "Neue Waren haben einen Rang")
	check(sim.shipping.ships.is_empty(), "Noch keine Schiffe")
	check_eq(sim.transport.houses.settings[0].ships, data.default_ships, "Vorgabe für die Werft")
	_run(sim, 1500)
	_check_all(sim, "Es geht weiter")
	var copy: SaveGame.LoadResult = SaveGame.decode(data, SaveGame.encode(sim))
	check_eq(copy.sim.checksum(), sim.checksum(), "Lässt sich im neuen Format speichern")


## Stand aus M7: Insel mit zwei Computergegnern samt Schiffen.
func test_version_7_save_is_converted() -> void:
	var data: GameData = GameData.load_default()
	var result: SaveGame.LoadResult = SaveGame.decode(data, FileAccess.get_file_as_bytes("res://tests/fixtures/stand_v7.sav"))
	check_eq(result.error, "", "Alter Spielstand lässt sich laden")
	var sim: GameSim = result.sim
	_check_all(sim, "Umgewandelter Stand")
	check_eq(sim.buildings.size(), 46, "Alle Gebäude")
	check_eq(sim.shipping.ships.size(), 6, "Alle Schiffe")
	_run(sim, 1500)
	_check_all(sim, "Es geht weiter")
	var copy: SaveGame.LoadResult = SaveGame.decode(data, SaveGame.encode(sim))
	check_eq(copy.sim.checksum(), sim.checksum(), "Lässt sich im neuen Format speichern")


func _count_houses(sim: GameSim, player: int) -> int:
	return sim.buildings.values().filter(func(building: Building) -> bool: return building.player == player).size()
