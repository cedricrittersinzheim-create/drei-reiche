extends SeaCase


func _explored(sim: GameSim) -> void:
	sim.vision[0].explored.fill(1)


func test_expedition_founds_a_harbor() -> void:
	var sim: GameSim = _two_coasts()
	var site: int = sim.map.grid.index(FAR_SHORE + 2, ROW)
	order(sim, K.SETTLE, site)
	check_eq(sim.shipping.voyages.size(), 0, "Unbekanntes Ufer")
	_explored(sim)
	order(sim, K.SETTLE, site)
	check_eq(sim.shipping.voyages.size(), 0, "Ohne Hafen keine Expedition")
	var home: Building = _home_harbor(sim, 1)
	_give(sim, &"bretter", 30)
	order(sim, K.SETTLE, sim.map.grid.index(FAR_SHORE + 9, ROW))
	check_eq(sim.shipping.voyages.size(), 0, "Nicht im Binnenland")
	order(sim, K.SETTLE, site)
	check_eq(sim.shipping.voyages.size(), 1, "Vorbereitung beginnt")
	order(sim, K.SETTLE, site)
	check_eq(sim.shipping.voyages.size(), 1, "Eine nach der anderen")
	_until(sim, 1500, func() -> bool: return home.packed.size() >= 4, "Es wird gepackt")
	_check_reload(sim, "Beim Packen")
	order(sim, K.CANCEL_VOYAGE, home.node)
	check(sim.shipping.voyages.is_empty() and home.packed.is_empty(), "Abgesagt, alles zurück im Lager")
	_check_all(sim, "Nach der Absage")
	var total: int = people(sim, 0)
	order(sim, K.SETTLE, site)
	var ship: Ship = sim.shipping.ships.values()[0]
	_until(sim, 6000, func() -> bool: return ship.task == Ship.Task.SETTLE, "Landung")
	var harbor: Building = sim.buildings[sim.map.object_ref[site]]
	check(harbor.holds_land and sim.map.owner[site + 4] == 0, "Der neue Hafen sichert Land")
	check_eq(harbor.phase, Building.Phase.CONSTRUCTION, "Er wird erst gebaut")
	_until(sim, 1500, func() -> bool: return harbor.steps_done >= 2, "Die Mannschaft baut")
	_check_reload(sim, "Beim Bau", 1500)
	_until(sim, 4000, func() -> bool: return ship.task == Ship.Task.IDLE and ship.is_empty(), "Fertig und entladen")
	check(harbor.phase == Building.Phase.DONE and harbor.settlers + (1 if harbor.crew != 0 else 0) >= 4, "Siedler wohnen dort")
	check(harbor.stock[sim.data.ware_index(&"bretter")] >= 6, "Bretter für den Anfang")
	check(people(sim, 0) >= total, "Niemand fehlt")
	check(sim.shipping.voyages.is_empty(), "Die Fahrt ist beendet")


func test_expedition_returns_when_the_site_is_taken() -> void:
	var sim: GameSim = _two_coasts()
	_explored(sim)
	_home_harbor(sim, 1)
	_give(sim, &"bretter", 30)
	var site: int = sim.map.grid.index(FAR_SHORE + 2, ROW)
	order(sim, K.SETTLE, site)
	var ship: Ship = sim.shipping.ships.values()[0]
	_until(sim, 6000, func() -> bool: return ship.voyage != 0 and ship.harbor == 0 and ship.is_sailing(), "Unterwegs")
	sim.map.set_object(site, WorldMap.Obj.ROCK, 3)
	_until(sim, 4000, func() -> bool: return ship.is_empty() and ship.task == Ship.Task.IDLE, "Sie kehrt mit allem zurück")
	check(sim.shipping.voyages.is_empty(), "Die Fahrt ist beendet")
	_check_all(sim, "Zurück")


func test_exploring_uncovers_the_sea() -> void:
	var sim: GameSim = _two_coasts()
	var home: Building = _home_harbor(sim, 1)
	var before: int = sim.vision[0].explored.count(1)
	order(sim, K.EXPLORE_SEA, home.node)
	check_eq(sim.shipping.voyages.size(), 1, "Die Fahrt beginnt")
	_until(sim, 9000, func() -> bool: return sim.shipping.voyages.is_empty(), "Sie endet von selbst")
	var ship: Ship = sim.shipping.ships.values()[0]
	_until(sim, 3000, func() -> bool: return ship.task == Ship.Task.IDLE, "Heimkehr")
	check_eq(ship.node(), sim.shipping.routes.anchor_of(home.node), "Das Schiff liegt wieder am Hafen")
	check(sim.vision[0].explored.count(1) > before + 300, "Neues Land gesehen")
	check(sim.vision[0].state_of(sim.map.grid.index(FAR_SHORE + 2, ROW)) != Vision.State.UNKNOWN, "Das andere Ufer ist bekannt")


## Auch an bekannten Küsten kann inzwischen jemand gebaut haben.
func test_patrol_finds_a_hidden_realm() -> void:
	var sim: GameSim = _two_coasts(true)
	_explored(sim)
	var home: Building = _home_harbor(sim, 1)
	sim.vision[0].explored.fill(1)
	var node: int = sim.map.grid.index(FAR_SHORE + 2, ROW + 16)
	var post: Building = sim.economy.place(&"militaer_1", node, 1)
	post.phase = Building.Phase.DONE
	post.garrison = [Vector2i(0, 4)]
	sim.transport.houses.main_storage(1).soldiers[0] -= 1
	sim.territory.claim(post)
	sim.rules.update()
	check(not sim.vision[0].sees(node), "Noch weiß niemand davon")
	check_eq(sim.shipping.unknown_water(0, sim.shipping.routes.anchor_of(home.node)), HexGrid.NONE, "Alles ist erkundet")
	order(sim, K.EXPLORE_SEA, home.node)
	_until(sim, 9000, func() -> bool: return sim.vision[0].known_kind[node] == WorldMap.Obj.BUILDING or sim.vision[0].sees(node), "Das Schiff entdeckt den Posten")
	_check_reload(sim, "Auf Spähfahrt")


func test_raid_takes_a_post_and_the_rest_sail_home() -> void:
	var sim: GameSim = _two_coasts(true)
	_explored(sim)
	_home_harbor(sim, 1)
	var post_node: int = sim.map.grid.index(FAR_SHORE + 5, ROW)
	var post: Building = sim.economy.place(&"militaer_1", post_node, 1)
	post.phase = Building.Phase.DONE
	post.garrison = [Vector2i(0, 4)]
	sim.transport.houses.main_storage(1).soldiers[0] -= 1
	sim.territory.claim(post)
	sim.rules.update()
	var soldiers: int = people(sim, 0)
	check(sim.shipping.available_by_sea(0, post) >= 8, "Soldaten bereit: %d" % sim.shipping.available_by_sea(0, post))
	check_eq(sim.military.available(0, post), 0, "Zu Lande unerreichbar")
	sim.queue(SimCommand.at_house(K.RAID, 0, post_node, 8))
	sim.step()
	check_eq(sim.shipping.voyages.size(), 1, "Der Angriff wird vorbereitet")
	var ship: Ship = sim.shipping.ships.values()[0]
	_until(sim, 5000, func() -> bool: return ship.task == Ship.Task.LAND and ship.cargo.size() <= 5, "Landung")
	_check_reload(sim, "Bei der Landung", 600)
	_until(sim, 6000, func() -> bool: return _held_by(sim, post_node) == 0, "Der Posten fällt")
	_check_reload(sim, "Nach der Eroberung")
	_until(sim, 6000, func() -> bool: return ship.task == Ship.Task.IDLE and ship.is_empty(), "Das Schiff ist wieder daheim")
	check_eq(ship.node(), sim.shipping.routes.anchor_of(sim.transport.houses.harbors(0)[0].node), "Am Hafen")
	check(people(sim, 0) >= soldiers, "Alle sind gefallen, eingezogen oder zurück")
	for settler: Settler in sim.economy.settlers.values():
		check(settler.ship == 0, "Niemand wartet noch am Ufer")


func _held_by(sim: GameSim, node: int) -> int:
	var building: Building = sim.buildings.get(sim.map.object_ref[node])
	return building.player if building != null and building.holds_land else -1


## Ein schwacher Außenposten näher am Ziel darf den Angriff nicht ausbremsen.
func test_raid_musters_where_the_soldiers_are() -> void:
	var sim: GameSim = _two_coasts(true)
	_explored(sim)
	var home: Building = _home_harbor(sim, 1)
	_far_harbor(sim, ROW + 18)
	var enemy: Building = sim.transport.houses.main_storage(1)
	check_eq(sim.shipping.available_by_sea(0, enemy), sim.data.start_soldiers - 1, "Alle aus dem Hauptquartier außer einem")
	check_eq(sim.shipping.raid(0, enemy, 5), "", "Der Angriff beginnt")
	check_eq(sim.shipping.voyages.values()[0].harbor, home.id, "Im Heimathafen")


func test_raid_on_the_headquarters_wins_the_war() -> void:
	var sim: GameSim = _two_coasts(true)
	_explored(sim)
	_home_harbor(sim, 2)
	var enemy: Building = sim.transport.houses.main_storage(1)
	enemy.soldiers[0] = 2
	_hq(sim).soldiers[3] += 6
	_far_ship(sim)
	sim.queue(SimCommand.at_house(K.RAID, 0, enemy.node, 12))
	sim.step()
	for i: int in 12000:
		sim.step()
		if i % 50 == 0:
			_check_all(sim, "Takt %d" % sim.tick)
		if sim.military.winner >= 0:
			break
	check_eq(sim.military.winner, 0, "Sieg über das Meer")
	_run(sim, 300)
	check_eq(sim.shipping.count_ships(1), 0, "Das besiegte Reich hat keine Schiffe mehr")
	_check_all(sim, "Danach")


## Ein beladenes Schiff des Gegners; seine Fracht muss beim Untergang verbucht werden.
func _far_ship(sim: GameSim) -> void:
	var ship: Ship = sim.shipping.add_ship(1, sim.shipping.routes.anchor_of(sim.map.grid.index(FAR_SHORE + 1, ROW)))
	var wood: int = sim.data.ware_index(&"staemme")
	ship.cargo.append(Vector2i(wood, 0))
	sim.transport.created[1][wood] += 1


## Viele Gestrandete dürfen nicht jeder für sich die ganze Insel absuchen.
func test_stranded_settlers_wait_for_a_new_harbor() -> void:
	var sim: GameSim = _two_coasts()
	var beach: int = sim.map.grid.index(FAR_SHORE + 4, ROW + 6)
	for i: int in 6:
		_hq(sim).settlers -= 1
		var settler: Settler = Settler.create(0, Settler.Job.CARRIER, beach + i % 3)
		sim.economy.register(settler)
		sim.economy.send_home(settler)
	sim.step()
	check_eq(sim.economy._cut_off.size(), 1, "Alle suchen dasselbe Ziel")
	check(sim.economy._cut_off.values()[0].has(beach + 2), "Eine Suche gilt für die ganze Insel")
	_check_reload(sim, "Gestrandet")
	var harbor: Building = _far_harbor(sim)
	_run(sim, 1500)
	check(sim.economy.settlers.values().all(func(settler: Settler) -> bool: return settler.task != Settler.Task.HOME), "Alle sind angekommen")
	check(harbor.settlers >= 5, "Einer wird Lagerarbeiter, die übrigen warten im Hafen (%d)" % harbor.settlers)
	_check_all(sim, "Gerettet")
