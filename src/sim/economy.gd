class_name Economy
extends RefCounted
## Baustellen, Betriebe, Lager und die Siedler, die dorthin unterwegs sind.
## Verteilt freie Siedler und bestellt Waren aus den Lagern.

const PLAN_INTERVAL: int = 10
## Pause, bevor ein Siedler ohne Heimweg erneut sucht.
const LOST_WAIT: int = 100
## Pause, bevor ein untätiger Betrieb erneut nachsieht.
const IDLE_WAIT: int = 40
## Ein Schlosser ohne Auftrag fragt seltener nach.
const NO_ORDER_WAIT: int = 120
## Ein Betrieb meldet höchstens alle fünf Minuten, dass er nichts findet.
const NOTICE_PAUSE: int = 6000
## So viele Arbeitsorte prüft ein Arbeiter je Versuch auf einen Fußweg.
const SPOT_ATTEMPTS: int = 4
## Aussäen steht hinter jeder Ernte zurück.
const SOW_RANK: int = 10000
const DEPOSIT_NAME: Dictionary[int, String] = {
	WorldMap.Deposit.COAL: "Kohle", WorldMap.Deposit.IRON: "Eisenerz",
	WorldMap.Deposit.GOLD: "Gold", WorldMap.Deposit.GRANITE: "Granit",
}


class Notice:
	extends RefCounted
	var player: int
	var node: int
	var text: String
	var is_error: bool


var houses: Houses
var transport: Transport
var network: RoadNetwork
var rules: RoadRules
var map: WorldMap
var grid: HexGrid
var data: GameData
var forest: Forest
var production: Production
var wildlife: Wildlife
var geology: Geology
var settlers: Dictionary[int, Settler] = {}
var next_settler_id: int = 1
var next_building_id: int = 1
## Meldungen des laufenden Takts für die Oberfläche.
var notices: Array[Notice] = []
## Werften, die in diesem Takt ein Schiff vollendet haben.
var launches: Array[Building] = []
## Soldaten am Ufer, die an Bord ihres Schiffs gehen.
var boarding: Array[Settler] = []

var _seed: int
var _tick: int = 0
var _seen_version: int = 0
## Gestrandete je Ziel: Von diesen Knoten führt in diesem Takt kein Weg dorthin.
var _cut_off: Dictionary[int, Dictionary] = {}


func _init(goods: Transport, trees: Forest, map_seed: int) -> void:
	transport = goods
	houses = transport.houses
	network = transport.network
	rules = transport.rules
	map = rules.map
	grid = map.grid
	data = rules.data
	forest = trees
	_seed = map_seed
	production = Production.new(transport)
	wildlife = Wildlife.new(rules, map_seed)
	geology = Geology.new(map, data)


func step(tick: int) -> void:
	_tick = tick
	_cut_off.clear()
	take_in_dismissed()
	if _seen_version != network.version:
		_seen_version = network.version
		for settler: Settler in settlers.values():
			if settler.task == Settler.Task.TRAVEL or settler.task == Settler.Task.HOME:
				settler.forget_trail()
	# Jeder Spieler plant in einem anderen Takt, damit keiner lange dauert.
	if tick % PLAN_INTERVAL < transport.created.size():
		var player: int = tick % PLAN_INTERVAL
		var stores: Array[Building] = houses.storages(player)
		if not stores.is_empty():
			_order_wares(player, stores)
			_recruit(player, stores)
	if tick % data.population_arrival == 0:
		_welcome_newcomers()
	for id: int in settlers.keys():
		_step_settler(settlers[id])
	wildlife.step(tick, settlers)
	geology.step(tick)


## Übernimmt Träger abgerissener Straßen. Muss vor dem Ende jedes Takts
## geschehen, sonst fehlten sie in einem Spielstand.
func take_in_dismissed() -> void:
	for settler: Settler in transport.dismissed:
		if houses.realms[settler.player] == Houses.Realm.ALIVE:
			register(settler)
	transport.dismissed.clear()


#region Gebäude


## Legt ein Gebäude auf einen geprüften Platz. Die Flagge entsteht mit.
func place(type: StringName, node: int, player: int) -> Building:
	var building: Building = Building.create(next_building_id, type, node, player, data.wares.size())
	next_building_id += 1
	houses.all[building.id] = building
	var size: int = data.buildings[type].size
	if size == BuildRules.BuildClass.MEDIUM or size == BuildRules.BuildClass.LARGE or size == BuildRules.BuildClass.HARBOR:
		building.phase = Building.Phase.LEVELING
	var entrance: int = houses.flag_of(building)
	if map.object_kind[entrance] != WorldMap.Obj.FLAG:
		transport.put_flag(entrance, player)
	map.set_object(node, WorldMap.Obj.BUILDING, 0, building.id)
	for part: int in rules.rules.footprint(node, size):
		map.set_object(part, WorldMap.Obj.BUILDING_PART, 0, building.id)
	return building


func place_headquarters(node: int, player: int) -> void:
	var building: Building = place(data.headquarters, node, player)
	building.phase = Building.Phase.DONE
	building.settlers = data.start_settlers
	building.soldiers.resize(data.ranks.size())
	building.soldiers[0] = data.start_soldiers
	houses.realms[player] = Houses.Realm.ALIVE
	building.animals = data.start_pack_animals
	building.stock = houses.people_of(player).start_wares.duplicate()
	for type: int in data.wares.size():
		transport.created[player][type] += building.stock[type]
	# Der Lagerarbeiter wohnt schon dort.
	building.settlers -= 1
	building.crew = employ(building, node, Settler.Job.PORTER)
	settlers[building.crew].task = Settler.Task.INSIDE
	transport.sites_changed()


## Gelagerte Waren gehen verloren, der Siedler geht nach Hause.
func remove(id: int) -> void:
	var building: Building = houses.all[id]
	if building.crew != 0:
		send_home(settlers[building.crew])
	for order: Vector2i in building.outbox:
		transport.stop_expecting(order.y, order.x)
		building.stock[order.x] += 1
	for type: int in data.wares.size():
		for i: int in building.stock[type]:
			transport.count_loss(building.player, type, building.node)
	for unit: Vector2i in building.packed:
		if unit.x >= 0:
			transport.count_loss(building.player, unit.x, building.node)
		else:
			admit(building, unit.x)
	houses.all.erase(id)
	# Wer hier wohnte, sucht sich ein anderes Lager.
	for i: int in building.settlers + building.animals:
		var job: int = Settler.Job.CARRIER if i < building.settlers else Settler.Job.PACK_ANIMAL
		var guest: Settler = Settler.create(building.player, job, building.node)
		guest.task = Settler.Task.HOME
		register(guest)
	var troops: Array[Vector2i] = building.garrison.duplicate()
	for rank: int in building.soldiers.size():
		for i: int in building.soldiers[rank]:
			troops.append(Vector2i(rank, data.ranks[rank].health))
	for state: Vector2i in troops:
		var soldier: Settler = Settler.soldier(building.player, building.node, state)
		soldier.task = Settler.Task.HOME
		register(soldier)
	map.clear_object(building.node)
	for part: int in rules.rules.footprint(building.node, houses.def_of(building).size):
		map.clear_object(part)
	transport.sites_changed()


#endregion
#region Planung


## Bestellt Fehlendes im nächsten Lager. Wer am schlechtesten versorgt ist,
## kommt zuerst; bei Gleichstand das ältere Gebäude.
func _order_wares(player: int, stores: Array[Building]) -> void:
	var unordered: Array[Array] = transport.unordered_wares(player)
	var wanted: Dictionary[int, Array] = {}
	for building: Building in houses.all.values():
		if building.player != player or not is_connected_to(building, stores):
			continue
		for type: int in houses.needed_types(building):
			if houses.missing(building, type) > 0:
				if not wanted.has(type):
					wanted[type] = []
				wanted[type].append(building)
	for type: int in wanted:
		var waiting: Array = wanted[type]
		while not waiting.is_empty():
			var building: Building = waiting[0]
			for other: Building in waiting:
				if houses.urgency(other, type) < houses.urgency(building, type):
					building = other
			if not _order_one(building, type, stores, unordered[type]) or houses.missing(building, type) == 0:
				waiting.erase(building)


func _order_one(building: Building, type: int, stores: Array[Building], unordered: Array) -> bool:
	# Eine andere Zutat derselben Art kann den Bedarf schon gedeckt haben.
	if houses.missing(building, type) == 0:
		return false
	var store: Building = nearest(stores, houses.flag_of(building),
		func(candidate: Building) -> bool: return candidate.stock[type] > 0)
	if store == null:
		return transport.divert(unordered, building)
	store.stock[type] -= 1
	store.outbox.append(Vector2i(type, building.id))
	building.coming[type] += 1
	return true


## Teilt freie Siedler ein. Sie brauchen eine Straße zum Arbeitsplatz.
func _recruit(player: int, stores: Array[Building]) -> void:
	for segment: RoadSegment in network.segments.values():
		if segment.player != player:
			continue
		if segment.recruit == 0 and not transport.has_settler(segment):
			segment.recruit = _hire_for_road(segment, Settler.Job.CARRIER, stores)
		if segment.wants_animal and segment.animal_recruit == 0:
			segment.animal_recruit = _hire_for_road(segment, Settler.Job.PACK_ANIMAL, stores)
	for building: Building in houses.all.values():
		if building.player != player or building.crew != 0:
			continue
		var job: int = needed_job(building)
		if job < 0:
			continue
		var tool: int = houses.def_of(building).work.tool if job == Settler.Job.WORKER else Settler.NOTHING
		var store: Building = nearest(stores, houses.flag_of(building),
			func(candidate: Building) -> bool: return candidate.settlers > 0 and (tool < 0 or candidate.stock[tool] > 0))
		if store != null:
			store.settlers -= 1
			building.crew = employ(building, store.node, job)
			_hand_tool(store, settlers[building.crew], tool)
		elif tool >= 0 and _tick >= building.quiet_until and houses.stored(player, tool) == 0 and is_connected_to(building, stores):
			building.quiet_until = _tick + NOTICE_PAUSE
			tell(building, "%s: Es fehlt ein Werkzeug (%s)" % [houses.def_of(building).name, data.wares[tool].name], true)


static func _hand_tool(store: Building, settler: Settler, tool: int) -> void:
	if tool >= 0:
		store.stock[tool] -= 1
		settler.tool = tool


## Schickt einen Geologen zu einer Flagge. Liefert einen Hinderungsgrund oder "".
func send_geologist(flag: int, player: int) -> String:
	var hammer: int = data.ware_index(&"hammer")
	if not grid.nodes_in_radius(flag, data.geologist_radius).has(_next_sample(flag, flag, player)):
		return "In der Nähe gibt es keinen unerforschten Berg"
	var store: Building = nearest(houses.storages(player), flag,
		func(candidate: Building) -> bool: return candidate.settlers > 0 and candidate.stock[hammer] > 0)
	if store == null:
		return "Der Geologe braucht einen freien Siedler, einen Hammer und eine Straße zur Flagge"
	store.settlers -= 1
	var settler: Settler = Settler.create(player, Settler.Job.GEOLOGIST, store.node)
	settler.flag = flag
	settler.samples = data.geologist_samples
	_hand_tool(store, settler, hammer)
	register(settler)
	return ""


func is_connected_to(building: Building, stores: Array[Building]) -> bool:
	for store: Building in stores:
		if network.ticks_between(houses.flag_of(store), houses.flag_of(building)) >= 0:
			return true
	return false


func needed_job(building: Building) -> int:
	match building.phase:
		Building.Phase.LEVELING:
			return Settler.Job.LEVELER
		Building.Phase.CONSTRUCTION:
			return Settler.Job.BUILDER
	var def: GameData.BuildingDef = houses.def_of(building)
	if def.storage:
		return Settler.Job.PORTER
	return Settler.Job.WORKER if def.work != null else -1


func _hire_for_road(segment: RoadSegment, job: int, stores: Array[Building]) -> int:
	var has_one: Callable = func(candidate: Building) -> bool:
		return (candidate.animals if job == Settler.Job.PACK_ANIMAL else candidate.settlers) > 0
	var store: Building = nearest(stores, segment.first(), has_one)
	if store == null:
		return 0
	if job == Settler.Job.PACK_ANIMAL:
		store.animals -= 1
	else:
		store.settlers -= 1
	var settler: Settler = Settler.create(segment.player, job, store.node)
	settler.segment = segment.id
	return register(settler)


func employ(building: Building, from_node: int, job: int) -> int:
	var settler: Settler = Settler.create(building.player, job, from_node)
	settler.house = building.id
	return register(settler)


func register(settler: Settler) -> int:
	settler.id = next_settler_id
	next_settler_id += 1
	settlers[settler.id] = settler
	return settler.id


## Nächstes über Straßen erreichbares Lager, das die Bedingung erfüllt.
func nearest(stores: Array[Building], flag: int, accepts: Callable) -> Building:
	var best: Building = null
	var best_ticks: int = 0
	for building: Building in stores:
		var ticks: int = network.ticks_between(houses.flag_of(building), flag)
		if ticks >= 0 and (best == null or ticks < best_ticks) and accepts.call(building):
			best = building
			best_ticks = ticks
	return best


## Ist fast niemand mehr frei, ziehen neue Siedler zu.
func _welcome_newcomers() -> void:
	for player: int in houses.realms.size():
		var building: Building = houses.main_storage(player)
		if building != null and building.settlers < data.population_min_free:
			building.settlers += 1


#endregion
#region Wege


## Weg über Straßen bis zur Flagge, beginnend am Standort; leer = keiner.
func _road_route(from: int, target: int) -> PackedInt32Array:
	var route: PackedInt32Array = PackedInt32Array([from])
	var here: int = from
	match map.object_kind[from]:
		WorldMap.Obj.BUILDING:
			here = grid.neighbor(from, HexGrid.Dir.SE)
			route.append(here)
		WorldMap.Obj.ROAD:
			var segment: RoadSegment = network.segments[map.object_ref[from]]
			var index: int = segment.path.find(from)
			var ahead: PackedInt32Array = segment.path.slice(index)
			var back: PackedInt32Array = segment.path.slice(0, index + 1)
			back.reverse()
			var ticks_ahead: int = network.ticks_between(segment.last(), target)
			var ticks_back: int = network.ticks_between(segment.first(), target)
			if ticks_ahead < 0:
				return PackedInt32Array()
			route = ahead if ticks_ahead + rules.path_ticks(ahead) < ticks_back + rules.path_ticks(back) else back
			here = route[route.size() - 1]
		WorldMap.Obj.FLAG:
			pass
		_:
			return PackedInt32Array()
	if network.ticks_between(here, target) < 0:
		return PackedInt32Array()
	while here != target:
		var next: RoadSegment = network.segments[network.next_segment(here, target)]
		var part: PackedInt32Array = next.path.duplicate()
		if here != next.first():
			part.reverse()
		route.append_array(part.slice(1))
		here = next.other_end(here)
	return route


func route_to_house(from: int, building: Building) -> PackedInt32Array:
	var route: PackedInt32Array = _road_route(from, houses.flag_of(building))
	if not route.is_empty():
		route.append(building.node)
	return route


func _route_to_segment(from: int, segment: RoadSegment) -> PackedInt32Array:
	var index: int = segment.path.find(from)
	var route: PackedInt32Array = PackedInt32Array()
	if index < 0:
		var other: PackedInt32Array = _road_route(from, segment.last())
		route = _road_route(from, segment.first())
		if route.is_empty():
			return route
		index = 0
		if rules.path_ticks(other) < rules.path_ticks(route):
			route = other
			index = segment.path.size() - 1
	else:
		route.append(from)
	while index != segment.middle():
		index += signi(segment.middle() - index)
		# Führt der Weg ohnehin über diesen Abschnitt, bleibt er in der Mitte stehen.
		route.append(segment.path[index])
	var passes: int = route.find(segment.path[segment.middle()])
	return route.slice(0, passes + 1)


## Ins nächste Lager, notfalls querfeldein.
func _route_home(settler: Settler) -> PackedInt32Array:
	var best: PackedInt32Array = PackedInt32Array()
	var nearest: Building = null
	for building: Building in houses.all.values():
		if building.player != settler.player or not houses.is_storage(building):
			continue
		if building.node == settler.node():
			return PackedInt32Array([building.node])
		if nearest == null or grid.distance(building.node, settler.node()) < grid.distance(nearest.node, settler.node()):
			nearest = building
		var route: PackedInt32Array = route_to_house(settler.node(), building)
		if not route.is_empty() and (best.is_empty() or rules.path_ticks(route) < rules.path_ticks(best)):
			best = route
	if best.is_empty() and nearest != null:
		var goal: int = houses.flag_of(nearest)
		# Auf einer fremden Insel sitzen oft viele; eine Suche genügt für alle.
		if _cut_off.has(goal) and _cut_off[goal].has(settler.node()):
			return best
		best = rules.find_walk(settler.node(), goal)
		if not best.is_empty():
			best.append(nearest.node)
		elif not rules.dead_end.is_empty():
			var area: Dictionary = _cut_off.get_or_add(goal, {})
			area.merge(rules.dead_end)
	return best


#endregion
#region Siedler


func _step_settler(settler: Settler) -> void:
	if settler.is_walking():
		settler.progress += 1
		if settler.progress < rules.step_ticks(settler.trail[settler.at], settler.trail[settler.at + 1]):
			return
		settler.at += 1
		settler.progress = 0
		if settler.is_walking():
			return
	if settler.job == Settler.Job.SOLDIER and settler.task != Settler.Task.HOME:
		return # Darum kümmert sich Military.
	match settler.task:
		Settler.Task.TRAVEL:
			_travel(settler)
		Settler.Task.HOME:
			_go_home(settler)
		Settler.Task.INSIDE:
			_work_inside(settler, houses.all[settler.house])
		Settler.Task.OUT:
			settler.task = Settler.Task.WORK
			if settler.job == Settler.Job.GEOLOGIST:
				settler.timer = data.geologist_work
				return
			settler.timer = data.level_ticks if settler.job == Settler.Job.LEVELER \
				else houses.def_of(houses.all[settler.house]).work.work_ticks
		Settler.Task.WORK when settler.job == Settler.Job.GEOLOGIST:
			_take_sample(settler)
		Settler.Task.WORK:
			_work_outside(settler, houses.all[settler.house])
		Settler.Task.BACK:
			_at_own_flag(settler, houses.all[settler.house])
		Settler.Task.ENTER:
			_come_in(settler, houses.all[settler.house])


func _travel(settler: Settler) -> void:
	var route: PackedInt32Array = PackedInt32Array()
	if settler.house != 0:
		var building: Building = houses.all[settler.house]
		if settler.node() == building.node:
			settler.task = Settler.Task.INSIDE
			settler.timer = 0
			return
		route = route_to_house(settler.node(), building)
		if route.is_empty():
			building.crew = 0
	elif settler.target != 0:
		# Reisende zum Hafen
		var harbor: Building = houses.all.get(settler.target)
		if harbor != null and settler.node() == harbor.node:
			check_in(settler, harbor)
			return
		if harbor != null:
			route = route_to_house(settler.node(), harbor)
	elif settler.job == Settler.Job.GEOLOGIST:
		if settler.node() == settler.flag:
			_walk_to_sample(settler)
			return
		if network.flags.has(settler.flag):
			route = _road_route(settler.node(), settler.flag)
	else:
		var segment: RoadSegment = network.segments.get(settler.segment)
		if segment != null:
			if settler.node() == segment.path[segment.middle()]:
				transport.start_carrier(segment, settler)
				settlers.erase(settler.id)
				return
			route = _route_to_segment(settler.node(), segment)
			if route.is_empty() and settler.job == Settler.Job.PACK_ANIMAL:
				segment.animal_recruit = 0
			elif route.is_empty():
				segment.recruit = 0
	if route.is_empty():
		send_home(settler)
	else:
		settler.walk(route, Settler.Task.TRAVEL)


func _go_home(settler: Settler) -> void:
	if settler.timer > 0:
		settler.timer -= 1
		return
	if map.object_kind[settler.node()] == WorldMap.Obj.BUILDING:
		var building: Building = houses.all[map.object_ref[settler.node()]]
		if building.player == settler.player and houses.is_storage(building):
			check_in(settler, building)
			return
	var route: PackedInt32Array = _route_home(settler)
	if route.is_empty():
		settler.timer = LOST_WAIT
	else:
		settler.walk(route, Settler.Task.HOME)


## Der Siedler ist im Lager und zählt nun zu dessen Bewohnern.
func check_in(settler: Settler, building: Building) -> void:
	if settler.job == Settler.Job.PACK_ANIMAL:
		admit(building, Ship.ANIMAL)
	elif settler.job == Settler.Job.SOLDIER:
		admit(building, Ship.SOLDIER - settler.rank)
	else:
		admit(building, Ship.PERSON)
		if settler.tool != Settler.NOTHING:
			building.stock[settler.tool] += 1
	settlers.erase(settler.id)


## Nimmt eine Ware oder einen Ankömmling ins Lager auf; Arten siehe Ship.
func admit(building: Building, kind: int) -> void:
	if kind >= 0:
		building.stock[kind] += 1
	elif kind == Ship.ANIMAL:
		building.animals += 1
	elif kind == Ship.PERSON:
		building.settlers += 1
	else:
		building.soldiers.resize(data.ranks.size())
		building.soldiers[Ship.rank_of(kind)] += 1


## Entlässt einen Siedler. Was er in der Hand hat, geht verloren.
func send_home(settler: Settler) -> void:
	if settler.load != Settler.NOTHING:
		transport.stop_expecting(settler.load_house, settler.load)
		transport.count_loss(settler.player, settler.load, settler.node())
		settler.load = Settler.NOTHING
		settler.load_house = 0
	settler.house = 0
	settler.segment = 0
	settler.prey = 0
	settler.target = 0
	settler.origin = 0
	settler.foe = 0
	settler.ship = 0
	settler.timer = 0
	settler.task = Settler.Task.HOME
	settler.forget_trail()


func _work_inside(settler: Settler, building: Building) -> void:
	if building.phase == Building.Phase.LEVELING:
		settler.spot = grid.neighbor(building.node, HexGrid.Dir.E)
		settler.walk(PackedInt32Array([building.node, settler.spot]), Settler.Task.OUT)
		return
	var own: Ware = transport.ware_waiting_for(building)
	if building.phase == Building.Phase.CONSTRUCTION:
		if settler.timer > 0 or not _take_material(settler, building):
			if settler.timer > 0:
				_build(settler, building)
			elif own != null:
				_step_out(settler, building)
		return
	var def: GameData.BuildingDef = houses.def_of(building)
	if def.storage:
		if own != null or _next_order(settler, building):
			_step_out(settler, building)
		return
	if settler.timer > 0:
		settler.timer -= 1
		if settler.timer == 0 and building.product != Building.NOTHING:
			_finish_product(settler, building)
		return
	if own != null:
		_step_out(settler, building)
	elif not def.work.is_indoor():
		if not def.work.outputs.is_empty() and production.is_enough(building.player, def.work.outputs[0]):
			settler.timer = IDLE_WAIT
		else:
			_look_for_spot(settler, building, def.work)
	elif production.start(building):
		building.exhausted = false
		settler.timer = def.work.work_ticks
	else:
		var obstacle: int = production.obstacle(building)
		settler.timer = NO_ORDER_WAIT if obstacle == Production.Obstacle.NO_ORDER else IDLE_WAIT
		if obstacle == Production.Obstacle.NO_DEPOSIT:
			_tell_exhausted(building, "%s: Das Vorkommen ist erschöpft" % def.name)


func _finish_product(settler: Settler, building: Building) -> void:
	var type: int = building.product
	building.product = Building.NOTHING
	if type == Building.SHIP:
		map.touch(building.node)
		if building.cycles >= houses.def_of(building).work.ship_parts:
			building.cycles = 0
			launches.append(building)
		return
	if type == Building.ANIMAL:
		var animal: Settler = Settler.create(building.player, Settler.Job.PACK_ANIMAL, building.node)
		animal.task = Settler.Task.HOME
		register(animal)
		return
	_produce(settler, type)
	_step_out(settler, building)


func _step_out(settler: Settler, building: Building) -> void:
	settler.walk(PackedInt32Array([building.node, houses.flag_of(building)]), Settler.Task.BACK)


func _produce(settler: Settler, type: int) -> void:
	settler.load = type
	settler.load_house = 0
	transport.created[settler.player][type] += 1


## Der Bauarbeiter verbaut eine Ware nach der anderen.
func _take_material(settler: Settler, building: Building) -> bool:
	for type: int in data.wares.size():
		if building.stock[type] > 0:
			building.stock[type] -= 1
			building.built_in[type] += 1
			transport.used[building.player][type] += 1
			settler.timer = data.build_ticks
			return true
	return false


func _build(settler: Settler, building: Building) -> void:
	settler.timer -= 1
	if settler.timer > 0:
		return
	building.steps_done += 1
	map.touch(building.node)
	if building.steps_done < houses.total_steps(building):
		return
	building.phase = Building.Phase.DONE
	building.crew = 0
	send_home(settler)
	if houses.is_storage(building):
		transport.sites_changed()
	tell(building, "%s ist fertig" % houses.def_of(building).name, false)


## Nimmt den nächsten Auftrag des Lagers in die Hand.
func _next_order(settler: Settler, building: Building) -> bool:
	var flag: RoadFlag = network.flags[houses.flag_of(building)]
	# Plätze freilassen, damit durchlaufende Waren nicht ausgesperrt werden.
	if building.outbox.is_empty() or flag.wares.size() >= data.source_max_waiting:
		return false
	var order: Vector2i = building.outbox.pop_front()
	if not _can_send(building, order.y):
		transport.stop_expecting(order.y, order.x)
		building.stock[order.x] += 1
		return false
	settler.load = order.x
	settler.load_house = order.y
	return true


func _can_send(from: Building, to_house: int) -> bool:
	return houses.all.has(to_house) and network.ticks_between(houses.flag_of(from), houses.flag_of(houses.all[to_house])) >= 0


## An der eigenen Flagge: ablegen und mitnehmen, was dort für das Haus liegt.
func _at_own_flag(settler: Settler, building: Building) -> void:
	var flag: RoadFlag = network.flags[houses.flag_of(building)]
	if settler.load_house != 0 and not _can_send(building, settler.load_house):
		# Der Empfänger ist weg: Die Ware kommt zurück ins Lager.
		transport.stop_expecting(settler.load_house, settler.load)
		settler.load_house = building.id
		building.coming[settler.load] += 1
	elif settler.load != Settler.NOTHING:
		var own: Ware = transport.ware_waiting_for(building)
		# Ein zugesagter Platz ist erst frei, wenn die Ware abgeholt ist.
		if own == null and (not transport.has_room(flag) or flag.wares.size() >= data.flag_capacity):
			return
		var type: int = settler.load
		var receiver: int = settler.load_house
		_take_own(settler, building, own)
		transport.place_ware(type, flag, receiver, _tick)
	else:
		_take_own(settler, building, transport.ware_waiting_for(building))
	settler.walk(PackedInt32Array([flag.node, building.node]), Settler.Task.ENTER)


func _take_own(settler: Settler, building: Building, own: Ware) -> void:
	settler.load = Settler.NOTHING
	settler.load_house = 0
	if own != null:
		settler.load = own.type
		settler.load_house = building.id
		transport.pick_up_own(own)


func _come_in(settler: Settler, building: Building) -> void:
	if settler.load != Settler.NOTHING:
		transport.receive(building, settler.load)
		settler.load = Settler.NOTHING
		settler.load_house = 0
	settler.task = Settler.Task.INSIDE
	var work: GameData.WorkDef = houses.def_of(building).work
	settler.timer = work.rest_ticks if work != null and building.phase == Building.Phase.DONE else 0


#endregion
#region Arbeit im Gelände


func _look_for_spot(settler: Settler, building: Building, work: GameData.WorkDef) -> void:
	if work.action == "hunt":
		if _stalk(settler, building, work):
			return
	else:
		var ranked: Array[int] = _rank_spots(building, work)
		if not ranked.is_empty() and _walk_to_spot(settler, building, ranked[0] & IntHeap.NODE_MASK, work.action == "fish"):
			return
		# Das beste Ziel ist unerreichbar, etwa am anderen Ufer: das beste erreichbare nehmen.
		if ranked.size() > 1:
			var area: Dictionary[int, bool] = rules.walkable_area(houses.flag_of(building), work.radius + 2)
			for entry: int in ranked:
				if area.has(entry & IntHeap.NODE_MASK) and _walk_to_spot(settler, building, entry & IntHeap.NODE_MASK, work.action == "fish"):
					return
	settler.timer = work.rest_ticks
	# Ein Bauer wartet zwischen Saat und Ernte, ein Jäger auf neues Wild.
	if work.action == "farm" and _has_field(building, work.radius) or work.action == "hunt":
		building.exhausted = false
	else:
		_tell_exhausted(building, "%s findet nichts mehr zu tun" % houses.def_of(building).name)


func _has_field(building: Building, radius: int) -> bool:
	for node: int in grid.nodes_in_radius(building.node, radius):
		if map.object_kind[node] == WorldMap.Obj.FIELD:
			return true
	return false


func _tell_exhausted(building: Building, text: String) -> void:
	building.exhausted = true
	if _tick >= building.quiet_until:
		building.quiet_until = _tick + NOTICE_PAUSE
		tell(building, text, true)


func _rank_spots(building: Building, work: GameData.WorkDef) -> Array[int]:
	var ranked: Array[int] = []
	var fields: int = 0
	for node: int in grid.nodes_in_radius(building.node, work.radius):
		if map.object_kind[node] == WorldMap.Obj.FIELD:
			fields += 1
		if not _is_spot(node, building.player, work.action):
			continue
		var luck: int = SimRng.hash3(_seed + building.id, node, _tick)
		# Gepflanzt wird verstreut, geerntet möglichst nah, reife Felder vor neuer Saat.
		var rank: int = luck % 4096 if work.action == "plant" else grid.distance(building.node, node) * 8 + luck % 16
		if work.action == "farm" and map.object_kind[node] == WorldMap.Obj.NONE:
			rank += SOW_RANK
		ranked.append(rank << IntHeap.NODE_BITS | node)
	ranked.sort()
	if fields >= work.fields:
		return ranked.filter(func(entry: int) -> bool: return entry >> IntHeap.NODE_BITS < SOW_RANK)
	return ranked


## onto: Der Arbeitsort wird betreten, sonst bleibt er davor stehen.
func _walk_to_spot(settler: Settler, building: Building, node: int, onto: bool) -> bool:
	var path: PackedInt32Array = rules.find_walk(houses.flag_of(building), node, houses.def_of(building).work.radius)
	if path.size() < 2:
		return false
	building.exhausted = false
	settler.spot = node
	var route: PackedInt32Array = PackedInt32Array([building.node])
	route.append_array(path if onto else path.slice(0, path.size() - 1))
	settler.walk(route, Settler.Task.OUT)
	return true


func _stalk(settler: Settler, building: Building, work: GameData.WorkDef) -> bool:
	var animal: Wildlife.Animal = wildlife.nearest(building.node, work.radius)
	if animal == null or not _walk_to_spot(settler, building, animal.next, false):
		return false
	animal.hunter = settler.id
	settler.prey = animal.id
	return true


func _is_spot(node: int, player: int, action: String) -> bool:
	match action:
		"fell":
			return map.object_kind[node] == WorldMap.Obj.TREE and map.tree_stage(node) == data.tree_stages - 1
		"quarry":
			return map.object_kind[node] == WorldMap.Obj.ROCK
		"fish":
			return map.object_kind[node] == WorldMap.Obj.NONE and _best_shoal(node) != HexGrid.NONE
		"farm":
			if map.object_kind[node] == WorldMap.Obj.FIELD:
				return map.object_data[node] == Forest.RIPE and map.owner[node] == player
	if map.object_kind[node] != WorldMap.Obj.NONE or map.owner[node] != player or grid.is_edge(node):
		return false
	for triangle: int in grid.triangles_around(node):
		if map.terrain[triangle] != WorldMap.Terrain.MEADOW and map.terrain[triangle] != WorldMap.Terrain.FOREST:
			return false
	# Eingänge und Flaggen nicht zuwachsen lassen.
	for dir: int in HexGrid.DIR_COUNT:
		if map.object_kind[grid.neighbor(node, dir)] in [WorldMap.Obj.FLAG, WorldMap.Obj.BUILDING, WorldMap.Obj.BUILDING_PART]:
			return false
	return true


## Fischreichster Nachbar oder NONE.
func _best_shoal(node: int) -> int:
	var best: int = HexGrid.NONE
	for dir: int in HexGrid.DIR_COUNT:
		var near: int = grid.neighbor(node, dir)
		if near != HexGrid.NONE and map.deposit_kind(near) == WorldMap.Deposit.FISH and map.deposit_amount(near) > 0 \
				and (best == HexGrid.NONE or map.deposit_amount(near) > map.deposit_amount(best)):
			best = near
	return best


func _work_outside(settler: Settler, building: Building) -> void:
	if settler.job == Settler.Job.LEVELER:
		_level(settler, building)
		return
	settler.timer -= 1
	if settler.timer > 0:
		return
	var work: GameData.WorkDef = houses.def_of(building).work
	if work.action == "hunt":
		if wildlife.animals.has(settler.prey):
			wildlife.animals.erase(settler.prey)
			_produce(settler, work.outputs[0])
		settler.prey = 0
	elif _is_spot(settler.spot, building.player, work.action):
		# Sonst war ein anderer schneller; dann geht er leer zurück.
		_do_work_at(settler, work)
	var back: PackedInt32Array = settler.trail.slice(1)
	back.reverse()
	settler.walk(back, Settler.Task.BACK)


func _do_work_at(settler: Settler, work: GameData.WorkDef) -> void:
	match work.action:
		"fell":
			map.clear_object(settler.spot)
		"quarry":
			if map.rock_amount(settler.spot) == 1:
				map.clear_object(settler.spot)
			else:
				map.set_object(settler.spot, WorldMap.Obj.ROCK, map.object_data[settler.spot] - 1)
		"fish":
			var shoal: int = _best_shoal(settler.spot)
			map.set_deposit(shoal, WorldMap.Deposit.FISH, map.deposit_amount(shoal) - 1)
		"farm":
			if map.object_kind[settler.spot] == WorldMap.Obj.NONE:
				forest.sow(settler.spot, _tick)
				return
			map.clear_object(settler.spot)
		"plant":
			forest.plant(settler.spot, _tick)
			return
	_produce(settler, work.outputs[0])


#endregion
#region Geologe


## Zufällige noch nicht untersuchte Stelle, die zu Fuß erreichbar ist.
func _next_sample(from: int, flag: int, player: int) -> int:
	var open: PackedInt32Array = PackedInt32Array()
	for node: int in grid.nodes_in_radius(flag, data.geologist_radius):
		if geology.is_open(node, player):
			open.append(node)
	for i: int in mini(open.size(), SPOT_ATTEMPTS):
		var node: int = open[SimRng.hash3(_seed + from, _tick, i) % open.size()]
		if not rules.find_walk(from, node, data.geologist_radius * 2).is_empty():
			return node
	return HexGrid.NONE


func _walk_to_sample(settler: Settler) -> void:
	var spot: int = _next_sample(settler.node(), settler.flag, settler.player) if settler.samples > 0 else HexGrid.NONE
	if spot == HexGrid.NONE:
		send_home(settler)
		return
	settler.samples -= 1
	settler.spot = spot
	settler.walk(rules.find_walk(settler.node(), spot, data.geologist_radius * 2), Settler.Task.OUT)


func _take_sample(settler: Settler) -> void:
	settler.timer -= 1
	if settler.timer > 0:
		return
	var known: bool = false
	var found: Geology.Sign = geology.examine(settler.spot, settler.player, _tick)
	for sign: Geology.Sign in geology.signs.values():
		known = known or (sign != found and sign.player == settler.player and sign.kind == found.kind
			and grid.distance(sign.node, found.node) <= data.geologist_radius * 2)
	if found.level > 0 and not known:
		tell_at(settler.player, settler.spot, "Der Geologe hat %s gefunden" % DEPOSIT_NAME[found.kind], false)
	_walk_to_sample(settler)


#endregion
#region Planieren


## Gleicht die sechs Nachbarn Stufe für Stufe an den Bauplatz an.
func _level(settler: Settler, building: Building) -> void:
	var difference: int = map.heights[building.node] - map.heights[settler.spot]
	if difference != 0 and _may_shift(settler.spot, signi(difference), building):
		settler.timer -= 1
		if settler.timer <= 0:
			map.set_height(settler.spot, map.heights[settler.spot] + signi(difference))
			settler.timer = data.level_ticks
		return
	for dir: int in HexGrid.DIR_COUNT - 1:
		if grid.neighbor(building.node, dir) == settler.spot:
			var from: int = settler.spot
			settler.spot = grid.neighbor(building.node, dir + 1)
			settler.walk(PackedInt32Array([from, settler.spot]), Settler.Task.OUT)
			return
	building.phase = Building.Phase.CONSTRUCTION
	building.crew = 0
	map.touch(building.node)
	send_home(settler)
	settler.walk(PackedInt32Array([settler.spot, building.node, houses.flag_of(building)]), Settler.Task.HOME)


## Fremde Gebäude bleiben unberührt, und kein Hang wird zu steil für Straßen.
func _may_shift(node: int, by: int, building: Building) -> bool:
	if map.object_kind[node] in [WorldMap.Obj.BUILDING, WorldMap.Obj.BUILDING_PART] and map.object_ref[node] != building.id:
		return false
	for dir: int in HexGrid.DIR_COUNT:
		var near: int = grid.neighbor(node, dir)
		if near != HexGrid.NONE and absi(map.heights[near] - map.heights[node] - by) > data.road_max_step:
			return false
	return true


#endregion


func tell(building: Building, text: String, is_error: bool) -> void:
	tell_at(building.player, building.node, text, is_error)


func tell_at(player: int, node: int, text: String, is_error: bool) -> void:
	var notice: Notice = Notice.new()
	notice.player = player
	notice.node = node
	notice.text = text
	notice.is_error = is_error
	notices.append(notice)


func to_dict() -> Dictionary:
	var settler_list: Array[Array] = []
	for settler: Settler in settlers.values():
		settler_list.append(settler.to_array())
	return {"wildlife": wildlife.to_dict(), "signs": geology.to_array(), "settlers": settler_list, "next_settler_id": next_settler_id, "next_building_id": next_building_id}


func restore(source: Dictionary) -> void:
	wildlife.restore(source["wildlife"])
	geology.restore(source["signs"])
	next_settler_id = source["next_settler_id"]
	next_building_id = source["next_building_id"]
	for entry: Array in source["settlers"]:
		var settler: Settler = Settler.from_array(entry)
		settlers[settler.id] = settler
		if houses.all.has(settler.load_house):
			houses.all[settler.load_house].coming[settler.load] += 1
