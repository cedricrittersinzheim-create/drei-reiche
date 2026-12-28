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
		var before: Vector2i = Vector2i(people(sim, 0), people(sim, 1))
		if i % 25 == 0:
			var player: int = rng.below(2)
			var near: PackedInt32Array = sim.map.grid.nodes_in_radius(sim.map.starts[player], 8)
			var node: int = near[rng.below(near.size())]
			var other: int = near[rng.below(near.size())]
			var roll: int = rng.below(100)
			# Träger kommen nur über Straßen, die am Hauptquartier hängen.
			if roll < 20:
				node = sim.map.grid.neighbor(sim.map.starts[player], HexGrid.Dir.SE)
			if roll < 45:
				var path: PackedInt32Array = sim.transport.rules.find_path(node, other, player)
				sim.queue(SimCommand.road(player, path, rng.percent(60)))
			elif roll < 57:
				var types: Array[StringName] = sim.data.building_order
				sim.queue(SimCommand.create(K.PLACE_BUILDING, player, node, types[rng.below(types.size())]))
				_random_setting(sim, rng, player)
			elif roll < 65:
				sim.queue(SimCommand.create(K.DEMOLISH, player, node))
			else:
				var flags: Array[int] = sim.transport.network.flags.keys()
				if not flags.is_empty():
					var kind: int = K.DEV_SET_SOURCE if roll < 90 else K.DEV_SET_SINK
					sim.queue(SimCommand.create(kind, player, flags[rng.below(flags.size())], sim.data.wares[rng.below(sim.data.wares.size())].id))
		sim.step()
		var grown: Vector2i = Vector2i(people(sim, 0), people(sim, 1)) - before
		var newcomers: int = 1 if sim.tick % sim.data.population_arrival == 0 else 0
		check(grown.x in [0, newcomers] and grown.y in [0, newcomers], "Takt %d: Menschen %s" % [sim.tick, grown])
		if i % 40 == 0:
			_check_all(sim, "Takt %d" % sim.tick)


func _random_setting(sim: GameSim, rng: SimRng, player: int) -> void:
	var ware: StringName = sim.data.wares[rng.below(sim.data.wares.size())].id
	var house: StringName = sim.data.building_order[rng.below(sim.data.building_order.size())]
	sim.queue(SimCommand.setting(K.SET_STOCK_LIMIT, player, ware, rng.between(-1, 20)))
	sim.queue(SimCommand.setting(K.SET_TOOL_TARGET, player, ware, rng.below(5)))
	sim.queue(SimCommand.setting(K.SET_SHARE, player, StringName("%s:%s" % [ware, house]), rng.below(6)))
	var flags: Array[int] = sim.transport.network.flags.keys()
	sim.queue(SimCommand.create(K.SEND_GEOLOGIST, player, flags[rng.below(flags.size())]))
