extends TestCase
## Zwei Spielstunden mit zufälligen Befehlen aller Spieler.
## Prüft laufend, dass die Karte widerspruchsfrei bleibt.


func _check_consistency(sim: GameSim) -> void:
	var grid: HexGrid = sim.map.grid
	var parts: int = 0
	var houses: int = 0
	for node: int in grid.count:
		match sim.map.object_kind[node]:
			WorldMap.Obj.FLAG:
				for dir: int in HexGrid.DIR_COUNT:
					check(sim.map.object_kind[grid.neighbor(node, dir)] != WorldMap.Obj.FLAG, "Flaggenabstand an %d" % node)
			WorldMap.Obj.BUILDING:
				houses += 1
				check_eq(sim.buildings[sim.map.object_ref[node]].node, node, "Verweis auf Gebäude")
				check_eq(sim.map.object_kind[grid.neighbor(node, HexGrid.Dir.SE)], WorldMap.Obj.FLAG, "Flagge am Eingang")
			WorldMap.Obj.BUILDING_PART:
				parts += 1
				check(sim.buildings.has(sim.map.object_ref[node]), "Nebenfläche ohne Gebäude")
	check_eq(houses, sim.buildings.size(), "Gebäudezahl")
	var expected_parts: int = 0
	for building: Building in sim.buildings.values():
		expected_parts += sim.rules.footprint(building.node, sim.transport.houses.def_of(building).size).size()
	check_eq(parts, expected_parts, "Nebenflächen")
	var live: PackedByteArray = sim.rules.classes.duplicate()
	sim.rules.recompute_all()
	check(live == sim.rules.classes, "Bauklassen aktuell")


func test_two_hours_of_play() -> void:
	var sim: GameSim = GameSim.new_game(GameData.load_default(), 4711, 96, 4)
	var rng: SimRng = SimRng.new(1)
	var ticks: int = 2 * 3600 * sim.data.ticks_per_second
	var built: int = 0
	for i: int in ticks:
		if i % 10 == 0:
			var player: int = rng.below(4)
			var near: PackedInt32Array = sim.map.grid.nodes_in_radius(sim.map.starts[player], 10)
			var kind: int = [SimCommand.Kind.PLACE_FLAG, SimCommand.Kind.PLACE_BUILDING, SimCommand.Kind.DEMOLISH][rng.below(3)]
			sim.queue(SimCommand.create(kind, player, near[rng.below(near.size())], sim.data.building_order[rng.below(29)]))
		sim.step()
		built = maxi(built, sim.buildings.size())
		if i % 7200 == 0:
			_check_consistency(sim)
	_check_consistency(sim)
	check_eq(sim.tick, ticks, "Alle Takte gelaufen")
	check(built > 20, "Es wurde wirklich gebaut (%d)" % built)
