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
