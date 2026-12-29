extends SeaCase


## Das Spiel eines Computergegners auf einer Insel mit fertigem Hafen.
func _islander(rival: bool) -> GameSim:
	var sim: GameSim = _two_coasts(rival)
	sim.map.landscape = WorldMap.Landscape.ISLANDS
	_home_harbor(sim, 2)
	sim.add_ai(0, 2)
	return sim


func test_explores_then_settles() -> void:
	var sim: GameSim = _islander(false)
	var sea: AiSea = AiSea.new(sim, 0)
	check(sea.step(1, true), "Eine Fahrt beginnt")
	sim.step()
	check_eq(sim.shipping.voyages.values()[0].kind, Voyage.Kind.EXPLORE, "Ein kleines Reich erkundet nur")
	check(not sea.step(100, true), "Eine Fahrt nach der anderen")
	_until(sim, 9000, func() -> bool: return sim.shipping.voyages.is_empty(), "Erkundung")
	sea.step(100, false)
	check(sea.goal != HexGrid.NONE, "Es wird auf einen Platz gespart")
	sim.step()
	_until(sim, 9000, func() -> bool: return sim.shipping.voyages.is_empty(), "Wieder frei")
	_give(sim, &"bretter", 40)
	check(sea.step(100, true), "Es ist genug da")
	sim.step()
	check_eq(sim.shipping.voyages.values()[0].kind, Voyage.Kind.SETTLE, "Expedition")


func test_builds_on_the_far_shore() -> void:
	var sim: GameSim = _islander(false)
	_far_harbor(sim)
	_give(sim, &"bretter", 120)
	_give(sim, &"steine", 60)
	_hq(sim).settlers += 20
	var beyond: Callable = func() -> int: return sim.buildings.values().filter(func(building: Building) -> bool:
		return building.node % WIDTH >= FAR_SHORE and building.phase == Building.Phase.DONE).size()
	_until(sim, 24000, func() -> bool: return beyond.call() >= 3, "Drüben entstehen Gebäude")
	_check_reload(sim, "Mit Kolonie", 600)


func test_raids_across_the_sea() -> void:
	var sim: GameSim = _islander(true)
	sim.vision[0].explored.fill(1)
	var enemy: Building = sim.transport.houses.main_storage(1)
	sim.vision[0].add_source(1 << 27, enemy.node, 6)
	_hq(sim).soldiers[0] += 20
	var ordered: Callable = func() -> bool:
		return sim.shipping.voyages.values().any(func(voyage: Voyage) -> bool: return voyage.kind == Voyage.Kind.RAID)
	_run(sim, 1200)
	check(not ordered.call(), "Im Frieden kein Angriff")
	sim.tick += sim.data.ai.levels[2].peace_ticks
	_until(sim, 3000, ordered, "Angriff über das Meer")
	check_eq(sim.shipping.voyages.values().back().goal, enemy.id, "Auf das bekannte Ziel")


func test_takes_to_the_sea_when_cut_off() -> void:
	var sim: GameSim = _islander(true)
	sim.map.landscape = WorldMap.Landscape.MIXED
	sim.ai.clear()
	sim.add_ai(0, 2)
	var brain: AiPlayer = sim.ai[0]
	_run(sim, 200)
	check(not brain._sea.is_needed(), "Zuerst zu Fuß")
	sim.tick += sim.data.ai.levels[2].peace_ticks + sim.data.ai.cut_off_ticks
	_until(sim, 1200, func() -> bool: return brain._sea.is_needed(), "Kein Gegner in Reichweite")
	_run(sim, 1)
	check_eq(sim.transport.houses.settings[0].ships, sim.data.ai.island_ships, "Die Werft bekommt Aufträge")
	check(brain._steps.has(&"hafen"), "Ein Hafen gehört nun zum Plan")
	_check_reload(sim, "Abgeschnitten", 600)


func test_dares_everything_without_iron() -> void:
	var sim: GameSim = _islander(true)
	var brain: AiPlayer = sim.ai[0]
	var target: Building = sim.transport.houses.main_storage(1)
	sim.tick = brain._born + sim.data.ai.levels[2].peace_ticks + 100 * sim.data.ai.levels[2].patience_ticks
	check(not brain._is_spent(), "Eisen ist noch da")
	check(brain._needed_against(target) > 1, "Dann bleibt es bei der halben Besatzung")
	for id: StringName in [&"eisen", &"eisenerz", &"schwert"] as Array[StringName]:
		_hq(sim).stock[sim.data.ware_index(id)] = 0
	check(brain._is_spent(), "Kein Nachschub mehr")
	check_eq(brain._needed_against(target), 1, "Der letzte Soldat zieht los")


func test_empties_a_spare_post_for_the_raid() -> void:
	var sim: GameSim = _islander(true)
	sim.vision[0].explored.fill(1)
	sim.vision[0].add_source(1 << 27, sim.transport.houses.main_storage(1).node, 6)
	var brain: AiPlayer = sim.ai[0]
	var outpost: Building = sim.economy.place(&"hafen", sim.map.grid.index(FAR_SHORE + 2, ROW + 16), 1)
	check(brain._needed_against(outpost) < brain._needed_against(sim.transport.houses.main_storage(1)), "Ein Hafen ist schwächer besetzt als ein Hauptquartier")
	sim.economy.remove(outpost.id)
	check(brain._sites.spare_post() == null, "Ohne Posten nichts zu räumen")
	var post: Building = _ready_house(sim, &"militaer_2", Vector2i(-2, 6))
	post.garrison.append(Vector2i(0, sim.data.ranks[0].health))
	_hq(sim).soldiers[0] = 1
	sim.territory.claim(post)
	sim.rules.update()
	check_eq(brain._sites.spare_post(), post, "Alle Betriebe stehen auch ohne ihn auf eigenem Land")
	sim.tick = brain._born + sim.data.ai.levels[2].peace_ticks
	check(not brain._gather_soldiers(), "Erst nach langer Ruhe")
	sim.tick += sim.data.ai.gather_ticks
	check(brain._gather_soldiers(), "Dann wird er geräumt")
	check(not brain._gather_soldiers(), "Und nicht gleich der nächste")
	_run(sim, 1)
	check(not sim.buildings.has(post.id), "Der Posten ist weg")
	_hq(sim).soldiers[0] = AiPlayer.WAR_RESERVE + 2
	sim.tick += sim.data.ai.gather_ticks
	check(not brain._gather_soldiers(), "Mit genug Soldaten bleibt alles stehen")
