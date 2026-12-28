class_name MapStartChecks
extends TestCase
## Gemeinsame Prüfung der Startplätze; auf mehrere Testdateien verteilt,
## damit sie parallel laufen.


func _count_near(sim: GameSim, start: int, radius: int, kind: int) -> int:
	var found: int = 0
	for node: int in sim.map.grid.nodes_in_radius(start, radius):
		if sim.map.object_kind[node] == kind:
			found += 1
	return found


## Jeder Startplatz muss auf jeder Karte brauchbar sein.
func check_starts(size: int, player_counts: Array[int], landscape: int = WorldMap.Landscape.MIXED) -> void:
	var data: GameData = GameData.load_default()
	for players: int in player_counts:
		for seed_value: int in 4:
			var sim: GameSim = GameSim.new_game(data, seed_value * 31 + 5, size, players, [], landscape)
			check_eq(sim.map.starts.size(), players, "Anzahl Startplätze")
			for player: int in players:
				var label: String = "Karte %d/%d/%d/%d Spieler %d" % [landscape, size, players, seed_value, player]
				var start: int = sim.map.starts[player]
				check_eq(sim.map.object_kind[start], WorldMap.Obj.BUILDING, label + ": Hauptquartier steht")
				var large: int = 0
				var buildable: int = 0
				for node: int in sim.map.grid.nodes_in_radius(start, data.start_territory_radius):
					if BuildRules.class_allows(sim.rules.classes[node], BuildRules.BuildClass.LARGE):
						large += 1
					if BuildRules.class_allows(sim.rules.classes[node], BuildRules.BuildClass.SMALL):
						buildable += 1
				check(large >= 25, "%s: nur %d große Plätze" % [label, large])
				check(buildable >= 90, "%s: nur %d Bauplätze" % [label, buildable])
				check(_count_near(sim, start, 12, WorldMap.Obj.TREE) >= 10, label + ": Bäume")
				check(_count_near(sim, start, 12, WorldMap.Obj.ROCK) >= 4, label + ": Felsen")
				var rock_nodes: int = 0
				for node: int in sim.map.grid.nodes_in_radius(start, 27):
					var pure: bool = not sim.map.grid.is_edge(node)
					for triangle: int in sim.map.grid.triangles_around(node):
						pure = pure and sim.map.terrain[triangle] == WorldMap.Terrain.MOUNTAIN
					if pure:
						rock_nodes += 1
				check(rock_nodes >= 40, "%s: nur %d Bergknoten" % [label, rock_nodes])
				var mines: Dictionary[int, int] = {}
				for node: int in sim.map.grid.nodes_in_radius(start, data.start_territory_radius):
					if sim.rules.classes[node] == BuildRules.BuildClass.MINE and sim.map.owner[node] == player:
						for near: int in sim.map.grid.nodes_in_radius(node, 2):
							if sim.map.deposit_amount(near) > 0:
								mines[sim.map.deposit_kind(near)] = mines.get(sim.map.deposit_kind(near), 0) + 1
				for kind: int in [WorldMap.Deposit.COAL, WorldMap.Deposit.IRON, WorldMap.Deposit.GOLD, WorldMap.Deposit.GRANITE]:
					check(mines.has(kind), "%s: kein Bergwerksplatz für Vorkommen %d" % [label, kind])
				sim.economy.remove(sim.map.object_ref[start])
				sim.rules.update()
				check(sim.rules.classes[start] >= BuildRules.BuildClass.LARGE, label + ": Startplatz groß")
			if landscape != WorldMap.Landscape.MIXED:
				_check_land_and_sea(sim, landscape, "Karte %d/%d/%d/%d" % [landscape, size, players, seed_value])


## Im Flusstal hängen alle Reiche zusammen, auf Inseln keines mit einem anderen.
## Überall lässt sich auf eigenem Land ein Hafen bauen.
func _check_land_and_sea(sim: GameSim, landscape: int, label: String) -> void:
	sim.map.owner.fill(0)
	sim.rules.recompute_all()
	for player: int in sim.map.starts.size():
		var land: Dictionary[int, bool] = sim.transport.rules.walkable_area(sim.map.starts[player], sim.map.grid.width * 2)
		var harbors: int = 0
		for node: int in land:
			if sim.rules.classes[node] == BuildRules.BuildClass.HARBOR:
				harbors += 1
		check(harbors >= 4, "%s Spieler %d: nur %d Hafenplätze" % [label, player, harbors])
		for other: int in sim.map.starts.size():
			if other != player:
				check_eq(land.has(sim.map.starts[other]), landscape == WorldMap.Landscape.RIVER, "%s: Landweg von %d zu %d" % [label, player, other])
