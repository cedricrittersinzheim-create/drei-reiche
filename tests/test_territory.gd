extends MilitaryCase


func test_occupied_post_claims_free_land_only() -> void:
	var sim: GameSim = _two_realms(28)
	var before: PackedByteArray = sim.map.owner.duplicate()
	order(sim, K.PLACE_BUILDING, sim.map.starts[0] + 8, &"militaer_1")
	var post: Building = _at(sim, sim.map.starts[0] + 8)
	_road(sim, _hq_flag(sim), sim.transport.houses.flag_of(post), true)
	_until(sim, 6000, func() -> bool: return post.phase == Building.Phase.DONE, "Bau")
	check(before == sim.map.owner, "Ohne Besatzung kein Land")
	check_eq(HousePanel.status_text(sim, post), "Wartet auf Soldaten", "Anzeige")
	_until(sim, 3000, func() -> bool: return post.holds_land, "Einzug")
	var gained: int = 0
	for node: int in sim.map.grid.count:
		if before[node] == 1:
			check_eq(sim.map.owner[node], 1, "Fremdes Land bleibt fremd")
		elif before[node] != sim.map.owner[node]:
			gained += 1
	check(gained > 20, "Neues Land: %d Knoten" % gained)
	check(sim.vision[0].sees(post.node + 16), "Sicht reicht über das Gebiet hinaus")
	_check_land(sim, "Nach dem Einzug")
	_until(sim, 2000, func() -> bool: return post.garrison.size() == 2, "Grenzposten wird voll besetzt")


func test_demolished_post_loses_land_and_what_stands_there() -> void:
	var sim: GameSim = _two_realms(50)
	var before: PackedByteArray = sim.map.owner.duplicate()
	var post: Building = _post(sim, 0, &"militaer_1", Vector2i(10, 0), [Vector2i(0, 4)])
	var well: int = post.node + 4
	order(sim, K.PLACE_BUILDING, well, &"brunnen")
	check(_at(sim, well) != null, "Brunnen steht auf neuem Land")
	_road(sim, sim.transport.houses.flag_of(post), sim.transport.houses.flag_of(_at(sim, well)))
	var humans: int = people(sim, 0)
	order(sim, K.DEMOLISH, post.node)
	check(_at(sim, well) == null, "Der Brunnen geht mit dem Land unter")
	check(before == sim.map.owner, "Gebiet wie zuvor")
	check_eq(people(sim, 0), humans, "Alle Menschen noch da")
	_check_land(sim, "Nach dem Abriss")
	_check_all(sim, "Nach dem Abriss")
	_until(sim, 3000, func() -> bool: return _hq(sim).soldiers[0] == sim.data.start_soldiers, "Der Soldat kommt heim")


func test_posts_keep_their_distance() -> void:
	var sim: GameSim = _two_realms()
	var post: Building = _post(sim, 0, &"militaer_1", Vector2i(8, 0), [Vector2i(0, 4)])
	check_eq(sim.check_placement(post.node + 4, 0, &"militaer_1"), BuildRules.Reason.MILITARY_TOO_CLOSE, "Zu nah")
	check_eq(sim.check_placement(post.node + 4, 0, &"brunnen"), BuildRules.Reason.OK, "Andere Gebäude stört das nicht")
	check_eq(sim.check_placement(post.node + 5, 0, &"militaer_1"), BuildRules.Reason.OK, "Weit genug")
	var count: int = sim.buildings.size()
	order(sim, K.PLACE_BUILDING, post.node + 4, &"militaer_1")
	check_eq(sim.buildings.size(), count, "Auch der Befehl wird abgelehnt")


func test_garrison_follows_settings_and_border() -> void:
	var sim: GameSim = _two_realms(50)
	var post: Building = _post(sim, 0, &"militaer_3", Vector2i(6, 0), [Vector2i(0, 4)])
	_road(sim, _hq_flag(sim), sim.transport.houses.flag_of(post), true)
	check(not sim.military.is_at_border(post), "Hinterland")
	check_eq(sim.military.wanted_soldiers(post), 2, "Im Hinterland genügt eine kleine Wache")
	_adjust(sim, K.SET_MILITARY, &"interior", 5)
	_until(sim, 3000, func() -> bool: return post.garrison.size() == 6, "Volle Besatzung")
	_adjust(sim, K.SET_MILITARY, &"interior", 0)
	_until(sim, 3000, func() -> bool: return post.garrison.size() == 1, "Bis auf einen gehen alle heim")
	_until(sim, 3000, func() -> bool: return _hq(sim).soldiers[0] == sim.data.start_soldiers - 1, "Zurück im Lager")
	_post(sim, 1, &"militaer_1", Vector2i(-10, 0), [Vector2i(0, 4)])
	_post(sim, 1, &"militaer_1", Vector2i(-17, 0), [Vector2i(0, 4)])
	_post(sim, 1, &"militaer_1", Vector2i(-24, 0), [Vector2i(0, 4)])
	check(sim.military.is_at_border(post), "Der Gegner ist nahe gerückt")
	_until(sim, 3000, func() -> bool: return post.garrison.size() == 6, "An der Grenze wieder voll")
	_adjust(sim, K.SET_MILITARY, &"border", 99)
	check_eq(sim.transport.houses.settings[0].border_level, sim.data.max_level, "Werte bleiben im Rahmen")


## Außer Sicht zeigt die Karte den letzten bekannten Stand.
func test_fog_remembers_last_known_state() -> void:
	var sim: GameSim = _two_realms(50)
	var post: Building = _post(sim, 1, &"militaer_1", Vector2i(-9, 0), [Vector2i(0, 4)])
	var node: int = post.node
	var sight: Vision = sim.vision[0]
	sim.queue(SimCommand.create(K.DEV_ADD_SCOUT, 0, node))
	sim.step()
	check(sight.sees(node), "Der Späher sieht das Gebäude")
	sim.queue(SimCommand.create(K.DEV_REMOVE_SCOUTS, 0))
	sim.step()
	check_eq(sight.known_kind[node], WorldMap.Obj.BUILDING, "Gemerkt")
	check_eq(sight.known_owner[node], 1, "Besitzer gemerkt")
	sim.queue(SimCommand.create(K.DEMOLISH, 1, node))
	sim.step()
	check(_at(sim, node) == null, "In Wahrheit abgerissen")
	check_eq(sight.known_kind[node], WorldMap.Obj.BUILDING, "Der Spieler weiß davon nichts")
	sim.queue(SimCommand.create(K.DEV_ADD_SCOUT, 0, node))
	sim.step()
	sim.queue(SimCommand.create(K.DEV_REMOVE_SCOUTS, 0))
	sim.step()
	check_eq(sight.known_kind[node], WorldMap.Obj.NONE, "Nach neuem Hinsehen berichtigt")


func test_cut_off_post_gets_reinforcements_on_foot() -> void:
	var sim: GameSim = _two_realms()
	var post: Building = _post(sim, 0, &"militaer_3", Vector2i(9, 0), [Vector2i(0, 4)])
	_adjust(sim, K.SET_MILITARY, &"interior", 5)
	_until(sim, 4000, func() -> bool: return post.garrison.size() == 6, "Verstärkung ohne Straße")
	check(sim.transport.network.segments.is_empty(), "Es gibt keine Straße")
	_check_all(sim, "Danach")
