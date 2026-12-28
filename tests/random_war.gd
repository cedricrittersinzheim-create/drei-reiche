extends MilitaryCase
## Zwei Reiche bauen, greifen an und reißen ab, wie es der Zufall will. Zu
## jedem Zeitpunkt müssen Waren, Menschen und Land stimmen.


func _check_random_war(seeds: Array[int]) -> void:
	for seed_value: int in seeds:
		var sim: GameSim = _two_realms(28)
		var rng: SimRng = SimRng.new(seed_value)
		var copy: GameSim = null
		for player: int in 2:
			var main: Building = sim.buildings[sim.map.object_ref[sim.map.starts[player]]]
			main.soldiers[1] = 20
			for type: int in sim.data.wares.size():
				main.stock[type] += 60
				sim.transport.created[player][type] += 60
			var ahead: int = 1 if player == 0 else -1
			for side: int in [-8, 8]:
				var post: Building = _post(sim, player, &"militaer_2", Vector2i(6 * ahead, side), [Vector2i(0, 4), Vector2i(0, 4)])
				sim.queue(SimCommand.road(player, sim.transport.rules.find_path(sim.transport.houses.flag_of(main), sim.transport.houses.flag_of(post), player), true))
		var captured: int = 0
		for i: int in 7000:
			if i % 40 == 0:
				_random_order(sim, copy, rng, i / 40 % 2)
			var before: Vector2i = Vector2i(people(sim, 0), people(sim, 1))
			sim.step()
			if copy != null:
				copy.step()
			for event: GameSim.SimEvent in sim.take_events():
				captured += 1 if event.text.ends_with("erobert") else 0
			if sim.military.winner >= 0:
				break
			var grown: Vector2i = Vector2i(people(sim, 0), people(sim, 1)) - before
			var newcomers: int = 1 if sim.tick % sim.data.population_arrival == 0 else 0
			check(grown.x in [0, newcomers] and grown.y in [0, newcomers], "Takt %d: Menschen %s" % [sim.tick, grown])
			if i % 50 == 0:
				_check_all(sim, "Startwert %d, Takt %d" % [seed_value, sim.tick])
				_check_land(sim, "Startwert %d, Takt %d" % [seed_value, sim.tick])
			if i == 4000:
				copy = SaveGame.decode(sim.data, SaveGame.encode(sim)).sim
		if copy != null:
			check_eq(copy.checksum(), sim.checksum(), "Gleicher Verlauf nach dem Laden")
		check(sim.military.fallen[0] + sim.military.fallen[1] > 5, "Es wurde gekämpft")
		check(captured > 0 or sim.military.winner >= 0, "Es wurde erobert")


func _random_order(sim: GameSim, copy: GameSim, rng: SimRng, player: int) -> void:
	var orders: Array[SimCommand] = []
	var own: PackedInt32Array = PackedInt32Array()
	for node: int in sim.map.grid.count:
		if sim.map.owner[node] == player:
			own.append(node)
	var node: int = own[rng.below(own.size())]
	var roll: int = rng.below(100)
	if roll < 45:
		var types: Array[StringName] = [&"militaer_1", &"militaer_2", &"militaer_3", &"militaer_4", &"lagerhaus", &"brunnen", &"bauernhof"]
		orders.append(SimCommand.create(K.PLACE_BUILDING, player, node, types[rng.below(types.size())]))
	elif roll < 75:
		var flags: Array[int] = []
		for flag: RoadFlag in sim.transport.network.flags.values():
			if flag.player == player:
				flags.append(flag.node)
		var from: int = flags[0] if rng.percent(60) else flags[rng.below(flags.size())]
		orders.append(SimCommand.road(player, sim.transport.rules.find_path(from, flags[rng.below(flags.size())], player), true))
	elif roll < 79:
		orders.append(SimCommand.create(K.DEMOLISH, player, node))
	else:
		var targets: Array[Building] = []
		for building: Building in sim.buildings.values():
			if building.player != player and building.holds_land and sim.military.available(player, building) > 0:
				targets.append(building)
		if not targets.is_empty():
			var target: Building = targets[rng.below(targets.size())]
			orders.append(SimCommand.create(K.DEV_ADD_SCOUT, player, target.node))
			orders.append(SimCommand.at_house(K.ATTACK, player, target.node, rng.between(1, 12)))
		orders.append(SimCommand.setting(K.SET_MILITARY, player, &"border", rng.below(6)))
	for command: SimCommand in orders:
		sim.queue(command)
		if copy != null:
			copy.queue(SimCommand.from_array(command.to_array()))
