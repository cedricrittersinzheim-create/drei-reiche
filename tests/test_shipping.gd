extends SeaCase


func test_courses_cross_open_water_only() -> void:
	var sim: GameSim = _two_coasts()
	var routes: SeaRoutes = sim.shipping.routes
	var from: int = routes.anchor_of(sim.map.grid.index(SHORE - 1, ROW))
	var to: int = routes.anchor_of(sim.map.grid.index(FAR_SHORE + 1, ROW + 9))
	var course: PackedInt32Array = routes.course(from, to)
	check(course.size() == routes.distance(from, to) + 1 and course.size() > 9, "Kürzester Kurs (%d Knoten)" % course.size())
	check(course[0] == from and course[course.size() - 1] == to, "Anfang und Ende")
	for i: int in range(1, course.size()):
		check_eq(sim.map.grid.distance(course[i - 1], course[i]), 1, "Lückenlos")
		check(sim.rules.seas[course[i]] > 0, "Nur über Wasser")
	check_eq(routes.course(from, sim.map.starts[0]).size(), 0, "Kein Kurs an Land")
	check_eq(routes.anchor_of(sim.map.starts[0]), HexGrid.NONE, "Im Binnenland gibt es keinen Ankerplatz")
	var gangway: PackedInt32Array = routes.gangway(sim.map.grid.index(SHORE - 1, ROW), from)
	check_eq(gangway.size() - 1, sim.map.grid.distance(gangway[0], from), "Der Steg ist gerade")


func test_shipyard_builds_the_wanted_ships() -> void:
	var sim: GameSim = _two_coasts()
	check_eq(sim.check_placement(_offset(sim, Vector2i(3, 0)), 0, &"werft"), BuildRules.Reason.NO_COAST, "Keine Werft im Binnenland")
	var yard: Building = _ready_house(sim, &"werft", Vector2i(SHORE - 2 - 11, 2))
	_give(sim, &"bretter", 60)
	sim.queue(SimCommand.setting(K.SET_SHIPS, 0, &"", 2))
	var before: int = sim.transport.used[0][sim.data.ware_index(&"bretter")]
	_until(sim, 9000, func() -> bool: return sim.shipping.ships.size() == 2, "Zwei Schiffe entstehen")
	var parts: int = sim.transport.houses.def_of(yard).work.ship_parts
	check_eq(sim.transport.used[0][sim.data.ware_index(&"bretter")] - before, parts * 2, "Verbrauchte Bretter")
	_run(sim, 1500)
	check_eq(sim.shipping.ships.size(), 2, "Mehr sind nicht gewünscht")
	check_eq(sim.economy.production.obstacle(yard), Production.Obstacle.ENOUGH_SHIPS, "Die Werft nennt den Grund")
	_check_reload(sim, "Nach dem Schiffbau")


func test_goods_and_people_cross_the_sea_piece_by_piece() -> void:
	var sim: GameSim = _two_coasts()
	var home: Building = _home_harbor(sim, 1)
	var far: Building = _far_harbor(sim)
	_give(sim, &"bretter", 40)
	var total: int = people(sim, 0)
	# Drüben entsteht ein Holzfäller; alles dafür muss übers Meer.
	var node: int = far.node + 5 * WIDTH + 1
	order(sim, K.PLACE_BUILDING, node, &"holzfaeller")
	var hut: Building = sim.buildings.get(sim.map.object_ref[node])
	check(hut != null, "Bauplatz drüben")
	_road(sim, sim.transport.houses.flag_of(far), sim.transport.houses.flag_of(hut), true)
	var ship: Ship = sim.shipping.ships.values()[0]
	_until(sim, 4000, func() -> bool: return ship.moving.size() >= 2, "Mehrere Lasten zugleich auf dem Steg")
	_check_reload(sim, "Beim Laden")
	_until(sim, 1500, func() -> bool: return ship.is_sailing() and not ship.is_empty(), "Beladen auf See")
	check(ship.cargo.size() <= sim.data.ship_capacity, "Nicht überladen")
	_check_reload(sim, "Auf See")
	_until(sim, 3000, func() -> bool: return ship.task == Ship.Task.UNLOAD and not ship.moving.is_empty(), "Löschen")
	_check_reload(sim, "Beim Löschen")
	_until(sim, 12000, func() -> bool: return hut.phase == Building.Phase.DONE and hut.crew != 0, "Der Holzfäller drüben arbeitet")
	check(people(sim, 0) >= total, "Niemand ging verloren")
	check(sim.transport.houses.soldier_count(far) >= 1, "Der Hafen bekam eine Wache")
	check(home.packed.size() < 60, "Es wird nicht maßlos gepackt")


func test_surplus_returns_and_nothing_bounces() -> void:
	var sim: GameSim = _two_coasts()
	_home_harbor(sim, 1)
	var far: Building = _far_harbor(sim)
	# Bier liegt drüben; ausgebildet wird im Hauptquartier.
	var beer: int = sim.data.ware_index(&"bier")
	far.stock[beer] += 6
	sim.transport.created[0][beer] += 6
	_until(sim, 9000, func() -> bool: return _hq(sim).stock[beer] + sim.transport.used[0][beer] >= 6, "Bier kommt zum Hauptquartier")
	_run(sim, 1500)
	var ship: Ship = sim.shipping.ships.values()[0]
	for i: int in 2000:
		sim.step()
		if not ship.is_empty():
			break
	check(ship.is_empty(), "Ist alles versorgt, fährt kein Schiff mehr")


func test_losing_a_harbor_strands_nobody() -> void:
	var sim: GameSim = _two_coasts()
	var home: Building = _home_harbor(sim, 1)
	var far: Building = _far_harbor(sim)
	var ship: Ship = sim.shipping.ships.values()[0]
	var total: int = people(sim, 0)
	_until(sim, 5000, func() -> bool: return ship.is_sailing() and not ship.is_empty(), "Unterwegs")
	sim.territory.raze(far.id)
	_check_all(sim, "Zielhafen weg")
	_until(sim, 4000, func() -> bool: return ship.is_empty() and ship.task == Ship.Task.IDLE, "Das Schiff bringt alles zurück")
	check(people(sim, 0) >= total, "Alle leben")
	# Auch der Heimathafen fällt, während etwas gepackt ist.
	home.packed.append(Vector2i(Ship.PERSON, 0))
	home.settlers -= 1
	total = people(sim, 0)
	order(sim, K.DEMOLISH, home.node)
	_check_all(sim, "Kein Hafen mehr")
	check(people(sim, 0) >= total, "Gepackte Reisende laufen heim")
	_run(sim, 500)
	_check_all(sim, "Danach")
