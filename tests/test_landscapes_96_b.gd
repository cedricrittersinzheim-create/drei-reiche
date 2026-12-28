extends MapStartChecks


func test_islands() -> void:
	check_starts(96, [2, 3, 4], WorldMap.Landscape.ISLANDS)


func test_same_seed_gives_the_same_map_and_palms_grow_by_the_river() -> void:
	var data: GameData = GameData.load_default()
	for landscape: int in WorldMap.Landscape.values():
		var a: GameSim = GameSim.new_game(data, 77, 64, 2, [], landscape)
		var b: GameSim = GameSim.new_game(data, 77, 64, 2, [], landscape)
		check_eq(a.checksum(), b.checksum(), "Landschaft %d ist wiederholbar" % landscape)
		var palms: int = 0
		for node: int in a.map.grid.count:
			if a.map.object_kind[node] == WorldMap.Obj.TREE and a.map.tree_species(node) == data.palm_species():
				palms += 1
		check((palms > 0) == (landscape == WorldMap.Landscape.RIVER), "Palmen nur im Flusstal (%d)" % palms)
		var copy: SaveGame.LoadResult = SaveGame.decode(data, SaveGame.encode(a))
		check_eq(copy.sim.map.landscape, landscape, "Landschaft bleibt gespeichert")
		check_eq(copy.sim.checksum(), a.checksum(), "Gleich nach dem Laden")
