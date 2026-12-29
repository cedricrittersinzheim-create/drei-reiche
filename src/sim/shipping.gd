class_name Shipping
extends RefCounted
## Schiffe und Häfen.
##
## Fracht richtet sich nach dem Bedarf: Was in einem Landesteil fehlt und in
## einem anderen liegt, wandert über die Straße in dessen Hafen, wird gepackt
## und verschifft. Landesteil heißt alles, was Straßen miteinander verbinden.
## Der Spieler bestimmt nur die Zahl der Schiffe und befiehlt Fahrten.

const PLAN_INTERVAL: int = 60
const GATHER_INTERVAL: int = 20
## In diesem Abstand prüft ein Erkunder, ob ringsum noch viel unbekannt ist.
const UNKNOWN_RING: int = 4
## Schrittweite der Suche nach ungesehenen Küsten; eine Primzahl, damit sie jeden Knoten trifft.
const PATROL_STRIDE: int = 7919
## So nah am Land zählt Wasser als Küste.
const PATROL_COAST: int = 3
## Kennungen für die Sicht der Schiffe.
const SIGHT_ID_BASE: int = 1 << 28
## Meldungen über Fahrten, die nicht stattfinden können.
const NO_SITE: String = "Hier kann keine Expedition landen"
const NO_HARBOR: String = "Dafür ist ein fertiger Hafen am selben Meer nötig"


## Ein Landesteil bei der Verteilung der Fracht.
class Region:
	extends RefCounted
	var harbors: Array[Building] = []
	var stores: Array[Building] = []
	## Fehlendes: je Eintrag gleichwertige Arten und die Anzahl.
	var slots: Array[Slot] = []
	## Was schon da oder hierher unterwegs ist.
	var supply: Dictionary[int, int] = {}


class Slot:
	extends RefCounted
	var kinds: PackedInt32Array
	var count: int


var economy: Economy
var territory: Territory
var military: Military
var houses: Houses
var transport: Transport
var network: RoadNetwork
var map: WorldMap
var grid: HexGrid
var data: GameData
var vision: Array[Vision]
var routes: SeaRoutes
var ships: Dictionary[int, Ship] = {}
var voyages: Dictionary[int, Voyage] = {}
var next_ship_id: int = 1
var next_voyage_id: int = 1

var _tick: int = 0


func _init(army: Military) -> void:
	military = army
	territory = army.territory
	economy = army.economy
	houses = army.houses
	transport = army.transport
	network = transport.network
	map = army.map
	grid = army.grid
	data = army.data
	vision = army.vision
	routes = SeaRoutes.new(transport.rules.rules)


func step(tick: int) -> void:
	_tick = tick
	for yard: Building in economy.launches:
		_launch(yard)
	economy.launches.clear()
	for soldier: Settler in economy.boarding:
		_board(soldier)
	economy.boarding.clear()
	if tick % GATHER_INTERVAL == 0:
		for voyage: Voyage in voyages.values():
			_gather(voyage)
	if tick % PLAN_INTERVAL < vision.size():
		var player: int = tick % PLAN_INTERVAL
		if houses.realms[player] == Houses.Realm.DEFEATED:
			_give_up(player)
		else:
			_plan_freight(player)
			_dispatch(player)
	for ship: Ship in ships.values():
		_step_ship(ship)


func count_ships(player: int) -> int:
	var total: int = 0
	for ship: Ship in ships.values():
		if ship.player == player:
			total += 1
	return total


func _count() -> void:
	for player: int in economy.production.ships.size():
		economy.production.ships[player] = count_ships(player)


#region Schiffe kommen und gehen


func _launch(yard: Building) -> void:
	var anchor: int = routes.anchor_of(yard.node)
	if anchor == HexGrid.NONE:
		return
	add_ship(yard.player, anchor)
	economy.tell(yard, "Ein Schiff läuft vom Stapel", false)


func add_ship(player: int, at_node: int) -> Ship:
	var ship: Ship = Ship.create(player, at_node)
	ship.id = next_ship_id
	next_ship_id += 1
	ships[ship.id] = ship
	_look_around(ship)
	_count()
	return ship


## Ein besiegtes Reich verliert seine Schiffe samt Ladung.
func _give_up(player: int) -> void:
	for ship: Ship in ships.values():
		if ship.player != player:
			continue
		_land_moving(ship)
		for unit: Vector2i in ship.cargo:
			if unit.x >= 0:
				transport.count_loss(player, unit.x, ship.node())
		vision[player].remove_source(SIGHT_ID_BASE + ship.id)
		ships.erase(ship.id)
	for voyage: Voyage in voyages.values():
		if voyage.player == player:
			voyages.erase(voyage.id)
	_count()


func _look_around(ship: Ship) -> void:
	vision[ship.player].remove_source(SIGHT_ID_BASE + ship.id)
	vision[ship.player].add_source(SIGHT_ID_BASE + ship.id, ship.node(), data.ship_vision)


#endregion
#region Bedarf und Fracht


func region_of(harbor: Building) -> Region:
	var region: Region = Region.new()
	var flag: int = houses.flag_of(harbor)
	for store: Building in houses.storages(harbor.player):
		if network.ticks_between(houses.flag_of(store), flag) >= 0:
			region.stores.append(store)
			if houses.is_harbor(store):
				region.harbors.append(store)
	return region


func _plan_freight(player: int) -> void:
	var regions: Array[Region] = []
	for harbor: Building in houses.harbors(player):
		if not regions.any(func(region: Region) -> bool: return region.harbors.has(harbor)):
			regions.append(region_of(harbor))
	if regions.size() < 2:
		return
	var main: Building = houses.main_storage(player)
	for region: Region in regions:
		_find_needs(region, player, region.stores.has(main))
	var under_way: Dictionary[Vector2i, int] = {}
	for region: Region in regions:
		for slot: Slot in region.slots:
			_cover(slot, region.supply)
			for i: int in slot.count:
				if not _fetch(slot.kinds, region, regions, under_way):
					break
	_bring_equipment(player, main, regions, under_way)


## Zieht vom Bedarf ab, was schon da ist oder kommt.
static func _cover(slot: Slot, supply: Dictionary[int, int]) -> void:
	for kind: int in slot.kinds:
		var used: int = mini(slot.count, supply.get(kind, 0))
		slot.count -= used
		supply[kind] = supply.get(kind, 0) - used


func _find_needs(region: Region, player: int, is_main: bool) -> void:
	for store: Building in region.stores:
		for type: int in data.wares.size():
			_add_supply(region, type, store.stock[type])
		_add_supply(region, Ship.ANIMAL, store.animals)
		_add_supply(region, Ship.PERSON, store.settlers)
		_add_supply(region, Ship.SOLDIER, houses.soldier_count(store))
	for harbor: Building in houses.harbors(player):
		for unit: Vector2i in harbor.packed:
			_note_cargo(region, unit)
	for ship: Ship in ships.values():
		if ship.player == player:
			for unit: Vector2i in ship.cargo:
				_note_cargo(region, unit)
			for unit: Vector3i in ship.moving:
				_note_cargo(region, Vector2i(unit.x, unit.y))
	var people: int = 0 if is_main else data.spare_settlers
	var animals: int = 0
	var soldiers: int = 0
	var expected: Dictionary[int, int] = military.arriving()
	for segment: RoadSegment in network.segments.values():
		if segment.player != player or network.ticks_between(segment.first(), houses.flag_of(region.harbors[0])) < 0:
			continue
		if segment.recruit == 0 and not transport.has_settler(segment):
			people += 1
		if segment.wants_animal and segment.animal_recruit == 0:
			animals += 1
	for building: Building in houses.all.values():
		if building.player != player or not economy.is_connected_to(building, region.stores):
			continue
		if building.crew == 0 and economy.needed_job(building) >= 0:
			people += 1
		if houses.wants_worker(building) and houses.def_of(building).work.tool >= 0:
			_add_slot(region, PackedInt32Array([houses.def_of(building).work.tool]), 1)
		_find_ware_needs(region, building)
		if building.phase != Building.Phase.DONE:
			continue
		if houses.def_of(building).military != null:
			soldiers += maxi(0, military.wanted_soldiers(building) - building.garrison.size() - expected.get(building.id, 0))
		elif building.holds_land and not is_main:
			soldiers += data.harbor_guard
	# Auch eine Fahrt, die hier vorbereitet wird, darf aus der Ferne versorgt werden.
	for voyage: Voyage in voyages.values():
		if voyage.kind != Voyage.Kind.SETTLE or not region.harbors.any(func(harbor: Building) -> bool: return harbor.id == voyage.harbor):
			continue
		for need: Vector2i in voyage.wanted:
			if need.x == Ship.PERSON:
				people += need.y
			else:
				_add_slot(region, PackedInt32Array([need.x]), need.y)
	_add_slot(region, PackedInt32Array([Ship.PERSON]), people)
	_add_slot(region, PackedInt32Array([Ship.ANIMAL]), animals)
	_add_slot(region, PackedInt32Array([Ship.SOLDIER]), soldiers)


func _find_ware_needs(region: Region, building: Building) -> void:
	var def: GameData.BuildingDef = houses.def_of(building)
	if building.phase == Building.Phase.DONE and def.work != null:
		for input: GameData.InputDef in def.work.inputs:
			var most: int = 0
			for type: int in input.types:
				most = maxi(most, houses.missing(building, type))
			_add_slot(region, input.types, most)
		return
	for type: int in houses.needed_types(building):
		_add_slot(region, PackedInt32Array([type]), houses.missing(building, type))


static func _add_slot(region: Region, kinds: PackedInt32Array, count: int) -> void:
	if count > 0:
		var slot: Slot = Slot.new()
		slot.kinds = kinds
		slot.count = count
		region.slots.append(slot)


static func _add_supply(region: Region, kind: int, count: int) -> void:
	region.supply[kind] = region.supply.get(kind, 0) + count


func _note_cargo(region: Region, unit: Vector2i) -> void:
	if region.harbors.any(func(harbor: Building) -> bool: return harbor.id == unit.y):
		_add_supply(region, Ship.SOLDIER if Ship.is_soldier(unit.x) else unit.x, 1)


## Packt eine Einheit für den Landesteil oder schickt sie zum Hafen, der sie
## verschiffen kann. under_way merkt sich, was dorthin schon läuft.
func _fetch(kinds: PackedInt32Array, to: Region, regions: Array[Region], under_way: Dictionary[Vector2i, int]) -> bool:
	for from: Region in regions:
		if from == to:
			continue
		var link: Array[Building] = _link(from, to)
		if link.is_empty():
			continue
		for kind: int in kinds:
			if _ship_unit(kind, from, link[0], link[1].id, under_way):
				return true
	return false


## Nächstes Hafenpaar am selben Meer: Abfahrt und Ziel, oder leer.
func _link(from: Region, to: Region) -> Array[Building]:
	var best: Array[Building] = []
	var least: int = 0
	for a: Building in from.harbors:
		for b: Building in to.harbors:
			if routes.sea_at(routes.anchor_of(a.node)) != routes.sea_at(routes.anchor_of(b.node)):
				continue
			var away: int = grid.distance(a.node, b.node)
			if best.is_empty() or away < least:
				best = [a, b]
				least = away
	return best


func _ship_unit(kind: int, from: Region, harbor: Building, to_harbor: int, under_way: Dictionary[Vector2i, int]) -> bool:
	if _spare(from, kind) <= 0:
		return false
	if _pack(harbor, kind, to_harbor, false):
		return true
	var key: Vector2i = Vector2i(harbor.id, kind)
	if not under_way.has(key):
		under_way[key] = _coming(harbor, kind)
	if under_way[key] > 0:
		under_way[key] -= 1
		return true
	return _send_to_harbor(kind, from.stores, harbor)


## So viel davon kann der Landesteil entbehren.
func _spare(region: Region, kind: int) -> int:
	var total: int = 0
	for store: Building in region.stores:
		total += _amount(store, kind)
	if kind == Ship.PERSON:
		return total - data.spare_settlers
	if kind == Ship.SOLDIER:
		return total - data.harbor_guard
	return total


func _amount(store: Building, kind: int) -> int:
	if kind >= 0:
		return store.stock[kind]
	if kind == Ship.ANIMAL:
		return store.animals
	return store.settlers if kind == Ship.PERSON else houses.soldier_count(store)


## Legt eine Einheit aus dem Bestand des Hafens zum Verladen bereit.
func _pack(harbor: Building, kind: int, goal: int, strongest: bool) -> bool:
	if _amount(harbor, kind) <= 0:
		return false
	if kind >= 0:
		harbor.stock[kind] -= 1
	elif kind == Ship.ANIMAL:
		harbor.animals -= 1
	elif kind == Ship.PERSON:
		harbor.settlers -= 1
	else:
		kind = Ship.SOLDIER - military.take_soldier(harbor, strongest).x
	harbor.packed.append(Vector2i(kind, goal))
	return true


## Was derselben Art gerade zum Hafen unterwegs ist.
func _coming(harbor: Building, kind: int) -> int:
	if kind >= 0:
		return harbor.coming[kind]
	var total: int = 0
	for settler: Settler in economy.settlers.values():
		if settler.target != harbor.id or settler.task != Settler.Task.TRAVEL:
			continue
		if kind == Ship.SOLDIER:
			total += 1 if settler.job == Settler.Job.SOLDIER else 0
		elif kind == Ship.PERSON:
			total += 1 if settler.job == Settler.Job.PASSENGER else 0
		else:
			total += 1 if settler.job == Settler.Job.PACK_ANIMAL else 0
	return total


## Schickt eine Einheit aus dem nächsten anderen Lager über die Straße zum Hafen.
func _send_to_harbor(kind: int, stores: Array[Building], harbor: Building) -> bool:
	var store: Building = economy.nearest(stores, houses.flag_of(harbor),
		func(candidate: Building) -> bool: return candidate != harbor and _amount(candidate, kind) > 0)
	if store == null:
		return false
	if kind >= 0:
		store.stock[kind] -= 1
		store.outbox.append(Vector2i(kind, harbor.id))
		harbor.coming[kind] += 1
		return true
	if kind == Ship.SOLDIER:
		military.transfer(store, harbor)
		return true
	var traveller: Settler = Settler.create(harbor.player, Settler.Job.PASSENGER, store.node)
	if kind == Ship.ANIMAL:
		store.animals -= 1
		traveller.job = Settler.Job.PACK_ANIMAL
	else:
		store.settlers -= 1
	traveller.target = harbor.id
	economy.register(traveller)
	return true


## Ausrüstung für Soldaten sammelt sich dort, wo sie ausgebildet werden.
func _bring_equipment(player: int, main: Building, regions: Array[Region], under_way: Dictionary[Vector2i, int]) -> void:
	for home: Region in regions:
		if not home.stores.has(main):
			continue
		for from: Region in regions:
			if from == home:
				continue
			for type: int in houses.people_of(player).recruits:
				for store: Building in from.stores:
					for i: int in store.stock[type]:
						_fetch(PackedInt32Array([type]), home, [from] as Array[Region], under_way)


#endregion
#region Fahrten


## Liefert den nächsten Hafen, von dem aus ein Schiff den Ankerplatz erreicht.
func harbor_towards(player: int, anchor: int) -> Building:
	var best: Building = null
	for harbor: Building in houses.harbors(player):
		if anchor == HexGrid.NONE or routes.sea_at(routes.anchor_of(harbor.node)) != routes.sea_at(anchor):
			continue
		if best == null or grid.distance(harbor.node, anchor) < grid.distance(best.node, anchor):
			best = harbor
	return best


## Kann hier eine Expedition einen Hafen gründen?
func is_landing_site(player: int, node: int) -> bool:
	return check_landing(player, node) == BuildRules.Reason.OK


func check_landing(player: int, node: int) -> int:
	if vision[player].state_of(node) == Vision.State.UNKNOWN:
		return BuildRules.Reason.UNKNOWN_LAND
	if map.owner[node] != WorldMap.NO_OWNER:
		return BuildRules.Reason.OWNED_LAND
	var reason: int = transport.rules.rules.check_building(node, WorldMap.NO_OWNER, BuildRules.BuildClass.HARBOR)
	if reason == BuildRules.Reason.OK and routes.anchor_of(node) == HexGrid.NONE:
		return BuildRules.Reason.NO_COAST
	return reason


## Alle bekannten Bauplätze für Expeditionen an Meeren mit eigenem Hafen.
func landing_sites(player: int) -> PackedInt32Array:
	var seas: Dictionary[int, bool] = _own_seas(player)
	var result: PackedInt32Array = PackedInt32Array()
	if seas.is_empty():
		return result
	for node: int in grid.count:
		if map.owner[node] == WorldMap.NO_OWNER and transport.rules.rules.is_at_coast(node) \
				and is_landing_site(player, node) and seas.has(routes.sea_at(routes.anchor_of(node))):
			result.append(node)
	return result


func _own_seas(player: int) -> Dictionary[int, bool]:
	var seas: Dictionary[int, bool] = {}
	for harbor: Building in houses.harbors(player):
		seas[routes.sea_at(routes.anchor_of(harbor.node))] = true
	seas.erase(0)
	return seas


func harbor_type(player: int) -> GameData.BuildingDef:
	for def: GameData.BuildingDef in houses.people_of(player).buildings.values():
		if def.size == BuildRules.BuildClass.HARBOR:
			return def
	return null


## Rüstet eine Expedition aus. Liefert einen Hinderungsgrund oder "".
func settle(player: int, site: int) -> String:
	if not is_landing_site(player, site):
		return NO_SITE
	var harbor: Building = harbor_towards(player, routes.anchor_of(site))
	if harbor == null:
		return NO_HARBOR
	if voyage_from(harbor) != null:
		return "In diesem Hafen wird schon eine Fahrt vorbereitet"
	var voyage: Voyage = _new_voyage(player, Voyage.Kind.SETTLE, harbor)
	voyage.goal = site
	voyage.anchor = routes.anchor_of(site)
	voyage.wanted = [Vector2i(Ship.PERSON, data.settle_people)]
	var cost: Dictionary[StringName, int] = harbor_type(player).cost
	for type: int in data.wares.size():
		var count: int = cost.get(data.wares[type].id, 0) + data.settle_wares[type]
		if count > 0:
			voyage.wanted.append(Vector2i(type, count))
	return ""


func explore(player: int, harbor: Building) -> String:
	if harbor == null or harbor.player != player or not houses.is_harbor(harbor) or routes.anchor_of(harbor.node) == HexGrid.NONE:
		return NO_HARBOR
	if voyage_from(harbor) != null:
		return "In diesem Hafen wird schon eine Fahrt vorbereitet"
	if _next_sight(player, routes.anchor_of(harbor.node), 0) == HexGrid.NONE:
		return "Dieses Meer ist vollständig erkundet"
	var voyage: Voyage = _new_voyage(player, Voyage.Kind.EXPLORE, harbor)
	voyage.legs = data.explore_legs
	voyage.ready = true
	return ""


## Schickt Soldaten aus den Lagern übers Meer. Liefert einen Hinderungsgrund oder "".
func raid(player: int, target: Building, count: int) -> String:
	var landing: Vector2i = find_landing(player, target)
	if landing.x == HexGrid.NONE:
		return "Kein Hafen und kein Landeplatz verbinden dich mit diesem Ziel"
	var harbor: Building = muster_harbor(player, landing.x)
	var able: int = _raiders(harbor)
	if able == 0:
		return "In den Lagern bei deinem Hafen warten keine Soldaten"
	if voyage_from(harbor) != null:
		return "In diesem Hafen wird schon eine Fahrt vorbereitet"
	var voyage: Voyage = _new_voyage(player, Voyage.Kind.RAID, harbor)
	voyage.goal = target.id
	voyage.anchor = landing.x
	voyage.shore = landing.y
	voyage.wanted = [Vector2i(Ship.SOLDIER, mini(mini(count, able), data.raid_max))]
	return ""


## So viele Soldaten könnten übers Meer gegen dieses Gebäude ziehen.
func available_by_sea(player: int, target: Building) -> int:
	var landing: Vector2i = find_landing(player, target)
	if landing.x == HexGrid.NONE:
		return 0
	return mini(_raiders(muster_harbor(player, landing.x)), data.raid_max)


## Der Hafen am selben Meer, bei dem die meisten Soldaten warten.
func muster_harbor(player: int, anchor: int) -> Building:
	var best: Building = null
	var most: int = -1
	for harbor: Building in houses.harbors(player):
		if routes.sea_at(routes.anchor_of(harbor.node)) == routes.sea_at(anchor) and _raiders(harbor) > most:
			best = harbor
			most = _raiders(harbor)
	return best


## Soldaten in allen Lagern bei diesem Hafen; wer Land hält, behält einen Mann.
func _raiders(harbor: Building) -> int:
	var total: int = 0
	for store: Building in region_of(harbor).stores:
		total += maxi(0, houses.soldier_count(store) - (1 if store.holds_land else 0))
	return total


## Landeplatz in Fußweite des Ziels: x = Ankerplatz, y = Uferknoten.
func find_landing(player: int, target: Building) -> Vector2i:
	var seas: Dictionary[int, bool] = _own_seas(player)
	var best: Vector2i = Vector2i(HexGrid.NONE, HexGrid.NONE)
	if seas.is_empty():
		return best
	var gate: int = houses.flag_of(target)
	var least: int = 0
	for node: int in transport.rules.walkable_area(gate, data.landing_radius):
		var away: int = grid.distance(node, gate)
		if best.x != HexGrid.NONE and away >= least:
			continue
		for dir: int in HexGrid.DIR_COUNT:
			var water: int = grid.neighbor(node, dir)
			if water != HexGrid.NONE and seas.has(routes.sea_at(water)):
				best = Vector2i(water, node)
				least = away
				break
	return best


func voyage_from(harbor: Building) -> Voyage:
	for voyage: Voyage in voyages.values():
		if voyage.harbor == harbor.id and _ship_of(voyage) == null:
			return voyage
	return null


## Bricht die Vorbereitung einer Fahrt ab.
func cancel(harbor: Building) -> bool:
	var voyage: Voyage = voyage_from(harbor)
	if voyage == null:
		return false
	_end(voyage)
	return true


func _new_voyage(player: int, kind: int, harbor: Building) -> Voyage:
	var voyage: Voyage = Voyage.new()
	voyage.id = next_voyage_id
	next_voyage_id += 1
	voyage.player = player
	voyage.kind = kind
	voyage.harbor = harbor.id
	voyage.since = _tick
	voyages[voyage.id] = voyage
	return voyage


## Beendet die Fahrt. Was noch im Hafen gepackt liegt, kommt zurück ins Lager.
func _end(voyage: Voyage) -> void:
	var harbor: Building = houses.all.get(voyage.harbor)
	if harbor != null:
		for unit: Vector2i in harbor.packed.duplicate():
			if unit.y == voyage.label():
				harbor.packed.erase(unit)
				economy.admit(harbor, unit.x)
	var ship: Ship = _ship_of(voyage)
	if ship != null:
		ship.voyage = 0
		ship.harbor = 0
	voyages.erase(voyage.id)


func _ship_of(voyage: Voyage) -> Ship:
	for ship: Ship in ships.values():
		if ship.voyage == voyage.id:
			return ship
	return null


## Sammelt im Hafen, was die Fahrt braucht.
func _gather(voyage: Voyage) -> void:
	if _ship_of(voyage) != null:
		return
	var harbor: Building = houses.all.get(voyage.harbor)
	if harbor == null:
		_end(voyage)
		return
	if voyage.ready:
		return
	if voyage.kind == Voyage.Kind.SETTLE and not is_landing_site(voyage.player, voyage.goal):
		economy.tell(harbor, NO_SITE, true)
		_end(voyage)
		return
	var stores: Array[Building] = region_of(harbor).stores
	var open: int = 0
	for i: int in voyage.wanted.size():
		var kind: int = voyage.wanted[i].x
		while voyage.wanted[i].y > 0 and _pack(harbor, kind, voyage.label(), true):
			voyage.wanted[i].y -= 1
		var missing: int = voyage.wanted[i].y - _coming(harbor, kind)
		while missing > 0 and _send_to_harbor(kind, stores, harbor):
			missing -= 1
		open += voyage.wanted[i].y
	if open == 0:
		voyage.ready = true
	elif voyage.kind == Voyage.Kind.RAID and _tick - voyage.since >= data.raid_gather:
		# Wer bis jetzt nicht kam, bleibt hier.
		voyage.wanted.clear()
		if harbor.packed.any(func(unit: Vector2i) -> bool: return unit.y == voyage.label()):
			voyage.ready = true
		else:
			economy.tell(harbor, "Für den Angriff übers Meer fanden sich keine Soldaten", true)
			_end(voyage)


## Teilt freie Schiffe ein: zuerst für befohlene Fahrten, dann für Fracht.
func _dispatch(player: int) -> void:
	for voyage: Voyage in voyages.values():
		if voyage.player == player and voyage.ready and _ship_of(voyage) == null:
			var ship: Ship = _free_ship(player, houses.all.get(voyage.harbor))
			if ship != null:
				ship.voyage = voyage.id
				ship.harbor = voyage.harbor
				_sail(ship, routes.anchor_of(houses.all[voyage.harbor].node))
	for harbor: Building in houses.harbors(player):
		var waiting: int = harbor.packed.filter(func(unit: Vector2i) -> bool: return unit.y > 0).size()
		for ship: Ship in ships.values():
			if ship.player != player or ship.harbor != harbor.id or ship.voyage != 0:
				continue
			if ship.task == Ship.Task.LOAD or (ship.task == Ship.Task.SAIL and ship.is_empty()):
				waiting -= data.ship_capacity
		if waiting <= 0:
			continue
		var ship: Ship = _free_ship(player, harbor)
		if ship != null:
			ship.harbor = harbor.id
			_sail(ship, routes.anchor_of(harbor.node))


func _free_ship(player: int, harbor: Building) -> Ship:
	if harbor == null:
		return null
	var anchor: int = routes.anchor_of(harbor.node)
	var best: Ship = null
	var least: int = 0
	for ship: Ship in ships.values():
		if ship.player != player or ship.task != Ship.Task.IDLE or not ship.is_empty():
			continue
		var away: int = routes.distance(ship.node(), anchor)
		if away >= 0 and (best == null or away < least):
			best = ship
			least = away
	return best


#endregion
#region Ein Schiff führt seinen Auftrag aus


func _sail(ship: Ship, to: int) -> void:
	var course: PackedInt32Array = routes.course(ship.node(), to)
	if course.is_empty():
		ship.task = Ship.Task.IDLE
		return
	ship.course = course
	ship.at = 0
	ship.progress = 0
	ship.task = Ship.Task.SAIL


func _step_ship(ship: Ship) -> void:
	if ship.is_sailing():
		ship.progress += 1
		if ship.progress < data.ship_step:
			return
		ship.progress = 0
		ship.at += 1
		_look_around(ship)
		if ship.is_sailing():
			return
	match ship.task:
		Ship.Task.IDLE:
			if not ship.is_empty() and (_tick + ship.id) % GATHER_INTERVAL == 0:
				_bring_home(ship)
		Ship.Task.SAIL:
			_arrive(ship)
		Ship.Task.LOAD:
			_load(ship, houses.all.get(ship.harbor))
		Ship.Task.UNLOAD:
			_unload(ship, houses.all.get(ship.harbor))
		Ship.Task.SETTLE:
			_help_settling(ship)
		Ship.Task.LAND:
			_land_soldiers(ship)
		Ship.Task.AWAIT:
			_await_soldiers(ship)


## Ohne Auftrag zum nächsten eigenen Hafen, mit oder ohne Ladung.
func _bring_home(ship: Ship) -> void:
	_land_moving(ship)
	var harbor: Building = harbor_towards(ship.player, ship.node())
	if harbor != null:
		ship.harbor = harbor.id
		_sail(ship, routes.anchor_of(harbor.node))


func _arrive(ship: Ship) -> void:
	var voyage: Voyage = voyages.get(ship.voyage)
	if voyage != null and ship.harbor == 0:
		_reach_goal(ship, voyage)
		return
	var harbor: Building = houses.all.get(ship.harbor)
	if harbor == null or not houses.is_harbor(harbor):
		ship.voyage = 0
		ship.harbor = 0
		ship.task = Ship.Task.IDLE
	elif voyage != null and voyage.kind == Voyage.Kind.EXPLORE:
		ship.harbor = 0
		_explore_on(ship, voyage)
	elif ship.is_empty():
		ship.task = Ship.Task.LOAD
	else:
		ship.task = Ship.Task.UNLOAD


## Takte, die eine Last auf dem Steg braucht.
func gangway_ticks(from: int, anchor: int) -> int:
	return maxi(1, grid.distance(from, anchor)) * data.road_walk_ticks


func _load(ship: Ship, harbor: Building) -> void:
	if harbor == null:
		_land_moving(ship)
		ship.voyage = 0
		ship.task = Ship.Task.IDLE
		return
	var way: int = gangway_ticks(harbor.node, ship.node())
	for i: int in range(ship.moving.size() - 1, -1, -1):
		ship.moving[i].z += 1
		if ship.moving[i].z >= way:
			ship.cargo.append(Vector2i(ship.moving[i].x, ship.moving[i].y))
			ship.moving.remove_at(i)
	if ship.timer > 0:
		ship.timer -= 1
		return
	var goal: int = _loading_for(ship, harbor)
	if ship.cargo.size() + ship.moving.size() < data.ship_capacity:
		for i: int in harbor.packed.size():
			if harbor.packed[i].y == goal:
				ship.moving.append(Vector3i(harbor.packed[i].x, goal, 0))
				harbor.packed.remove_at(i)
				ship.timer = data.ship_load
				return
	if ship.moving.is_empty():
		_leave_harbor(ship, goal)


## Ziel der Ladung, die gerade an Bord geht; 0 = nichts zu laden.
static func _loading_for(ship: Ship, harbor: Building) -> int:
	if ship.voyage != 0:
		return -ship.voyage
	if not ship.cargo.is_empty():
		return ship.cargo[0].y
	if not ship.moving.is_empty():
		return ship.moving[0].y
	for unit: Vector2i in harbor.packed:
		if unit.y > 0:
			return unit.y
	return 0


func _leave_harbor(ship: Ship, goal: int) -> void:
	if ship.voyage != 0:
		var voyage: Voyage = voyages[ship.voyage]
		ship.harbor = 0
		_sail(ship, voyage.anchor)
		return
	var target: Building = houses.all.get(goal)
	if target == null:
		ship.task = Ship.Task.IDLE
		return
	ship.harbor = goal
	_sail(ship, routes.anchor_of(target.node))


func _unload(ship: Ship, harbor: Building) -> void:
	if harbor == null:
		_land_moving(ship)
		ship.task = Ship.Task.IDLE
		return
	for unit: Vector3i in _step_ashore(ship, harbor.node):
		economy.admit(harbor, unit.x)
		if unit.x >= 0:
			transport.delivered[ship.player][unit.x] += 1
			_forward(harbor, unit.x)
	if ship.timer > 0:
		return
	if not ship.cargo.is_empty():
		_put_on_gangway(ship, 0)
	elif ship.moving.is_empty():
		ship.harbor = 0
		ship.voyage = 0
		ship.task = Ship.Task.IDLE


## Werkzeug und Ausrüstung gehen vom Hafen gleich weiter zum Hauptquartier,
## wie jede andere Ware dieser Art, siehe Transport.
func _forward(harbor: Building, type: int) -> void:
	var main: Building = houses.main_storage(harbor.player)
	if main == harbor or not (data.wares[type].is_tool or houses.people_of(harbor.player).recruits.has(type)):
		return
	if network.ticks_between(houses.flag_of(harbor), houses.flag_of(main)) >= 0:
		harbor.stock[type] -= 1
		harbor.outbox.append(Vector2i(type, main.id))
		main.coming[type] += 1


func _put_on_gangway(ship: Ship, index: int) -> void:
	var unit: Vector2i = ship.cargo[index]
	ship.cargo.remove_at(index)
	ship.moving.append(Vector3i(unit.x, unit.y, 0))
	ship.timer = data.ship_load


## Bewegt alles auf dem Steg an Land und liefert, was angekommen ist.
func _step_ashore(ship: Ship, to: int) -> Array[Vector3i]:
	var arrived: Array[Vector3i] = []
	var way: int = gangway_ticks(to, ship.node())
	for i: int in range(ship.moving.size() - 1, -1, -1):
		ship.moving[i].z += 1
		if ship.moving[i].z >= way:
			arrived.append(ship.moving[i])
			ship.moving.remove_at(i)
	if ship.timer > 0:
		ship.timer -= 1
	return arrived


## Der Steg verschwindet: Was darauf war, bleibt an Bord.
static func _land_moving(ship: Ship) -> void:
	for unit: Vector3i in ship.moving:
		ship.cargo.append(Vector2i(unit.x, unit.y))
	ship.moving.clear()


#endregion
#region Expedition, Erkundung, Angriff


func _reach_goal(ship: Ship, voyage: Voyage) -> void:
	match voyage.kind:
		Voyage.Kind.SETTLE:
			if not is_landing_site(ship.player, voyage.goal):
				economy.tell_at(ship.player, voyage.goal, NO_SITE, true)
				_end(voyage)
				ship.task = Ship.Task.IDLE
				return
			var building: Building = economy.place(harbor_type(ship.player).id, voyage.goal, ship.player)
			# Expeditionen landen nur an ebenem Ufer.
			building.phase = Building.Phase.CONSTRUCTION
			territory.claim(building)
			economy.tell(building, "Die Expedition ist gelandet", false)
			ship.harbor = building.id
			ship.task = Ship.Task.SETTLE
		Voyage.Kind.EXPLORE:
			_explore_on(ship, voyage)
		Voyage.Kind.RAID:
			ship.task = Ship.Task.LAND


## Bringt den Baumeister und die Baustoffe an Land und wartet auf den Hafen.
func _help_settling(ship: Ship) -> void:
	var building: Building = houses.all.get(ship.harbor)
	if building == null:
		_land_moving(ship)
		_end(voyages[ship.voyage])
		ship.task = Ship.Task.IDLE
		return
	for unit: Vector3i in _step_ashore(ship, building.node):
		if unit.x >= 0:
			building.stock[unit.x] += 1
		else:
			building.crew = economy.employ(building, building.node, Settler.Job.BUILDER)
			economy.settlers[building.crew].task = Settler.Task.INSIDE
	if building.phase == Building.Phase.DONE:
		_end(voyages[ship.voyage])
		ship.harbor = building.id
		ship.task = Ship.Task.UNLOAD
		return
	if ship.timer > 0:
		return
	var builder_sent: bool = building.crew != 0
	for unit: Vector3i in ship.moving:
		builder_sent = builder_sent or unit.x == Ship.PERSON
	for i: int in ship.cargo.size():
		var kind: int = ship.cargo[i].x
		if (kind == Ship.PERSON and not builder_sent) or (kind >= 0 and _site_lacks(building, ship, kind)):
			_put_on_gangway(ship, i)
			return


func _site_lacks(building: Building, ship: Ship, type: int) -> bool:
	var expected: int = 0
	for unit: Vector3i in ship.moving:
		expected += 1 if unit.x == type else 0
	return houses.missing(building, type) > expected


## Nächstes Wasser, von dem aus viel Neues zu sehen ist; danach auch kleine Lücken.
func unknown_water(player: int, from: int) -> int:
	var explored: PackedByteArray = vision[player].explored
	var wide: int = routes.nearest(from, func(node: int) -> bool:
		if explored[node] == 1:
			return false
		var unknown: int = 0
		var around: PackedInt32Array = grid.ring(node, UNKNOWN_RING)
		for near: int in around:
			unknown += 1 - explored[near]
		return unknown * 3 >= around.size() * 2)
	return wide if wide != HexGrid.NONE else routes.nearest(from, func(node: int) -> bool: return explored[node] == 0)


## Wohin eine Erkundung als Nächstes fährt: zuerst ins Unbekannte, dann dorthin,
## wo zuletzt fremdes Land lag, danach an Küsten, die gerade niemand sieht.
## Dort kann inzwischen jemand gebaut haben.
func _next_sight(player: int, from: int, salt: int) -> int:
	var unknown: int = unknown_water(player, from)
	if unknown != HexGrid.NONE:
		return unknown
	var sight: Vision = vision[player]
	# Gestreut, sonst führe das Schiff immer zwischen denselben zwei Stellen.
	var start: int = SimRng.hash3(grid.count, player, salt) % grid.count
	for i: int in grid.count:
		var land: int = (start + i * PATROL_STRIDE) % grid.count
		if sight.known_owner[land] == WorldMap.NO_OWNER or sight.known_owner[land] == player or sight.sees(land):
			continue
		for near: int in grid.nodes_in_radius(land, PATROL_COAST):
			if routes.sea_at(near) == routes.sea_at(from) and near != from:
				return near
	for i: int in grid.count:
		var node: int = (start + i * PATROL_STRIDE) % grid.count
		if routes.sea_at(node) == routes.sea_at(from) and not sight.sees(node) and _is_coastal(node):
			return node
	return HexGrid.NONE


func _is_coastal(node: int) -> bool:
	for near: int in grid.nodes_in_radius(node, PATROL_COAST):
		if routes.sea_at(near) == 0:
			return true
	return false


func _explore_on(ship: Ship, voyage: Voyage) -> void:
	var next: int = _next_sight(ship.player, ship.node(), voyage.id * 100 + voyage.legs) if voyage.legs > 0 else HexGrid.NONE
	if next != HexGrid.NONE:
		voyage.legs -= 1
		_sail(ship, next)
		return
	_end(voyage)
	ship.task = Ship.Task.IDLE
	_bring_home(ship)
	economy.tell_at(ship.player, ship.node(), "Das Schiff hat seine Erkundung beendet", false)


## Setzt die Soldaten nacheinander ab; sie ziehen selbst zum Ziel.
func _land_soldiers(ship: Ship) -> void:
	var voyage: Voyage = voyages[ship.voyage]
	if ship.timer > 0:
		ship.timer -= 1
		return
	var target: Building = houses.all.get(voyage.goal)
	if ship.cargo.is_empty() or target == null or not target.holds_land or target.player == ship.player:
		ship.task = Ship.Task.AWAIT
		return
	var kind: int = ship.cargo.pop_front().x
	var rank: int = Ship.rank_of(kind)
	var soldier: Settler = Settler.soldier(ship.player, ship.node(), Vector2i(rank, data.ranks[rank].health))
	soldier.target = voyage.goal
	soldier.ship = ship.id
	soldier.flag = voyage.shore
	economy.register(soldier)
	soldier.walk(PackedInt32Array([ship.node(), voyage.shore]), Settler.Task.MARCH)
	ship.timer = data.leave_ticks


## Fährt heim, sobald niemand mehr an Land auf das Schiff angewiesen ist.
func _await_soldiers(ship: Ship) -> void:
	if (_tick + ship.id) % GATHER_INTERVAL != 0:
		return
	for settler: Settler in economy.settlers.values():
		if settler.ship == ship.id:
			return
	_end(voyages[ship.voyage])
	ship.task = Ship.Task.IDLE
	_bring_home(ship)


func _board(soldier: Settler) -> void:
	var ship: Ship = ships.get(soldier.ship)
	if ship == null:
		economy.send_home(soldier)
		return
	ship.cargo.append(Vector2i(Ship.SOLDIER - soldier.rank, 0))
	military.erase(soldier)


#endregion


func to_dict() -> Dictionary:
	return {
		"ships": ships.values().map(func(ship: Ship) -> Array: return ship.to_array()),
		"voyages": voyages.values().map(func(voyage: Voyage) -> Array: return voyage.to_array()),
		"next_ship_id": next_ship_id,
		"next_voyage_id": next_voyage_id,
	}


func restore(source: Dictionary) -> void:
	next_ship_id = source["next_ship_id"]
	next_voyage_id = source["next_voyage_id"]
	for entry: Array in source["ships"]:
		var ship: Ship = Ship.from_array(entry)
		ships[ship.id] = ship
	for entry: Array in source["voyages"]:
		var voyage: Voyage = Voyage.from_array(entry)
		voyages[voyage.id] = voyage
	_count()
