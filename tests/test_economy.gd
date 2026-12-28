extends EconomyCase
## Hauptquartier, Baustellen, Siedler und die Holz- und Steinbetriebe.


func test_headquarters_holds_the_starting_goods() -> void:
	var sim: GameSim = _colony()
	var hq: Building = _hq(sim)
	check_eq(hq.stock, sim.data.start_wares, "Anfangsbestand")
	check_eq(people(sim, 0), sim.data.start_settlers + sim.data.start_soldiers, "Anfangsbevölkerung")
	check_eq(hq.animals, sim.data.start_pack_animals, "Lasttiere")
	order(sim, K.DEMOLISH, hq.node)
	order(sim, K.DEMOLISH, _hq_flag(sim))
	check(sim.buildings.has(hq.id), "Es lässt sich nicht abreißen")
	order(sim, K.PLACE_BUILDING, hq.node + 6, &"hauptquartier")
	check_eq(sim.buildings.size(), 1, "Es lässt sich nicht bauen")
	_check_all(sim, "Start")


## Der Träger läuft vom Hauptquartier zur Mitte seines Abschnitts.
func test_carrier_walks_from_headquarters() -> void:
	var sim: GameSim = _colony()
	var from: int = _hq_flag(sim)
	_road(sim, from, from + 4)
	var segment: RoadSegment = sim.transport.network.segments.values()[0]
	check(segment.carriers.is_empty(), "Anfangs unbesetzt")
	_until(sim, 20, func() -> bool: return segment.recruit != 0, "Siedler bricht auf")
	var settler: Settler = sim.economy.settlers[segment.recruit]
	var way: Array[int] = [settler.node()]
	var ticks: int = _until(sim, 400, func() -> bool:
		if sim.economy.settlers.has(settler.id) and settler.node() != way[way.size() - 1]:
			way.append(settler.node())
		return not segment.carriers.is_empty(), "Träger kommt an")
	check_eq(way.slice(0, 3), [_hq(sim).node, from, from + 1] as Array[int], "Er geht Knoten für Knoten")
	check(ticks >= sim.data.road_walk_ticks * 3 - 1, "Er braucht die volle Gehzeit (%d)" % ticks)
	check_eq(sim.transport.carriers[segment.carriers[0]].index, segment.middle(), "Er wartet in der Mitte")
	order(sim, K.DEMOLISH, from + 2)
	check_eq(people(sim, 0), sim.data.start_settlers + sim.data.start_soldiers, "Nach dem Abriss ist er noch da")
	_until(sim, 400, func() -> bool: return sim.economy.settlers.size() == 1, "Er kehrt heim")
	check_eq(_hq(sim).settlers, sim.data.start_settlers - 1, "Alle außer dem Lagerarbeiter sind frei")


func test_no_road_no_construction() -> void:
	var sim: GameSim = _colony()
	order(sim, K.PLACE_BUILDING, sim.map.starts[0] + 6, &"holzfaeller")
	_run(sim, 1000)
	var site: Building = sim.buildings.values()[1]
	check_eq(site.crew, 0, "Niemand kommt")
	check_eq(site.stock[1] + site.coming[1], 0, "Nichts ist bestellt")


func test_construction_uses_exactly_its_cost() -> void:
	var sim: GameSim = _colony()
	var site: Building = _site(sim, &"lagerhaus", Vector2i(6, 1))
	check_eq(site.phase, Building.Phase.LEVELING, "Zuerst wird eingeebnet")
	var phases: Array[int] = [site.phase]
	_until(sim, 9000, func() -> bool:
		if site.phase != phases[phases.size() - 1]:
			phases.append(site.phase)
		return _is_done(site), "Lagerhaus")
	check_eq(phases, [0, 1, 2] as Array[int], "Alle Bauphasen")
	check_eq(site.built_in.slice(0, 3), PackedInt32Array([0, 4, 3]), "Genau die Baukosten verbaut")
	check_eq(sim.transport.used[0], site.built_in, "Nichts anderes verbraucht")
	check_eq(_hq(sim).stock[1], sim.data.start_wares[1] - 4, "Rest liegt im Lager")
	_until(sim, 1500, func() -> bool: return site.crew != 0 and sim.economy.settlers[site.crew].task == Settler.Task.INSIDE, "Lagerarbeiter zieht ein")


func test_site_is_leveled_before_construction() -> void:
	var sim: GameSim = _colony()
	var node: int = sim.map.starts[0] + 6
	var grid: HexGrid = sim.map.grid
	for dir: int in [HexGrid.Dir.E, HexGrid.Dir.NE]:
		sim.map.set_height(grid.neighbor(node, dir), sim.map.heights[node] + 1)
	sim.map.set_height(grid.neighbor(node, HexGrid.Dir.SW), sim.map.heights[node] - 1)
	sim.rules.update()
	var site: Building = _site(sim, &"saegewerk", Vector2i(6, 0))
	_until(sim, 3000, func() -> bool: return site.phase == Building.Phase.CONSTRUCTION, "Planierer")
	for dir: int in HexGrid.DIR_COUNT:
		check_eq(sim.map.heights[grid.neighbor(node, dir)], sim.map.heights[node], "Nachbar %d ist eben" % dir)


func test_woodcutter_and_sawmill_supply_boards() -> void:
	var sim: GameSim = _colony()
	var hut: Building = _site(sim, &"holzfaeller", Vector2i(-7, 0))
	var mill: Building = _site(sim, &"saegewerk", Vector2i(7, 0))
	for node: int in sim.map.grid.ring(hut.node, 4):
		if sim.map.object_kind[node] == WorldMap.Obj.NONE:
			sim.map.set_object(node, WorldMap.Obj.TREE, 3 << 4)
	var trees: int = sim.map.object_kind.count(WorldMap.Obj.TREE)
	check(trees >= 10, "Genug Bäume")
	_until(sim, 9000, func() -> bool: return _is_done(hut) and _is_done(mill), "Beide Betriebe")
	var boards: int = _hq(sim).stock[1]
	_until(sim, 14000, func() -> bool: return _hq(sim).stock[1] >= boards + 8, "Bretter kommen ins Lager")
	var felled: int = trees - sim.map.object_kind.count(WorldMap.Obj.TREE)
	check(felled > 0, "Bäume gefällt")
	check_eq(sim.transport.created[0][0], sim.data.start_wares[0] + felled, "Je Baum genau ein Stamm")
	check_eq(_sum(sim.transport.lost[0]), 0, "Nichts geht verloren")


func test_forester_plants_and_trees_grow() -> void:
	var sim: GameSim = _colony()
	var lodge: Building = _site(sim, &"foerster", Vector2i(-7, 0))
	_until(sim, 6000, func() -> bool: return _is_done(lodge), "Försterei")
	_until(sim, 6000, func() -> bool: return sim.map.object_kind.count(WorldMap.Obj.TREE) >= 5, "Fünf Bäume")
	for node: int in sim.map.grid.count:
		if sim.map.object_kind[node] == WorldMap.Obj.TREE:
			check(sim.map.grid.distance(node, lodge.node) <= 5 and sim.map.growth_tick[node] > sim.tick, "Baum %d wächst im Umkreis" % node)


func test_quarry_uses_up_rock() -> void:
	var sim: GameSim = _colony()
	var hut: Building = _site(sim, &"steinmetz", Vector2i(-7, 0))
	var rock: int = sim.map.grid.ring(hut.node, 3)[0]
	for node: int in sim.map.grid.ring(hut.node, 3):
		if sim.map.object_kind[node] == WorldMap.Obj.NONE:
			rock = node
	sim.map.set_object(rock, WorldMap.Obj.ROCK, 4)
	_until(sim, 12000, func() -> bool: return hut.exhausted, "Fels erschöpft")
	check_eq(sim.map.object_kind[rock], WorldMap.Obj.NONE, "Der Fels ist weg")
	sim.take_events()
	_run(sim, 3000)
	check(sim.take_events().is_empty(), "Die Meldung wiederholt sich nicht dauernd")
	check_eq(sim.transport.created[0][2], sim.data.start_wares[2] + 4, "Je Vorrat genau ein Stein")
	_until(sim, 2000, func() -> bool: return sim.transport.wares.is_empty(), "Steine im Lager")
	check_eq(_hq(sim).stock[2], sim.data.start_wares[2] + 4, "Alle Steine sind angekommen")


## Abriss in jeder Phase: Der Siedler überlebt, Bestelltes findet zurück.
func test_demolishing_a_site_keeps_people_and_reroutes_wares() -> void:
	for delay: int in [60, 400, 900, 1300, 1800, 2600, 3500]:
		var sim: GameSim = _colony()
		var site: Building = _site(sim, &"saegewerk", Vector2i(6, 1))
		_run(sim, delay)
		var inside: int = _sum(site.stock) + (1 if site.crew != 0 and sim.economy.settlers[site.crew].load >= 0 else 0)
		order(sim, K.DEMOLISH, site.node)
		check(not sim.buildings.has(site.id), "Abgerissen")
		_until(sim, 3000, func() -> bool: return sim.transport.wares.is_empty() and sim.economy.settlers.size() == 1, "Aufgeräumt nach %d" % delay)
		check_eq(people(sim, 0), sim.data.start_settlers + sim.data.start_soldiers, "Alle Menschen noch da")
		check(_sum(sim.transport.lost[0]) <= inside + 1, "Höchstens der Bestand geht verloren")


## Ohne Straße nach Hause gehen Siedler querfeldein.
func test_cut_off_settler_walks_home() -> void:
	var sim: GameSim = _colony()
	var hut: Building = _site(sim, &"holzfaeller", Vector2i(-7, 0))
	_until(sim, 6000, func() -> bool: return _is_done(hut) and hut.crew != 0 and sim.economy.settlers[hut.crew].task == Settler.Task.INSIDE, "Holzfäller zieht ein")
	order(sim, K.DEMOLISH, sim.transport.houses.flag_of(hut))
	_until(sim, 3000, func() -> bool: return sim.economy.settlers.size() == 1, "Alle Reisenden sind zurück")
	check_eq(people(sim, 0), sim.data.start_settlers + sim.data.start_soldiers, "Niemand verschwindet")


func test_newcomers_arrive_only_when_settlers_are_scarce() -> void:
	var sim: GameSim = _colony()
	_run(sim, sim.data.population_arrival * 2)
	check_eq(people(sim, 0), sim.data.start_settlers + sim.data.start_soldiers, "Genug freie Siedler")
	_hq(sim).settlers = 0
	var before: int = people(sim, 0)
	_run(sim, sim.data.population_arrival * 3)
	check_eq(people(sim, 0), before + 3, "Je Frist zieht einer zu")


## Eine zufällige Siedlung muss sich in jedem Zustand exakt speichern lassen.
func test_saving_during_every_kind_of_work() -> void:
	var data: GameData = GameData.load_default()
	var sim: GameSim = GameSim.new_game(data, 12, 64, 1)
	var flag: int = _hq_flag(sim)
	for type: StringName in [&"holzfaeller", &"foerster", &"steinmetz", &"saegewerk"] as Array[StringName]:
		var nodes: PackedInt32Array = sim.map.grid.nodes_in_radius(sim.map.starts[0], 8)
		for node: int in nodes:
			var door: int = sim.map.grid.neighbor(node, HexGrid.Dir.SE)
			if sim.map.grid.distance(node, sim.map.starts[0]) < 4 or sim.rules.check_building(node, 0, data.buildings[type].size) != BuildRules.Reason.OK:
				continue
			var path: PackedInt32Array = sim.transport.rules.find_path(flag, door, 0)
			if sim.transport.rules.check_path(path, 0) == BuildRules.Reason.OK:
				order(sim, K.PLACE_BUILDING, node, type)
				_road(sim, flag, door, true)
				break
	check_eq(sim.buildings.size(), 5, "Vier Baustellen und das Hauptquartier")
	for round: int in 12:
		_run(sim, 700)
		var copy: SaveGame.LoadResult = SaveGame.decode(data, SaveGame.encode(sim))
		check_eq(copy.sim.checksum(), sim.checksum(), "Gleich nach dem Laden bei %d" % sim.tick)
		_run(copy.sim, 500)
		_run(sim, 500)
		check_eq(copy.sim.checksum(), sim.checksum(), "Gleicher Verlauf bis %d" % sim.tick)
		_check_all(sim, "Takt %d" % sim.tick)
	for building: Building in sim.buildings.values():
		check(_is_done(building), "%s steht" % building.type)


## Abriss eines bewohnten Lagers: Die Bewohner ziehen ins nächste.
func test_demolished_storehouse_sends_its_people_home() -> void:
	var sim: GameSim = _colony()
	var store: Building = _ready_house(sim, &"lagerhaus", Vector2i(6, 1))
	sim.transport.sites_changed()
	_hq(sim).settlers -= 5
	store.settlers += 5
	_hq(sim).animals -= 2
	store.animals += 2
	order(sim, K.DEMOLISH, store.node)
	check_eq(people(sim, 0), sim.data.start_settlers + sim.data.start_soldiers, "Niemand verschwindet")
	_until(sim, 3000, func() -> bool: return sim.economy.settlers.size() == 1, "Alle sind im Hauptquartier")
	check_eq(_hq(sim).animals, sim.data.start_pack_animals, "Auch die Lasttiere")


func test_fresh_ware_takes_over_a_waiting_order() -> void:
	var sim: GameSim = _colony()
	var mill: Building = _ready_house(sim, &"saegewerk", Vector2i(5, 0))
	var hq: Building = _hq(sim)
	var logs: int = sim.data.ware_index(&"staemme")
	var waiting: Callable = func() -> int: return hq.outbox.count(Vector2i(logs, mill.id))
	_until(sim, 200, func() -> bool: return waiting.call() > 1, "Das Lager hat Aufträge")
	var orders: int = waiting.call()
	var stock: int = hq.stock[logs]
	var coming: int = mill.coming[logs]
	var flag: RoadFlag = sim.transport.network.flags[_hq_flag(sim)]
	sim.transport.created[0][logs] += 1
	sim.transport.place_ware(logs, flag, 0, sim.tick)
	var ware: Ware = sim.transport.wares[flag.wares[-1]]
	check_eq(ware.house, mill.id, "Die frische Ware geht direkt zum Sägewerk")
	check_eq(waiting.call(), orders - 1, "Ein Auftrag weniger")
	check_eq(hq.stock[logs], stock + 1, "Das Lager behält seine")
	check_eq(mill.coming[logs], coming, "Bestellt bleibt gleich viel")
	_check_all(sim, "Nach der Übernahme")
