extends EconomyCase
## Bergbau, Metall, Werkzeuge, Vorgaben und Geologen.


func _mine(sim: GameSim, type: StringName, kind: int, amount: int) -> Building:
	var center: int = _offset(sim, Vector2i(-8, 0))
	_mountain(sim, center, 3)
	sim.map.set_deposit(center + 1, kind, amount)
	return _ready_house(sim, type, Vector2i(-8, 0))


func test_mine_uses_food_and_empties_its_vein() -> void:
	var sim: GameSim = _colony()
	var eaten_before: int = _stock(sim, &"fisch") + _stock(sim, &"brot") + _stock(sim, &"fleisch")
	var mine: Building = _mine(sim, &"kohlemine", WorldMap.Deposit.COAL, 5)
	var coal: int = _made(sim, &"kohle")
	_until(sim, 9000, func() -> bool: return mine.exhausted, "Vorkommen erschöpft")
	check_eq(_made(sim, &"kohle"), coal + 5, "Je Vorrat genau eine Kohle")
	check_eq(sim.map.deposit_amount(mine.node + 1), 0, "Nichts mehr im Boden")
	var used: int = 0
	for id: StringName in [&"fisch", &"brot", &"fleisch"] as Array[StringName]:
		used += sim.transport.used[0][sim.data.ware_index(id)]
	check_eq(used, 5, "Je Kohle eine Nahrung")
	check(eaten_before >= 5, "Genug Nahrung für den Versuch")
	check_eq(HousePanel.status_text(sim, mine), "Das Vorkommen ist erschöpft", "Das Fenster nennt den Grund")


func test_mine_without_food_waits() -> void:
	var sim: GameSim = _colony()
	for id: StringName in [&"fisch", &"brot", &"fleisch"] as Array[StringName]:
		_give(sim, id, -_stock(sim, id))
	var mine: Building = _mine(sim, &"eisenmine", WorldMap.Deposit.IRON, 5)
	_run(sim, 3000)
	check_eq(_made(sim, &"eisenerz"), 0, "Kein Erz ohne Nahrung")
	check(HousePanel.status_text(sim, mine).contains("Nahrung"), "Hinweis auf Nahrung")


func test_ore_to_weapons_in_turn() -> void:
	var sim: GameSim = _colony()
	_give(sim, &"eisenerz", 10)
	_give(sim, &"kohle", 30)
	_ready_house(sim, &"eisenschmelze", Vector2i(-8, 0))
	_ready_house(sim, &"waffenschmiede", Vector2i(7, 0))
	_until(sim, 9000, func() -> bool: return _made(sim, &"schwert") + _made(sim, &"schild") >= 6, "Sechs Waffen")
	check_eq(_made(sim, &"schwert"), 3, "Schwerter und Schilde wechseln sich ab")
	check(_made(sim, &"eisen") > sim.data.start_wares[5], "Eisen geschmolzen")


## Ein Betrieb ohne Werkzeug wartet; der Schlosser fertigt es ohne Zutun.
func test_missing_tool_is_forged_and_used() -> void:
	var sim: GameSim = _colony()
	_give(sim, &"nudelholz", -_stock(sim, &"nudelholz"))
	var smith: Building = _ready_house(sim, &"schlosserei", Vector2i(7, 0))
	_run(sim, 1500)
	check_eq(_made(sim, &"nudelholz"), 0, "Ohne Bedarf entsteht nichts")
	check_eq(sim.transport.used[0][5], 0, "Kein Eisen verschwendet")
	check(HousePanel.status_text(sim, smith).contains("Kein Werkzeug gewünscht"), "Das Fenster nennt den Grund")
	sim.take_events()
	var bakery: Building = _ready_house(sim, &"baeckerei", Vector2i(-8, 0))
	_run(sim, 20)
	check(sim.take_events().any(func(event: GameSim.SimEvent) -> bool: return event.text.contains("Nudelholz")), "Meldung über das fehlende Werkzeug")
	check(HousePanel.status_text(sim, bakery).contains("Nudelholz"), "Auch im Fenster")
	_until(sim, 5000, func() -> bool: return bakery.crew != 0, "Bäcker bricht auf")
	check_eq(_made(sim, &"nudelholz"), 1, "Genau eines gefertigt")
	order(sim, K.DEMOLISH, bakery.node)
	_until(sim, 2000, func() -> bool: return _stock(sim, &"nudelholz") == 1, "Nach dem Abriss kommt das Werkzeug zurück")


func test_tool_target_is_filled_once() -> void:
	var sim: GameSim = _colony()
	_give(sim, &"eisen", 10)
	_ready_house(sim, &"schlosserei", Vector2i(7, 0))
	_adjust(sim, K.SET_TOOL_TARGET, &"saege", 3)
	_adjust(sim, K.SET_TOOL_TARGET, &"bretter", 3)
	_adjust(sim, K.SET_TOOL_TARGET, &"axt", 999)
	check_eq(sim.transport.houses.settings[0].tool_targets[1], 0, "Bretter sind kein Werkzeug")
	check_eq(sim.transport.houses.settings[0].tool_targets[sim.data.ware_index(&"axt")], sim.data.max_tool_target, "Obergrenze")
	_adjust(sim, K.SET_TOOL_TARGET, &"axt", 0)
	_until(sim, 5000, func() -> bool: return _stock(sim, &"saege") == 3, "Drei Sägen")
	_run(sim, 2000)
	check_eq(_made(sim, &"saege"), 3, "Danach keine weitere")


func test_stock_limit_pauses_work() -> void:
	var sim: GameSim = _colony()
	_adjust(sim, K.SET_STOCK_LIMIT, &"wasser", 3)
	var well: Building = _ready_house(sim, &"brunnen", Vector2i(7, 0))
	_run(sim, 4000)
	var made: int = _made(sim, &"wasser")
	check(made >= 3 and made <= 5, "Höchstens das Unterwegs kommt noch dazu (%d)" % made)
	check(HousePanel.status_text(sim, well).contains("Vorrat reicht"), "Das Fenster nennt den Grund")
	_adjust(sim, K.SET_STOCK_LIMIT, &"wasser", PlayerSettings.NO_LIMIT)
	_run(sim, 1500)
	check(_made(sim, &"wasser") > made, "Ohne Grenze geht es weiter")


func test_shares_steer_scarce_wares() -> void:
	var sim: GameSim = _colony()
	_give(sim, &"kohle", -_stock(sim, &"kohle"))
	_give(sim, &"eisen", -_stock(sim, &"eisen"))
	_adjust(sim, K.SET_SHARE, &"kohle:eisenschmelze", 1)
	_adjust(sim, K.SET_SHARE, &"kohle:waffenschmiede", 3)
	_adjust(sim, K.SET_SHARE, &"kohle:muenzpraegerei", 0)
	_adjust(sim, K.SET_SHARE, &"kohle:muehle", 5)
	check(not sim.transport.houses.settings[0].shares.has("kohle:muehle"), "Eine Mühle braucht keine Kohle")
	var smelter: Building = _ready_house(sim, &"eisenschmelze", Vector2i(-8, 0))
	var armory: Building = _ready_house(sim, &"waffenschmiede", Vector2i(7, 0))
	var mint: Building = _ready_house(sim, &"muenzpraegerei", Vector2i(6, 5))
	_give(sim, &"kohle", 8)
	_until(sim, 4000, func() -> bool: return smelter.stock[4] + armory.stock[4] + mint.stock[4] == 8, "Kohle verteilt")
	check_eq([smelter.stock[4], armory.stock[4], mint.stock[4]], [2, 6, 0], "Im Verhältnis 1 zu 3")


func test_geologist_reports_what_is_there() -> void:
	var sim: GameSim = _colony()
	var center: int = _offset(sim, Vector2i(-9, 0))
	_mountain(sim, center, 3)
	for node: int in sim.map.grid.nodes_in_radius(center, 3):
		sim.map.set_deposit(node, WorldMap.Deposit.IRON if node % 2 == 0 else 0, 20 if node % 2 == 0 else 0)
	order(sim, K.SEND_GEOLOGIST, _hq_flag(sim))
	check_eq(sim.economy.settlers.size(), 1, "Ohne Berg in der Nähe bricht niemand auf")
	var flag: int = _hq_flag(sim) - 5
	_road(sim, _hq_flag(sim), flag, true)
	var hammers: int = _stock(sim, &"hammer")
	order(sim, K.SEND_GEOLOGIST, flag)
	check_eq(_stock(sim, &"hammer"), hammers - 1, "Er nimmt einen Hammer mit")
	_until(sim, 6000, func() -> bool: return _stock(sim, &"hammer") == hammers, "Er kehrt zurück")
	var signs: Dictionary[int, Geology.Sign] = sim.economy.geology.signs
	check_eq(signs.size(), sim.data.geologist_samples, "Alle Proben genommen")
	for sign: Geology.Sign in signs.values():
		var rich: bool = sim.map.deposit_amount(sign.node) > 0
		check_eq([sign.kind, sign.level], [WorldMap.Deposit.IRON, 3] if rich else [0, 0], "Schild an %d stimmt" % sign.node)
	check_eq(sim.take_events().filter(func(event: GameSim.SimEvent) -> bool: return event.text.contains("Eisenerz gefunden")).size(), 1, "Ein Fund wird einmal gemeldet")
	_run(sim, sim.data.sign_ticks)
	check(signs.is_empty(), "Schilder verschwinden")
	check_eq(people(sim, 0), sim.data.start_settlers + sim.data.start_soldiers, "Alle noch da")
