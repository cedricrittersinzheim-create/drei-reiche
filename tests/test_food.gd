extends EconomyCase
## Nahrung: Bauernhof, Mühle, Brunnen, Bäckerei, Fischer, Jäger und Viehzucht.


func test_field_to_bread() -> void:
	var sim: GameSim = _colony()
	var farm: Building = _ready_house(sim, &"bauernhof", Vector2i(-8, 0))
	_ready_house(sim, &"muehle", Vector2i(7, -4))
	_ready_house(sim, &"brunnen", Vector2i(8, 0))
	_ready_house(sim, &"baeckerei", Vector2i(6, 4))
	var most: Array[int] = [0]
	var bread: int = _stock(sim, &"brot")
	_until(sim, 20000, func() -> bool:
		most[0] = maxi(most[0], sim.map.object_kind.count(WorldMap.Obj.FIELD))
		return _stock(sim, &"brot") >= bread + 3, "Brot im Lager")
	check(most[0] >= 3 and most[0] <= sim.transport.houses.def_of(farm).work.fields, "Höchstens die erlaubten Felder (%d)" % most[0])
	check(_made(sim, &"getreide") >= 3 and _made(sim, &"mehl") >= 3, "Jede Stufe durchlaufen")


func test_unharvested_fields_wither_and_can_be_removed() -> void:
	var sim: GameSim = _colony()
	var node: int = _offset(sim, Vector2i(-6, 0))
	sim.economy.forest.sow(node, sim.tick)
	sim.economy.forest.sow(node - 3, sim.tick)
	order(sim, K.DEMOLISH, node - 3)
	check_eq(sim.map.object_kind[node - 3], WorldMap.Obj.NONE, "Feld entfernt")
	_run(sim, sim.data.field_growth_max * 3)
	check_eq(sim.map.object_data[node], Forest.RIPE, "Reif")
	_run(sim, sim.data.field_wither)
	check_eq(sim.map.object_kind[node], WorldMap.Obj.NONE, "Verdorrt")


func test_fisher_empties_the_lake_and_fish_return() -> void:
	var sim: GameSim = _colony()
	var lake: int = _offset(sim, Vector2i(-11, 0))
	for node: int in sim.map.grid.nodes_in_radius(lake, 1):
		sim.map.set_height(node, sim.data.sea_level - 2)
		for triangle: int in sim.map.grid.triangles_around(node):
			sim.map.set_terrain(triangle, WorldMap.Terrain.WATER)
	var shoal: int = lake + 1
	sim.map.set_deposit(shoal, WorldMap.Deposit.FISH, 3)
	sim.rules.update()
	var hut: Building = _ready_house(sim, &"fischer", Vector2i(-7, 0))
	_until(sim, 6000, func() -> bool: return hut.exhausted, "Leergefischt")
	check_eq(_made(sim, &"fisch"), sim.data.start_wares[3] + 3, "Je Fisch genau eine Ware")
	sim.economy.wildlife = Wildlife.new(sim.transport.rules, sim.map_seed)
	_until(sim, sim.data.fish_growth * 3, func() -> bool: return _made(sim, &"fisch") > sim.data.start_wares[3] + 3, "Fische wachsen nach")


func test_hunter_takes_one_animal_for_one_meat() -> void:
	var sim: GameSim = _colony()
	var wild: Wildlife = sim.economy.wildlife
	for i: int in 3:
		var animal: Wildlife.Animal = Wildlife.Animal.new()
		animal.id = wild.next_id
		wild.next_id += 1
		animal.node = _offset(sim, Vector2i(-9, i * 2 - 2))
		animal.next = animal.node
		wild.animals[animal.id] = animal
	_ready_house(sim, &"jaeger", Vector2i(-7, 0))
	var meat: int = _made(sim, &"fleisch")
	_until(sim, 8000, func() -> bool: return _made(sim, &"fleisch") > meat, "Erstes Fleisch")
	check_eq(wild.animals.size(), 2, "Genau ein Tier weniger")


func test_animals_wander_without_leaving_the_land() -> void:
	var sim: GameSim = GameSim.new_game(GameData.load_default(), 5, 64, 1)
	var wild: Wildlife = sim.economy.wildlife
	check(wild.animals.size() >= 5, "Es gibt Wild (%d)" % wild.animals.size())
	var before: Dictionary[int, int] = {}
	for animal: Wildlife.Animal in wild.animals.values():
		before[animal.id] = animal.node
	var moved: int = 0
	for i: int in 20:
		_run(sim, 100)
		for animal: Wildlife.Animal in wild.animals.values():
			check(not sim.map.is_surrounded_by(animal.node, WorldMap.Terrain.WATER), "Tier %d im Wasser" % animal.id)
	for id: int in before:
		moved += 1 if wild.animals[id].node != before[id] else 0
	check(moved > before.size() / 2, "Die meisten sind umhergezogen")
	wild.animals.clear()
	_run(sim, sim.data.animal_return * 3)
	check(wild.animals.size() >= 1, "Neues Wild wandert zu")


func test_livestock_beer_and_pack_animals() -> void:
	var sim: GameSim = _colony()
	_give(sim, &"getreide", 40)
	_give(sim, &"wasser", 40)
	_ready_house(sim, &"schweinezucht", Vector2i(-8, 0))
	_ready_house(sim, &"metzgerei", Vector2i(-6, 5))
	_ready_house(sim, &"brauerei", Vector2i(7, -4))
	_ready_house(sim, &"lasttierzucht", Vector2i(8, 1))
	var meat: int = _made(sim, &"fleisch")
	var animals: int = _hq(sim).animals
	_until(sim, 9000, func() -> bool:
		return _made(sim, &"fleisch") > meat and _stock(sim, &"bier") > 0 and _hq(sim).animals > animals, "Fleisch, Bier und Lasttier")


func test_farm_without_room_tells_the_player() -> void:
	var sim: GameSim = _colony()
	var farm: Building = _ready_house(sim, &"bauernhof", Vector2i(-8, 0))
	for node: int in sim.map.grid.nodes_in_radius(farm.node, sim.transport.houses.def_of(farm).work.radius):
		if sim.map.object_kind[node] == WorldMap.Obj.NONE:
			sim.map.set_object(node, WorldMap.Obj.ROCK, 4)
	_until(sim, 4000, func() -> bool: return farm.exhausted, "Der Bauer meldet sich")
	check_eq(HousePanel.status_text(sim, farm), "Bauer findet nichts mehr zu tun", "Auch im Fenster")


## Die näheren Ufer liegen auf einer Insel: Der Fischer geht zum weiteren, erreichbaren.
func test_fisher_skips_unreachable_shores() -> void:
	var sim: GameSim = _colony()
	var hut: Building = _ready_house(sim, &"fischer", Vector2i(-7, 0))
	var island: int = hut.node - 4
	for node: int in sim.map.grid.nodes_in_radius(island, 2):
		if sim.map.grid.distance(node, island) == 2:
			sim.map.set_height(node, sim.data.sea_level + 60)
	for node: int in sim.map.grid.ring(island, 1):
		sim.map.set_deposit(node, WorldMap.Deposit.FISH, 5)
	for node: int in sim.map.grid.nodes_in_radius(island, 1):
		check(sim.transport.rules.find_walk(hut.node, node).is_empty(), "Insel %d ist unerreichbar" % node)
	sim.map.set_deposit(hut.node + 6 * sim.map.grid.width, WorldMap.Deposit.FISH, 5)
	sim.rules.update()
	_until(sim, 4000, func() -> bool: return _made(sim, &"fisch") >= sim.data.start_wares[3] + 2, "Fisch vom weiteren Ufer")
