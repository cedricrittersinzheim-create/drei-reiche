extends AiCase


## Zwanzig Minuten: Zwei Gegner bauen eine Wirtschaft auf. Alles bleibt
## widerspruchsfrei, und ein geladener Stand verläuft genauso weiter.
func test_builds_an_economy_and_survives_saving() -> void:
	var sim: GameSim = _ai_game(101, 64, [2, 1])
	var copy: GameSim = null
	var refused: int = 0
	for minute: int in 20:
		_run(sim, 1200)
		_check_all(sim, "Minute %d" % minute)
		for event: GameSim.SimEvent in sim.take_events():
			if BuildRules.REASON_TEXT.values().has(event.text):
				refused += 1
		if copy != null:
			_run(copy, 1200)
		elif minute == 16:
			copy = SaveGame.decode(sim.data, SaveGame.encode(sim)).sim
			check_eq(copy.checksum(), sim.checksum(), "Gleicher Stand nach dem Laden")
	check_eq(copy.checksum(), sim.checksum(), "Gleicher Verlauf nach dem Laden")
	check(refused <= 5, "Kaum abgelehnte Bauaufträge (%d)" % refused)
	for player: int in 2:
		for type: StringName in [&"saegewerk", &"kohlemine", &"eisenmine", &"eisenschmelze", &"bauernhof"] as Array[StringName]:
			check(_finished(sim, player, type) > 0, "Spieler %d hat %s" % [player, type])
		check(sim.map.owner.count(player) > 700, "Spieler %d hat sein Gebiet erweitert" % player)
		check(sim.transport.created[player][sim.data.ware_index(&"bretter")] > 60, "Spieler %d sägt Bretter" % player)


## Die KI darf nicht mehr wissen als ein Mensch.
func test_mines_need_a_geologist() -> void:
	var sim: GameSim = _ai_game(101, 64, [2, -1])
	var sites: AiSites = AiSites.new(sim, 0)
	check(sites.find(&"kohlemine", SimRng.new(1)) == null, "Ohne Schild kein Bergwerk")
	for node: int in sites.land():
		if sim.map.deposit_kind(node) == WorldMap.Deposit.COAL:
			sim.economy.geology.examine(node, 1, 0)
	check(sites.find(&"kohlemine", SimRng.new(1)) == null, "Schilder des Gegners verraten nichts")
	for node: int in sites.land():
		if sim.map.deposit_kind(node) == WorldMap.Deposit.COAL:
			sim.economy.geology.examine(node, 0, 0)
	var plan: AiSites.Plan = sites.find(&"kohlemine", SimRng.new(1))
	check(plan != null and sim.check_placement(plan.node, 0, &"kohlemine") == BuildRules.Reason.OK, "Mit Schild ein gültiger Platz")


func test_knows_only_enemies_it_has_seen() -> void:
	var sim: GameSim = _ai_game(101, 64, [2, -1])
	var sites: AiSites = AiSites.new(sim, 0)
	var goal: int = sim.map.starts[1]
	check(sites.known_enemies().is_empty(), "Anfangs unbekannt")
	order(sim, K.DEV_ADD_SCOUT, goal)
	check_eq(sites.known_enemies().size(), 1, "Gesehen")
	order(sim, K.DEV_REMOVE_SCOUTS, 0)
	check_eq(sites.known_enemies().size(), 1, "Bleibt im Gedächtnis")


## Vor dem Ende des Friedens greift niemand an, danach nur mit Übermacht.
func test_attacks_only_after_peace_and_with_superior_force() -> void:
	var sim: GameSim = _ai_game(101, 64, [2, -1])
	order(sim, K.DEV_ADD_SCOUT, sim.map.starts[1])
	var brain: AiPlayer = sim.ai[0]
	var target: Building = sim.transport.houses.main_storage(1)
	target.garrison.clear()
	# Ein eigener Posten in Reichweite, vollbesetzt.
	var post: Building = sim.buildings[sim.map.object_ref[sim.map.starts[0]]]
	check(not brain._fight(), "Friede")
	sim.tick = sim.data.ai.levels[2].peace_ticks
	var needed: int = brain._needed_against(target)
	post.soldiers[0] = needed
	if sim.map.grid.distance(post.node, target.node) > sim.data.attack_radius:
		sim.data.attack_radius = sim.map.grid.distance(post.node, target.node)
	check(not brain._fight(), "Ein Mann zu wenig")
	post.soldiers[0] = needed + 1
	check(brain._fight(), "Angriff mit genug Leuten")
	# Neun Verteidiger fallen, der Angriff scheitert trotzdem.
	sim.tick += 2
	sim.military.fallen[1] += 9
	brain._learn_from_raid()
	check_eq(brain._guess_garrison(target), needed - 9, "Wer so viele abwehrt, ist stärker als gedacht")
	sim.tick += 20 * AiPlayer.RECRUIT_TICKS
	check_eq(brain._guess_garrison(target), sim.data.start_soldiers, "Mit der Zeit wieder voll")
	check(brain._needed_against(target) < needed, "Langes Warten macht wagemutiger")
	sim.tick += 100 * sim.data.ai.levels[2].patience_ticks
	check_eq(brain._needed_against(target), Military.ceili_div(sim.data.start_soldiers, 2), "Aber nie unter die halbe Besatzung")


func test_spares_people_on_long_roads() -> void:
	var sim: GameSim = _ai_game(101, 64, [1, -1])
	_run(sim, 6000)
	for segment: RoadSegment in sim.transport.network.segments.values():
		check(segment.path.size() - 1 >= 2, "Kein Abschnitt aus einer Kante")
	check(sim.transport.network.segments.size() < 60, "Nicht mehr Abschnitte als Träger (%d)" % sim.transport.network.segments.size())


func test_economy_comes_before_military() -> void:
	# Auf leichter Stufe fraßen Militärposten sonst die letzten Bretter.
	var sim: GameSim = _ai_game(7, 64, [-1, 0])
	_run(sim, 12000)
	var plan: AiRules.Plan = sim.data.ai.plans[&"eichmark"]
	for id: StringName in plan.steps.slice(0, plan.core_steps):
		check(_finished(sim, 1, id) > 0, "%s steht" % id)
	check(sim.transport.created[1][sim.data.ware_index(&"bretter")] > 10, "Es entstehen Bretter")
	_check_all(sim, "Nach zehn Minuten")
