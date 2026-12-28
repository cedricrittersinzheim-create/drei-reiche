extends TransportCase
## Verkehr unter Last: Staus, Teilung, Lasttiere, Reihenfolge.


func test_flag_on_busy_road_keeps_every_ware() -> void:
	# Teilt die Straße in jedem Bewegungszustand des Trägers.
	for delay: int in range(0, 420, 7):
		var sim: GameSim = flat_sim()
		var a: int = sim.map.grid.index(5, 12)
		_road(sim, a, a + 7)
		_depot(sim, K.DEV_SET_SINK, a + 7)
		_depot(sim, K.DEV_SET_SOURCE, a)
		_run(sim, delay)
		order(sim, K.PLACE_FLAG, a + 2 + delay / 7 % 4)
		var errors: PackedStringArray = consistency_errors(sim)
		_run(sim, 900)
		errors.append_array(consistency_errors(sim))
		check_eq(errors, PackedStringArray(), "Teilung nach %d Takten" % delay)
		check_eq(_sum(sim.transport.lost[0]), 0, "Nichts verloren")
		check_eq(sim.transport.network.segments.size(), 2, "Zwei Abschnitte")
		check(sim.transport.delivered[0][0] > 0, "Der Verkehr läuft weiter")


func test_full_ring_dissolves() -> void:
	var sim: GameSim = flat_sim(32)
	var grid: HexGrid = sim.map.grid
	var corners: PackedInt32Array = PackedInt32Array([
		grid.index(12, 8), grid.index(20, 8), grid.index(23, 15), grid.index(16, 22), grid.index(9, 15)])
	for i: int in 5:
		_road(sim, corners[i], corners[(i + 1) % 5])
	check_eq(sim.transport.network.segments.size(), 5, "Ring gebaut")
	for corner: int in corners:
		_depot(sim, K.DEV_SET_SINK, corner)
	var expected: int = 0
	for i: int in 5:
		var flag: RoadFlag = sim.transport.network.flags[corners[i]]
		for k: int in sim.data.flag_capacity:
			var ware: Ware = Ware.new()
			ware.id = sim.transport.next_ware_id
			sim.transport.next_ware_id += 1
			ware.node = flag.node
			ware.target = corners[(i + 2) % 5]
			sim.transport.wares[ware.id] = ware
			sim.transport.created[0][0] += 1
			flag.wares.append(ware.id)
			expected += 1
	for i: int in 12000:
		sim.step()
		if i % 50 == 0:
			_check_all(sim, "Stau, Takt %d" % i)
	check_eq(_sum(sim.transport.delivered[0]), expected, "Alle Waren angekommen")


func test_two_full_neighbours_swap() -> void:
	var sim: GameSim = flat_sim()
	var a: int = sim.map.grid.index(8, 12)
	_road(sim, a - 4, a)
	_road(sim, a, a + 4)
	_road(sim, a + 4, a + 8)
	_depot(sim, K.DEV_SET_SINK, a - 4)
	_depot(sim, K.DEV_SET_SINK, a + 8)
	for entry: Array in [[a, a + 8], [a + 4, a - 4]]:
		for k: int in sim.data.flag_capacity:
			var ware: Ware = Ware.new()
			ware.id = sim.transport.next_ware_id
			sim.transport.next_ware_id += 1
			ware.node = entry[0]
			ware.target = entry[1]
			sim.transport.wares[ware.id] = ware
			sim.transport.created[0][0] += 1
			sim.transport.network.flags[ware.node].wares.append(ware.id)
	for i: int in 8000:
		sim.step()
		if i % 20 == 0:
			_check_all(sim, "Tausch, Takt %d" % i)
	check_eq(_sum(sim.transport.delivered[0]), 16, "Alle Waren angekommen")


## Zwei volle Zuflüsse belegen jeden Platz an der Kreuzung sofort neu. Trotzdem
## muss weiterkommen, was gegen den Strom will.
func test_counter_traffic_is_not_starved() -> void:
	var sim: GameSim = flat_sim(32)
	var grid: HexGrid = sim.map.grid
	var hub: int = grid.index(12, 12)
	var goal: int = hub - 4
	var far: int = hub + 4
	var arms: PackedInt32Array = PackedInt32Array([grid.index(12, 8), grid.index(12, 16)])
	_road(sim, goal, hub)
	_road(sim, hub, far)
	for arm: int in arms:
		_road(sim, arm, hub)
	_depot(sim, K.DEV_SET_SINK, goal)
	_depot(sim, K.DEV_SET_SINK, far)
	for i: int in 9000:
		for arm: int in arms:
			var flag: RoadFlag = sim.transport.network.flags[arm]
			while flag.wares.size() < sim.data.flag_capacity and sim.transport.has_room(flag):
				_put(sim, arm, goal)
		if i == 4000:
			for k: int in 4:
				_put(sim, goal, far)
		sim.step()
		if i % 100 == 0:
			_check_all(sim, "Gegenstrom, Takt %d" % i)
	for ware: Ware in sim.transport.wares.values():
		check(ware.target != far, "Alles kam gegen den Strom an")
	check(sim.transport.delivered[0][0] > 40, "Auch der Hauptstrom fließt (%d)" % sim.transport.delivered[0][0])


func _put(sim: GameSim, node: int, target: int) -> void:
	var ware: Ware = Ware.new()
	ware.id = sim.transport.next_ware_id
	sim.transport.next_ware_id += 1
	ware.node = node
	ware.target = target
	sim.transport.wares[ware.id] = ware
	sim.transport.created[0][0] += 1
	sim.transport.network.flags[node].wares.append(ware.id)


func test_lasting_load_brings_a_pack_animal() -> void:
	var sim: GameSim = flat_sim()
	var a: int = sim.map.grid.index(4, 12)
	_road(sim, a, a + 8)
	_road(sim, a, a - 2)
	_depot(sim, K.DEV_SET_SINK, a + 8)
	_depot(sim, K.DEV_SET_SOURCE, a)
	_run(sim, sim.data.load_window * 2 + 5)
	var network: RoadNetwork = sim.transport.network
	check_eq(network.segments[1].carriers.size(), 2, "Lasttier auf der überlasteten Straße")
	check_eq(network.segments[2].carriers.size(), 1, "Keins auf der leeren Straße")
	var before: int = sim.transport.delivered[0][0]
	_run(sim, 4000)
	var alone: GameSim = flat_sim()
	alone.data.pack_animal_load = 101
	_road(alone, a, a + 8)
	_depot(alone, K.DEV_SET_SINK, a + 8)
	_depot(alone, K.DEV_SET_SOURCE, a)
	_run(alone, sim.data.load_window * 2 + 5)
	var alone_before: int = alone.transport.delivered[0][0]
	_run(alone, 4000)
	check(sim.transport.delivered[0][0] - before > (alone.transport.delivered[0][0] - alone_before) * 3 / 2, "Deutlich mehr Durchsatz")
	_check_all(sim, "Mit Lasttier")


func test_transport_order_decides_who_goes_first() -> void:
	var sim: GameSim = flat_sim()
	var grid: HexGrid = sim.map.grid
	var hub: int = grid.index(10, 12)
	_road(sim, hub, hub + 8)
	_road(sim, grid.index(7, 8), hub)
	_road(sim, grid.index(7, 16), hub)
	_depot(sim, K.DEV_SET_SINK, hub + 8)
	_depot(sim, K.DEV_SET_SOURCE, grid.index(7, 8), &"staemme")
	_depot(sim, K.DEV_SET_SOURCE, grid.index(7, 16), &"kohle")
	sim.data.pack_animal_load = 101
	sim.queue(SimCommand.transport_rank(0, &"kohle", 0))
	sim.step()
	var coal: int = sim.data.ware_index(&"kohle")
	check_eq(sim.transport.transport_order(0)[0], coal, "Kohle steht vorn")
	check_eq(sim.transport.transport_order(0)[1], 0, "Stämme rücken auf")
	_run(sim, 6000)
	check(sim.transport.delivered[0][coal] > sim.transport.delivered[0][0], "Kohle kommt häufiger an")
	sim.queue(SimCommand.transport_rank(0, &"unbekannt", 0))
	sim.queue(SimCommand.transport_rank(0, &"kohle", 99))
	sim.step()
	check_eq(sim.transport.transport_order(0)[sim.data.wares.size() - 1], coal, "Zu große Ränge enden hinten")
