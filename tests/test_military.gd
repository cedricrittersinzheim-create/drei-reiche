extends MilitaryCase


func test_recruits_need_equipment_and_a_spare_settler() -> void:
	var sim: GameSim = _colony()
	_adjust(sim, K.SET_MILITARY, &"reserve", sim.data.start_settlers - 2)
	for id: StringName in [&"bier", &"schwert"] as Array[StringName]:
		_give(sim, id, 3)
	_run(sim, sim.data.recruit_ticks * 2)
	check_eq(_hq(sim).soldiers[0], sim.data.start_soldiers, "Ohne Schild kein Soldat")
	_give(sim, &"schild", 3)
	var humans: int = people(sim, 0)
	_run(sim, sim.data.recruit_ticks * 4)
	# Ein Siedler ist von Anfang an Lagerarbeiter.
	check_eq(_hq(sim).soldiers[0], sim.data.start_soldiers + 1, "Die Reserve bleibt Siedler")
	check_eq(_stock(sim, &"bier"), 2, "Ausrüstung verbraucht")
	check_eq(people(sim, 0), humans, "Niemand verschwindet")
	_check_all(sim, "Nach der Ausbildung")


func test_coins_promote_and_can_be_refused() -> void:
	var sim: GameSim = _two_realms()
	var post: Building = _post(sim, 0, &"militaer_1", Vector2i(6, 0), [Vector2i(0, 4), Vector2i(0, 4)])
	_road(sim, _hq_flag(sim), sim.transport.houses.flag_of(post), true)
	sim.queue(SimCommand.at_house(K.SET_COINS, 0, post.node, 0))
	_give(sim, &"muenzen", 8)
	_adjust(sim, K.SET_MILITARY, &"interior", 5)
	_run(sim, 1500)
	check_eq(post.stock[sim.data.coin], 0, "Annahme verweigert")
	sim.queue(SimCommand.at_house(K.SET_COINS, 0, post.node, 1))
	var top: Vector2i = Vector2i(3, sim.data.ranks[3].health)
	_until(sim, 12000, func() -> bool: return post.garrison == ([top, top] as Array[Vector2i]), "Beide werden Hauptmann")
	check_eq(sim.transport.used[0][sim.data.coin], 6, "Je Rang eine Münze")
	_run(sim, 1000)
	check(_stock(sim, &"muenzen") >= 1, "Danach wird nichts mehr geliefert")
	_check_all(sim, "Befördert")


func test_attack_captures_building_and_land() -> void:
	var sim: GameSim = _two_realms()
	var mine: Building = _post(sim, 0, &"militaer_3", Vector2i(9, 0), _troop(6, 3))
	var theirs: Building = _post(sim, 1, &"militaer_1", Vector2i(-10, 0), _troop(2, 0))
	var node: int = theirs.node
	sim.queue(SimCommand.create(K.PLACE_BUILDING, 1, node - 2 + 2 * SIZE, &"brunnen"))
	sim.step()
	check(_at(sim, node - 2 + 2 * SIZE) != null, "Brunnen des Gegners")
	var humans: Vector2i = Vector2i(people(sim, 0), people(sim, 1))
	check_eq(sim.military.available(0, theirs), 5, "Einer bleibt zurück")
	_attack(sim, 0, theirs, 5)
	check_eq(mine.garrison.size(), 1, "Fünf ziehen los")
	_until(sim, 4000, func() -> bool: return _at(sim, node).player == 0, "Eroberung")
	check(_at(sim, node - 2 + 2 * SIZE) == null, "Der Brunnen geht mit dem Land unter")
	_check_land(sim, "Erobert")
	_until(sim, 3000, func() -> bool: return _soldiers_outside(sim) == 0, "Alle finden heim")
	check_eq(_at(sim, node).garrison.size(), 2, "Die Kameraden füllen das Haus")
	check_eq(Vector2i(people(sim, 0), people(sim, 1)), humans, "Bilanz der Menschen")
	check_eq(sim.military.fallen[1], 2, "Zwei Verteidiger gefallen")
	check_eq(sim.military.winner, -1, "Noch kein Sieg")


func test_strong_defender_holds_the_gate() -> void:
	var sim: GameSim = _two_realms()
	_post(sim, 0, &"militaer_2", Vector2i(9, 0), _troop(3, 0))
	var theirs: Building = _post(sim, 1, &"militaer_3", Vector2i(-10, 0), _troop(6, 3))
	_attack(sim, 0, theirs, 99)
	_until(sim, 4000, func() -> bool: return _soldiers_outside(sim) == 0 and sim.military.fallen[0] > 0, "Kampf")
	check_eq(sim.military.fallen[0], 2, "Alle Angreifer gefallen")
	check_eq(theirs.garrison.size(), 6 - sim.military.fallen[1], "Verteidiger zurück im Haus")
	check_eq(theirs.besieger, 0, "Tor frei")
	var health: int = 0
	_run(sim, sim.data.heal_ticks * 8)
	for state: Vector2i in theirs.garrison:
		health += state.y
	check_eq(health, theirs.garrison.size() * sim.data.ranks[3].health, "Verwundete genesen")


func test_falling_headquarters_ends_the_game() -> void:
	var sim: GameSim = _two_realms(30)
	_post(sim, 0, &"militaer_4", Vector2i(10, 0), _troop(9, 3))
	var target: Building = sim.buildings[sim.map.object_ref[sim.map.starts[1]]]
	target.soldiers[0] = 2
	sim.queue(SimCommand.create(K.PLACE_BUILDING, 1, target.node + 5, &"lagerhaus"))
	sim.step()
	sim.queue(SimCommand.road(1, sim.transport.rules.find_path(sim.transport.houses.flag_of(target), sim.map.grid.neighbor(target.node + 5, HexGrid.Dir.SE), 1), true))
	_run(sim, 600)
	# Erst wenn er das Ziel gesehen hat, kann er angreifen.
	sim.take_events()
	sim.vision[0].explored[target.node] = 0
	if not sim.vision[0].sees(target.node):
		_attack(sim, 0, target, 8)
		check(sim.take_events()[0].is_error, "Unbekanntes Ziel")
	sim.queue(SimCommand.create(K.DEV_ADD_SCOUT, 0, target.node))
	sim.step()
	_attack(sim, 0, target, 8)
	_until(sim, 6000, func() -> bool: return sim.military.winner == 0, "Sieg")
	check_eq(sim.transport.houses.realms[1], Houses.Realm.DEFEATED, "Der Gegner ist besiegt")
	check_eq(sim.map.owner.count(1), 0, "Kein Land mehr")
	for building: Building in sim.buildings.values():
		check_eq(building.player, 0, "Kein Gebäude mehr")
	for settler: Settler in sim.economy.settlers.values():
		check_eq(settler.player, 0, "Kein Siedler mehr")
	_run(sim, 1000)
	_check_all(sim, "Es geht weiter")
	_check_land(sim, "Es geht weiter")
	sim.queue(SimCommand.create(K.PLACE_FLAG, 1, target.node))
	sim.step()
	check_eq(sim.map.object_kind[target.node], WorldMap.Obj.NONE, "Besiegte geben keine Befehle mehr")


## Zwei Angreifer verschiedener Reiche am selben Tor: Der Verlierer des
## Wettlaufs kämpft gegen den neuen Besitzer weiter.
func test_attack_on_a_house_that_changes_hands() -> void:
	var sim: GameSim = _two_realms()
	_post(sim, 0, &"militaer_4", Vector2i(9, 0), _troop(9, 3))
	var theirs: Building = _post(sim, 1, &"militaer_1", Vector2i(-10, 0), _troop(1, 0))
	_attack(sim, 0, theirs, 3)
	sim.queue(SimCommand.create(K.DEMOLISH, 1, theirs.node))
	sim.step()
	check(not sim.buildings.has(theirs.id), "Vor der Belagerung darf er abreißen")
	_until(sim, 4000, func() -> bool: return _soldiers_outside(sim) == 0, "Die Angreifer kehren um")
	check_eq(sim.military.fallen[0], 0, "Kein Verlust")


func test_besieged_house_cannot_be_demolished() -> void:
	var sim: GameSim = _two_realms()
	_post(sim, 0, &"militaer_3", Vector2i(9, 0), _troop(6, 0))
	var theirs: Building = _post(sim, 1, &"militaer_3", Vector2i(-10, 0), _troop(6, 3))
	_attack(sim, 0, theirs, 5)
	_until(sim, 3000, func() -> bool: return theirs.guard != 0, "Belagerung")
	sim.queue(SimCommand.create(K.DEMOLISH, 1, theirs.node))
	sim.step()
	check(sim.buildings.has(theirs.id), "Abriss abgelehnt")


func test_higher_rank_wins_more_often() -> void:
	var wins: int = 0
	for i: int in 12:
		var sim: GameSim = _two_realms()
		sim.military._seed = i * 7919
		_post(sim, 0, &"militaer_2", Vector2i(9, 0), _troop(2, 2))
		var theirs: Building = _post(sim, 1, &"militaer_1", Vector2i(-10, 0), _troop(1, 0))
		_attack(sim, 0, theirs, 1)
		while _soldiers_outside(sim) > 0:
			sim.step()
		wins += sim.military.fallen[1]
	check(wins >= 8, "Veteranen gewinnen %d von 12" % wins)


func test_battle_survives_saving_at_any_moment() -> void:
	var sim: GameSim = _two_realms()
	_post(sim, 0, &"militaer_4", Vector2i(9, 0), _troop(9, 1))
	var theirs: Building = _post(sim, 1, &"militaer_3", Vector2i(-10, 0), _troop(6, 0))
	_attack(sim, 0, theirs, 8)
	var copy: GameSim = sim
	for i: int in 25:
		for t: int in 67:
			sim.step()
			if copy != sim:
				copy.step()
		check_eq(copy.checksum(), sim.checksum(), "Gleicher Verlauf bei Takt %d" % sim.tick)
		var loaded: SaveGame.LoadResult = SaveGame.decode(sim.data, SaveGame.encode(sim))
		check_eq(loaded.sim.checksum(), sim.checksum(), "Takt %d" % sim.tick)
		copy = loaded.sim
		_check_all(sim, "Takt %d" % sim.tick)
	check(sim.military.fallen[0] + sim.military.fallen[1] > 3, "Es wurde gekämpft")


func _troop(count: int, rank: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for i: int in count:
		result.append(Vector2i(rank, GameData.load_default().ranks[rank].health))
	return result


func _soldiers_outside(sim: GameSim) -> int:
	var count: int = 0
	for settler: Settler in sim.economy.settlers.values():
		count += 1 if settler.job == Settler.Job.SOLDIER else 0
	return count


## Bier, Schwert und Schild treffen sich nur, wenn sie ins selbe Lager gehen.
func test_equipment_goes_to_the_headquarters() -> void:
	var sim: GameSim = _colony()
	var store: Building = _ready_house(sim, &"lagerhaus", Vector2i(9, 0))
	_run(sim, 400)
	var flag: RoadFlag = sim.transport.network.flags[sim.transport.houses.flag_of(store)]
	for id: StringName in [&"bier", &"schwert", &"schild"] as Array[StringName]:
		var type: int = sim.data.ware_index(id)
		sim.transport.created[0][type] += 1
		sim.transport.place_ware(type, flag, 0, sim.tick)
	_until(sim, 4000, func() -> bool: return _hq(sim).soldiers[0] == sim.data.start_soldiers + 1, "Ausgebildet im Hauptquartier")
