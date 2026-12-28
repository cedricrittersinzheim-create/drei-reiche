extends EconomyCase
## Alle neuen Betriebe zugleich; zwischendurch gespeichert läuft alles gleich weiter.

const WORKSHOPS: Array[StringName] = [
	&"brunnen", &"muehle", &"baeckerei", &"metzgerei", &"brauerei", &"schweinezucht", &"lasttierzucht",
	&"eisenschmelze", &"schlosserei", &"waffenschmiede", &"muenzpraegerei", &"kohlemine",
]
## Arbeiten im Freien und brauchen Platz um sich.
const OUTDOOR: Array[StringName] = [&"bauernhof", &"jaeger"]


func test_saving_while_workshops_run() -> void:
	_check_saving(WORKSHOPS)


func test_saving_while_farmer_and_hunter_work() -> void:
	_check_saving(OUTDOOR)


func _check_saving(types: Array[StringName]) -> void:
	var sim: GameSim = GameSim.new_game(GameData.load_default(), 12, 64, 1)
	for id: StringName in [&"getreide", &"wasser", &"mehl", &"schwein", &"eisenerz", &"kohle", &"eisen", &"gold", &"brot"] as Array[StringName]:
		_give(sim, id, 30)
	_give(sim, &"hammer", 5)
	_hq(sim).settlers += 40
	for id: StringName in types:
		check(SettlementBuilder.add(sim, 0, id, true) != null, "Platz für %s" % id)
	check_eq(sim.buildings.size(), types.size() + 1, "Alle Betriebe stehen")
	_adjust(sim, K.SET_TOOL_TARGET, &"axt", 5)
	_adjust(sim, K.SET_STOCK_LIMIT, &"bier", 20)
	_adjust(sim, K.SET_SHARE, &"kohle:waffenschmiede", 4)
	for i: int in 4:
		var animal: Wildlife.Animal = Wildlife.Animal.new()
		animal.id = sim.economy.wildlife.next_id
		sim.economy.wildlife.next_id += 1
		animal.node = sim.map.starts[0] + 6
		animal.next = animal.node
		sim.economy.wildlife.animals[animal.id] = animal
	var worked: Dictionary[StringName, bool] = {}
	for round_number: int in 30:
		if round_number % 6 == 0:
			for flag: int in sim.transport.network.flags.keys():
				order(sim, K.SEND_GEOLOGIST, flag)
		_run(sim, 400)
		for building: Building in sim.buildings.values():
			if building.crew != 0 and (building.product != Building.NOTHING or sim.economy.settlers[building.crew].task == Settler.Task.WORK):
				worked[building.type] = true
		_check_all(sim, "Runde %d" % round_number)
		var loaded: SaveGame.LoadResult = SaveGame.decode(sim.data, SaveGame.encode(sim))
		check_eq(loaded.error, "", "Laden")
		_run(sim, 60)
		_run(loaded.sim, 60)
		check_eq(loaded.sim.checksum(), sim.checksum(), "Runde %d: gleicher Verlauf nach dem Laden" % round_number)
		sim = loaded.sim
	for id: StringName in types:
		check(worked.has(id), "%s hat gearbeitet (%s)" % [id, _states(sim, id)])
	if types == WORKSHOPS:
		check(not sim.economy.geology.signs.is_empty(), "Geologen waren unterwegs")


func _states(sim: GameSim, id: StringName) -> String:
	for building: Building in sim.buildings.values():
		if building.type == id:
			return HousePanel.status_text(sim, building)
	return "fehlt"
