extends TransportCase
## Zufälliges Bauen und Abreißen unter Last, mit Speichern unterwegs.
## Je Startwert eine Testdatei, damit sie parallel laufen.


func _check_random_network(seeds: Array[int]) -> void:
	var data: GameData = GameData.load_default()
	for seed_value: int in seeds:
		var sim: GameSim = GameSim.new_game(data, 40 + seed_value, 64, 2)
		var rng: SimRng = SimRng.new(seed_value)
		_random_play(sim, rng, 6000)
		check(_sum(sim.transport.delivered[0]) + _sum(sim.transport.delivered[1]) > 20, "Es wurde geliefert (%d)" % (_sum(sim.transport.delivered[0]) + _sum(sim.transport.delivered[1])))
		check(not sim.transport.wares.is_empty(), "Beim Speichern sind Waren unterwegs")
		var loaded: SaveGame.LoadResult = SaveGame.decode(data, SaveGame.encode(sim))
		check_eq(loaded.error, "", "Laden")
		check_eq(loaded.sim.checksum(), sim.checksum(), "Gleicher Zustand nach dem Laden")
		var again: SimRng = SimRng.new(1)
		again.state = rng.state
		_random_play(sim, rng, 3000)
		_random_play(loaded.sim, again, 3000)
		check_eq(loaded.sim.checksum(), sim.checksum(), "Gleicher Verlauf nach dem Laden")


func _random_play(sim: GameSim, rng: SimRng, ticks: int) -> void:
	for i: int in ticks:
		if i % 25 == 0:
			var player: int = rng.below(2)
			var near: PackedInt32Array = sim.map.grid.nodes_in_radius(sim.map.starts[player], 8)
			var node: int = near[rng.below(near.size())]
			var other: int = near[rng.below(near.size())]
			var roll: int = rng.below(100)
			if roll < 45:
				var path: PackedInt32Array = sim.transport.rules.find_path(node, other, player)
				sim.queue(SimCommand.road(player, path, rng.percent(60)))
			elif roll < 57:
				sim.queue(SimCommand.create(K.PLACE_BUILDING, player, node, &"holzfaeller"))
			elif roll < 65:
				sim.queue(SimCommand.create(K.DEMOLISH, player, node))
			else:
				var flags: Array[int] = sim.transport.network.flags.keys()
				if not flags.is_empty():
					var kind: int = K.DEV_SET_SOURCE if roll < 90 else K.DEV_SET_SINK
					sim.queue(SimCommand.create(kind, player, flags[rng.below(flags.size())], sim.data.wares[rng.below(sim.data.wares.size())].id))
		sim.step()
		if i % 40 == 0:
			_check_all(sim, "Takt %d" % sim.tick)
