class_name TransportCase
extends TestCase
## Gemeinsame Hilfen und Dauerprüfung für alle Straßen- und Warentests.

const K: Dictionary = SimCommand.Kind


## Prüft alles, was zu jedem Zeitpunkt gelten muss.
static func consistency_errors(sim: GameSim) -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	var transport: Transport = sim.transport
	var network: RoadNetwork = transport.network
	var grid: HexGrid = sim.map.grid
	var leaving: Dictionary[int, int] = {}
	var incoming: Dictionary[int, int] = {}
	var present: Array[PackedInt32Array] = _present_wares(sim)
	for id: int in transport.wares:
		var ware: Ware = transport.wares[id]
		if ware.node != Ware.NOWHERE:
			if not network.flags.has(ware.node) or network.flags[ware.node].wares.count(id) != 1:
				errors.append("Ware %d liegt nicht genau einmal an ihrer Flagge" % id)
			if ware.carrier != 0:
				leaving[ware.node] = leaving.get(ware.node, 0) + 1
		elif not transport.carriers.has(ware.carrier) or transport.carriers[ware.carrier].load != id:
			errors.append("Ware %d schwebt" % id)
		if ware.reserved != Ware.NOWHERE:
			incoming[ware.reserved] = incoming.get(ware.reserved, 0) + 1
		if (ware.carrier == 0) != (ware.reserved == Ware.NOWHERE):
			errors.append("Ware %d: Träger und freigehaltener Platz passen nicht zusammen" % id)
	var lying: int = 0
	for node: int in network.flags:
		var flag: RoadFlag = network.flags[node]
		lying += flag.wares.size()
		if sim.map.object_kind[node] != WorldMap.Obj.FLAG:
			errors.append("Flagge %d fehlt auf der Karte" % node)
		if flag.wares.size() > sim.data.flag_capacity:
			errors.append("Flagge %d überfüllt" % node)
		if flag.leaving != leaving.get(node, 0) or flag.incoming != incoming.get(node, 0):
			errors.append("Flagge %d: Zusagen falsch gezählt" % node)
		if flag.wares.size() - flag.leaving + flag.incoming > sim.data.flag_capacity:
			errors.append("Flagge %d: zu viele Zusagen" % node)
	var loads: int = 0
	var workers: int = 0
	var road_nodes: int = 0
	for id: int in network.segments:
		var segment: RoadSegment = network.segments[id]
		workers += segment.carriers.size()
		road_nodes += segment.path.size() - 2
		for end: int in [segment.first(), segment.last()]:
			if network.flags[end].segments.count(id) != 1:
				errors.append("Abschnitt %d hängt nicht an Flagge %d" % [id, end])
		for i: int in range(1, segment.path.size()):
			if grid.distance(segment.path[i - 1], segment.path[i]) != 1:
				errors.append("Abschnitt %d hat eine Lücke" % id)
			if i < segment.path.size() - 1 and (sim.map.object_kind[segment.path[i]] != WorldMap.Obj.ROAD or sim.map.object_ref[segment.path[i]] != id):
				errors.append("Abschnitt %d fehlt auf der Karte" % id)
		var unmanned: bool = not transport.has_settler(segment)
		if segment.carriers.size() > 2 or (unmanned and transport.houses.realms[segment.player] == Houses.Realm.NONE):
			errors.append("Abschnitt %d hat %d Träger" % [id, segment.carriers.size()])
		for recruit: int in [segment.recruit, segment.animal_recruit]:
			if recruit != 0 and (not sim.economy.settlers.has(recruit) or sim.economy.settlers[recruit].segment != id):
				errors.append("Abschnitt %d wartet auf niemanden" % id)
		for carrier_id: int in segment.carriers:
			var carrier: Carrier = transport.carriers[carrier_id]
			loads += 1 if carrier.load != 0 else 0
			if carrier.segment != id or carrier.index < 0 or carrier.index >= segment.path.size() or carrier.goal < 0 or carrier.goal >= segment.path.size():
				errors.append("Träger %d steht falsch" % carrier_id)
	if workers != transport.carriers.size():
		errors.append("Träger ohne Straße")
	if road_nodes != sim.map.object_kind.count(WorldMap.Obj.ROAD) or network.flags.size() != sim.map.object_kind.count(WorldMap.Obj.FLAG):
		errors.append("Karte und Netz weichen ab")
	if lying + loads != transport.wares.size():
		errors.append("Warenzahl: %d liegen, %d getragen, %d vorhanden" % [lying, loads, transport.wares.size()])
	for player: int in sim.player_count():
		for type: int in sim.data.wares.size():
			if transport.created[player][type] != transport.used[player][type] + transport.lost[player][type] + present[player][type]:
				errors.append("Spieler %d: %s gehen nicht auf" % [player, sim.data.wares[type].name])
	_check_houses(sim, errors)
	_check_ships(sim, errors)
	return errors


## Alle Waren je Spieler und Art: an Flaggen, getragen, in Gebäuden, in der Hand.
static func _present_wares(sim: GameSim) -> Array[PackedInt32Array]:
	var present: Array[PackedInt32Array] = []
	for player: int in sim.player_count():
		var none: PackedInt32Array = PackedInt32Array()
		none.resize(sim.data.wares.size())
		present.append(none)
	for ware: Ware in sim.transport.wares.values():
		present[ware.player][ware.type] += 1
	for settler: Settler in sim.economy.settlers.values():
		if settler.load != Settler.NOTHING:
			present[settler.player][settler.load] += 1
		if settler.tool != Settler.NOTHING:
			present[settler.player][settler.tool] += 1
	for building: Building in sim.buildings.values():
		for type: int in sim.data.wares.size():
			present[building.player][type] += building.stock[type]
		for order_entry: Vector2i in building.outbox:
			present[building.player][order_entry.x] += 1
		for unit: Vector2i in building.packed:
			if unit.x >= 0:
				present[building.player][unit.x] += 1
	for ship: Ship in sim.shipping.ships.values():
		for kind: int in _aboard(ship):
			if kind >= 0:
				present[ship.player][kind] += 1
	return present


## Ladung samt allem, was gerade über den Steg geht.
static func _aboard(ship: Ship) -> PackedInt32Array:
	var kinds: PackedInt32Array = PackedInt32Array()
	for unit: Vector2i in ship.cargo:
		kinds.append(unit.x)
	for unit: Vector3i in ship.moving:
		kinds.append(unit.x)
	return kinds


## Bestellungen, Siedler und Bestände der Gebäude.
static func _check_houses(sim: GameSim, errors: PackedStringArray) -> void:
	var coming: Dictionary[Vector2i, int] = {}
	for ware: Ware in sim.transport.wares.values():
		if ware.house != 0:
			var key: Vector2i = Vector2i(ware.house, ware.type)
			coming[key] = coming.get(key, 0) + 1
	for settler: Settler in sim.economy.settlers.values():
		if settler.load_house != 0:
			var key: Vector2i = Vector2i(settler.load_house, settler.load)
			coming[key] = coming.get(key, 0) + 1
		if settler.house != 0 and (not sim.buildings.has(settler.house) or sim.buildings[settler.house].crew != settler.id):
			errors.append("Siedler %d gehört zu keinem Gebäude" % settler.id)
	for building: Building in sim.buildings.values():
		for order_entry: Vector2i in building.outbox:
			var key: Vector2i = Vector2i(order_entry.y, order_entry.x)
			coming[key] = coming.get(key, 0) + 1
	for building: Building in sim.buildings.values():
		if building.crew != 0 and (not sim.economy.settlers.has(building.crew) or sim.economy.settlers[building.crew].house != building.id):
			errors.append("Gebäude %d wartet auf niemanden" % building.id)
		var def: GameData.BuildingDef = sim.transport.houses.def_of(building)
		if sim.map.owner[building.node] != building.player or sim.map.owner[sim.transport.houses.flag_of(building)] != building.player:
			errors.append("Gebäude %d steht auf fremdem Land" % building.id)
		_check_military(sim, building, def, errors)
		if def.work != null and building.phase == Building.Phase.DONE:
			if building.crew != 0 and sim.economy.settlers[building.crew].tool != def.work.tool:
				errors.append("Gebäude %d: Arbeiter mit falschem Werkzeug" % building.id)
			if building.product != Building.NOTHING and building.crew == 0:
				errors.append("Gebäude %d stellt ohne Arbeiter etwas her" % building.id)
			for input: GameData.InputDef in def.work.inputs:
				var supply: int = 0
				for type: int in input.types:
					supply += building.stock[type] + building.coming[type]
				if supply > input.stock:
					errors.append("Gebäude %d bekommt zu viel" % building.id)
		for type: int in sim.data.wares.size():
			if building.coming[type] != coming.get(Vector2i(building.id, type), 0):
				errors.append("Gebäude %d erwartet %d Waren der Art %d, unterwegs sind %d" % [
					building.id, building.coming[type], type, coming.get(Vector2i(building.id, type), 0)])
			if building.stock[type] < 0 or sim.transport.lost[building.player][type] < 0:
				errors.append("Gebäude %d hat negativen Bestand" % building.id)
			if building.phase == Building.Phase.CONSTRUCTION and building.stock[type] + building.built_in[type] + building.coming[type] > def.cost.get(sim.data.wares[type].id, 0):
				errors.append("Baustelle %d bekommt zu viel" % building.id)


static func _check_ships(sim: GameSim, errors: PackedStringArray) -> void:
	for ship: Ship in sim.shipping.ships.values():
		if sim.rules.seas[ship.node()] == 0:
			errors.append("Schiff %d liegt auf dem Trockenen" % ship.id)
		if ship.cargo.size() + ship.moving.size() > sim.data.ship_capacity:
			errors.append("Schiff %d ist überladen" % ship.id)
		if ship.voyage != 0 and not sim.shipping.voyages.has(ship.voyage):
			errors.append("Schiff %d hat eine unbekannte Fahrt" % ship.id)
		if not sim.vision[ship.player].sources.has(Shipping.SIGHT_ID_BASE + ship.id):
			errors.append("Schiff %d sieht nichts" % ship.id)
	for building: Building in sim.buildings.values():
		for unit: Vector2i in building.packed:
			if unit.y < 0 and not sim.shipping.voyages.has(-unit.y):
				errors.append("Hafen %d packt für eine unbekannte Fahrt" % building.id)


static func _check_military(sim: GameSim, building: Building, def: GameData.BuildingDef, errors: PackedStringArray) -> void:
	var capacity: int = def.military.soldiers if def.military != null else 0
	if building.garrison.size() + (1 if building.guard != 0 and capacity > 0 else 0) > capacity:
		errors.append("Gebäude %d ist überbelegt" % building.id)
	for state: Vector2i in building.garrison:
		if state.y < 1 or state.y > sim.data.ranks[state.x].health:
			errors.append("Gebäude %d hat einen Soldaten mit Gesundheit %d" % [building.id, state.y])
	if building.besieger != 0:
		var besieger: Settler = sim.economy.settlers.get(building.besieger)
		if besieger == null or besieger.target != building.id or besieger.player == building.player:
			errors.append("Gebäude %d hat einen falschen Angreifer" % building.id)
	if building.guard != 0:
		var guard: Settler = sim.economy.settlers.get(building.guard)
		if guard == null or guard.target != building.id or guard.player != building.player:
			errors.append("Gebäude %d hat einen falschen Verteidiger" % building.id)
	if building.holds_land != sim.vision[building.player].sources.has(building.id):
		errors.append("Gebäude %d: Sicht und Gebiet passen nicht zusammen" % building.id)
	if building.holds_land and capacity > 0 and building.garrison.is_empty() and building.guard == 0 and building.besieger == 0:
		errors.append("Gebäude %d hält Land ohne Besatzung" % building.id)


## Alle Menschen eines Spielers: im Lager, unterwegs, im Betrieb, auf Straßen.
static func people(sim: GameSim, player: int) -> int:
	var total: int = sim.transport.houses.free_settlers(player)
	for settler: Settler in sim.economy.settlers.values():
		if settler.player == player and settler.job != Settler.Job.PACK_ANIMAL:
			total += 1
	for building: Building in sim.buildings.values():
		if building.player == player:
			total += sim.transport.houses.soldier_count(building)
			for unit: Vector2i in building.packed:
				total += 1 if unit.x < 0 and unit.x != Ship.ANIMAL else 0
	for segment: RoadSegment in sim.transport.network.segments.values():
		if segment.player == player and sim.transport.has_settler(segment):
			total += 1
	for ship: Ship in sim.shipping.ships.values():
		if ship.player == player:
			for kind: int in _aboard(ship):
				total += 1 if kind < 0 and kind != Ship.ANIMAL else 0
	# Gefallene zählen mit, damit die Summe nur durch Zuzug wächst.
	return total + sim.military.fallen[player]


static func _sum(values: PackedInt32Array) -> int:
	var total: int = 0
	for value: int in values:
		total += value
	return total


func _check_all(sim: GameSim, label: String) -> void:
	check_eq(consistency_errors(sim), PackedStringArray(), label)


func _road(sim: GameSim, from: int, to: int, with_flags: bool = false) -> void:
	sim.queue(SimCommand.road(0, sim.transport.rules.find_path(from, to, 0), with_flags))
	sim.step()


func _depot(sim: GameSim, kind: int, node: int, ware: StringName = &"staemme") -> void:
	order(sim, kind, node, ware)


func _run(sim: GameSim, ticks: int) -> void:
	for i: int in ticks:
		sim.step()
