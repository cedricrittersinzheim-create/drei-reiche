class_name Transport
extends RefCounted
## Bewegt einzelne Waren von Flagge zu Flagge.
##
## Staus lösen sich immer auf: Ein Träger holt eine Ware nur, wenn am anderen
## Ende ein Platz für sie freigehalten ist. Es gilt stets
##     liegend - zugesagt + unterwegs <= Kapazität.
## Warten alle Flaggen eines Kreises aufeinander, holen die Träger dieses
## Kreises gleichzeitig je eine Ware (_resolve_jam). Jede Bewegung bringt eine
## Ware auf ihrer kürzesten Route voran.

## Freie Träger sehen nur in jedem fünften Takt nach neuen Waren.
const LOOK_INTERVAL: int = 5
const LOSS_CHECK_INTERVAL: int = 20

var network: RoadNetwork
var rules: RoadRules
var map: WorldMap
var data: GameData
var houses: Houses
var wares: Dictionary[int, Ware] = {}
var carriers: Dictionary[int, Carrier] = {}
var next_ware_id: int = 1
var next_carrier_id: int = 1
## Je Spieler: Warenart -> Rang; Rang 0 wird zuerst getragen.
var ranks: Array[PackedInt32Array] = []
## Je Spieler: Warenart -> Anzahl. delivered zählt jede Ankunft, used nur,
## was verbraucht ist. Stets gilt: created = used + lost + noch vorhanden.
var created: Array[PackedInt32Array] = []
var delivered: Array[PackedInt32Array] = []
var used: Array[PackedInt32Array] = []
var lost: Array[PackedInt32Array] = []
## Träger abgerissener Straßen; die Wirtschaft schickt sie im selben Takt heim.
var dismissed: Array[Settler] = []
## Verluste seit der letzten Meldung: Knoten je Ware. Wird je Takt abgeholt.
var fresh_losses: Array[Vector2i] = []

## Empfänger: Flagge -> Spieler. Ergibt sich aus den Flaggen.
var _sinks: Dictionary[int, int] = {}
## Flaggen mit Quelle, aufsteigend, damit die Reihenfolge nach dem Laden gleich ist.
var _sources: PackedInt32Array = PackedInt32Array()
## Netz oder Empfänger haben sich in diesem Takt geändert.
var _routes_changed: bool = false


func _init(road_rules: RoadRules, players: int) -> void:
	rules = road_rules
	map = rules.map
	data = rules.data
	houses = Houses.new(data, map.grid)
	network = RoadNetwork.new(rules)
	var peoples: Array[StringName] = []
	for player: int in players:
		var order: PackedInt32Array = PackedInt32Array()
		for type: int in data.wares.size():
			order.append(type)
		ranks.append(order)
		houses.settings.append(PlayerSettings.new(data))
		houses.realms.append(Houses.Realm.NONE)
		peoples.append(data.peoples[0].id)
		created.append(_zeros())
		delivered.append(_zeros())
		used.append(_zeros())
		lost.append(_zeros())
	houses.set_peoples(peoples)


func _zeros() -> PackedInt32Array:
	var result: PackedInt32Array = PackedInt32Array()
	result.resize(data.wares.size())
	return result


func step(tick: int) -> void:
	if not map.dirty_heights.is_empty():
		network.ground_changed(map.dirty_heights.keys())
		map.dirty_heights.clear()
	if _routes_changed:
		_routes_changed = false
		_retarget_all(tick)
	_run_sources(tick)
	for id: int in network.segments:
		var segment: RoadSegment = network.segments[id]
		for carrier_id: int in segment.carriers:
			_step_carrier(segment, carriers[carrier_id], tick)
		if not segment.carriers.is_empty() and not carriers[segment.carriers[0]].is_free():
			segment.busy += 1
	if tick % data.load_window == 0:
		_send_pack_animals()
	if tick % LOSS_CHECK_INTERVAL == 0:
		_drop_stranded(tick)


#region Bauen und Abreißen


## Setzt eine geprüfte Flagge; auf einer Straße teilt sie den Abschnitt.
func put_flag(node: int, player: int) -> void:
	var segment_id: int = map.object_ref[node] if map.object_kind[node] == WorldMap.Obj.ROAD else 0
	map.set_object(node, WorldMap.Obj.FLAG, player)
	network.add_flag(node, player)
	if segment_id != 0:
		_split(network.segments[segment_id], node)


## Baut eine geprüfte Straße. Fehlende Flaggen an den Enden entstehen mit.
func build_road(path: PackedInt32Array, player: int, with_flags: bool) -> void:
	for end: int in [path[0], path[path.size() - 1]]:
		if map.object_kind[end] != WorldMap.Obj.FLAG:
			put_flag(end, player)
	var segment: RoadSegment = _add_segment(player, path)
	if houses.realms[player] == Houses.Realm.NONE:
		_add_carrier(segment, Carrier.Kind.SETTLER, 0)
	if with_flags:
		for i: int in range(2, path.size() - 2):
			if rules.rules.check_flag(path[i], player) == BuildRules.Reason.OK:
				put_flag(path[i], player)


## Getragene Waren gehen mit der Straße verloren, wartende suchen neue Wege.
## Verloren geht auch, was gerade geholt werden sollte, wenn sein Platz an der
## Flagge schon für eine andere Ware freigehalten ist.
func remove_road(id: int) -> void:
	var segment: RoadSegment = network.segments[id]
	for carrier_id: int in segment.carriers:
		var carrier: Carrier = carriers[carrier_id]
		var expected: Array[int] = [carrier.fetch, carrier.pledge]
		_release_orders(carrier)
		for ware_id: int in expected:
			if ware_id != 0 and _is_overbooked(network.flags[wares[ware_id].node]):
				_lose(wares[ware_id], wares[ware_id].node)
		if carrier.load != 0:
			_lose(wares[carrier.load], segment.path[carrier.index])
		carriers.erase(carrier_id)
		_dismiss(segment, carrier)
	network.remove_segment(id)
	for i: int in range(1, segment.path.size() - 1):
		map.clear_object(segment.path[i])
	_routes_changed = true


func remove_flag(node: int) -> void:
	var flag: RoadFlag = network.flags[node]
	for id: int in flag.segments.duplicate():
		remove_road(id)
	for id: int in flag.wares.duplicate():
		_lose(wares[id], node)
	network.remove_flag(node)
	_index_depots()
	map.clear_object(node)
	_routes_changed = true


func _add_segment(player: int, path: PackedInt32Array) -> RoadSegment:
	var segment: RoadSegment = network.add_segment(player, path)
	for i: int in range(1, path.size() - 1):
		map.set_object(path[i], WorldMap.Obj.ROAD, 0, segment.id)
	_routes_changed = true
	return segment


func _dismiss(segment: RoadSegment, carrier: Carrier) -> void:
	var job: int = Settler.Job.CARRIER if carrier.kind == Carrier.Kind.SETTLER else Settler.Job.PACK_ANIMAL
	var settler: Settler = Settler.create(segment.player, job, segment.path[carrier.index])
	settler.task = Settler.Task.HOME
	if carrier.heading != 0:
		settler.trail.append(segment.path[carrier.index + carrier.heading])
		settler.progress = carrier.progress
	dismissed.append(settler)


## Ein Siedler ist auf seinem Abschnitt angekommen.
func start_carrier(segment: RoadSegment, settler: Settler) -> void:
	if settler.job == Settler.Job.PACK_ANIMAL:
		segment.animal_recruit = 0
		segment.wants_animal = false
		_add_carrier(segment, Carrier.Kind.PACK_ANIMAL, segment.middle())
	else:
		segment.recruit = 0
		_add_carrier(segment, Carrier.Kind.SETTLER, segment.middle())


func has_settler(segment: RoadSegment) -> bool:
	return not segment.carriers.is_empty() and carriers[segment.carriers[0]].kind == Carrier.Kind.SETTLER


## Der Träger steht in der Liste vorn, das Lasttier dahinter.
func _add_carrier(segment: RoadSegment, kind: int, index: int) -> void:
	var carrier: Carrier = Carrier.new()
	carrier.id = next_carrier_id
	next_carrier_id += 1
	carrier.kind = kind
	carrier.segment = segment.id
	carrier.index = index
	carrier.goal = segment.middle()
	carriers[carrier.id] = carrier
	segment.carriers.insert(0 if kind == Carrier.Kind.SETTLER else segment.carriers.size(), carrier.id)


## Träger bleiben auf der Hälfte, auf der sie gerade gehen, und tragen ihre
## Ware bis zum neuen Ende weiter.
func _split(old: RoadSegment, node: int) -> void:
	var cut: int = old.path.find(node)
	network.remove_segment(old.id)
	var halves: Array[RoadSegment] = [
		_add_segment(old.player, old.path.slice(0, cut + 1)),
		_add_segment(old.player, old.path.slice(cut)),
	]
	for carrier_id: int in old.carriers:
		var carrier: Carrier = carriers[carrier_id]
		_release_orders(carrier)
		var forward: bool = carrier.load != 0 and carrier.goal > 0
		var second: bool = carrier.index > cut or (carrier.index == cut and carrier.heading > 0)
		if carrier.index == cut and carrier.heading == 0:
			second = forward
		var half: RoadSegment = halves[1 if second else 0]
		carrier.segment = half.id
		if second:
			carrier.index -= cut
		carrier.goal = half.middle()
		if carrier.load != 0:
			var end: int = half.last() if forward else half.first()
			carrier.goal = half.end_index(end)
			var ware: Ware = wares[carrier.load]
			network.flags[ware.reserved].incoming -= 1
			ware.reserved = end
			network.flags[end].incoming += 1
		if carrier.kind == Carrier.Kind.SETTLER:
			half.carriers.insert(0, carrier_id)
		else:
			half.carriers.append(carrier_id)
	for half: RoadSegment in halves:
		if not has_settler(half) and houses.realms[half.player] == Houses.Realm.NONE:
			_add_carrier(half, Carrier.Kind.SETTLER, half.end_index(node))


## Lager oder Gebäude sind dazugekommen oder weggefallen.
func sites_changed() -> void:
	_routes_changed = true


#endregion
#region Quellen, Empfänger, Ziele


func set_depot(node: int, kind: int, ware: int, tick: int) -> void:
	var flag: RoadFlag = network.flags[node]
	flag.depot = kind
	flag.depot_ware = ware
	flag.depot_due = tick
	_index_depots()
	_routes_changed = true


func _index_depots() -> void:
	_sinks.clear()
	_sources.clear()
	for flag: RoadFlag in network.flags.values():
		if flag.depot == RoadFlag.Depot.SINK:
			_sinks[flag.node] = flag.player
		elif flag.depot == RoadFlag.Depot.SOURCE:
			_sources.append(flag.node)
	_sources.sort()


func _run_sources(tick: int) -> void:
	for node: int in _sources:
		var flag: RoadFlag = network.flags[node]
		if tick < flag.depot_due:
			continue
		# Plätze freilassen, damit die Quelle durchlaufende Waren nicht aussperrt.
		if flag.wares.size() >= data.source_max_waiting or not has_room(flag):
			continue
		if _find_target(node, flag.player, flag.depot_ware).x == Ware.NOWHERE:
			continue
		flag.depot_due = tick + data.source_interval
		created[flag.player][flag.depot_ware] += 1
		place_ware(flag.depot_ware, flag, 0, tick)


## Legt eine Ware an eine Flagge mit freiem Platz. Ist sie bereits für ein
## Gebäude bestellt, geht sie dorthin, sonst sucht sie sich einen Empfänger.
func place_ware(type: int, flag: RoadFlag, for_house: int, tick: int) -> void:
	var place: Vector2i = Vector2i(Ware.NOWHERE, 0)
	if for_house == 0:
		place = _find_target(flag.node, flag.player, type)
		if place.y != 0 and houses.is_storage(houses.all[place.y]):
			for_house = _take_over_order(flag, type)
	var ware: Ware = Ware.new()
	ware.id = next_ware_id
	next_ware_id += 1
	ware.type = type
	ware.player = flag.player
	ware.node = flag.node
	wares[ware.id] = ware
	flag.wares.append(ware.id)
	if for_house != 0:
		ware.house = for_house
		ware.target = houses.flag_of(houses.all[for_house])
	else:
		_aim(ware, place, tick)


## Wartet in einem Lager noch ein Auftrag für diese Ware, geht sie selbst zum
## Besteller und das Lager behält seine. Sonst liefe alles doppelt durch die
## Hände des einen Lagerarbeiters. Liefert das Gebäude oder 0.
func _take_over_order(flag: RoadFlag, type: int) -> int:
	for store: Building in houses.all.values():
		if store.player != flag.player:
			continue
		for i: int in store.outbox.size():
			var order: Vector2i = store.outbox[i]
			if order.x != type or not houses.all.has(order.y) or network.ticks_between(flag.node, houses.flag_of(houses.all[order.y])) < 0:
				continue
			store.outbox.remove_at(i)
			store.stock[type] += 1
			return order.y
	return 0


## Bester erreichbarer Empfänger: zuerst Gebäude mit Bedarf, dann Lager und
## Testabnehmer. Werkzeug und Ausrüstung gehen zum Hauptquartier, wo neue
## Siedler ankommen.
## x = Flagge, y = Gebäude; bei Gleichstand die nähere, dann die kleinere Flagge.
func _find_target(from: int, player: int, type: int) -> Vector2i:
	var needy: Array[Vector2i] = []
	var least: int = 0
	var stores: Array[Vector2i] = []
	var main_store: Array[Vector2i] = []
	# Wer Soldat wird, braucht alles am selben Ort.
	var to_main: bool = data.wares[type].is_tool or houses.people_of(player).recruits.has(type)
	var hub: Building = houses.main_storage(player) if to_main else null
	for building: Building in houses.all.values():
		if building.player != player:
			continue
		var place: Vector2i = Vector2i(houses.flag_of(building), building.id)
		if houses.missing(building, type) > 0:
			if network.ticks_between(from, place.x) < 0:
				continue
			var urgency: int = houses.urgency(building, type)
			if needy.is_empty() or urgency < least:
				needy.clear()
				least = urgency
			if urgency == least:
				needy.append(place)
		elif houses.is_storage(building):
			stores.append(place)
			if building == hub:
				main_store.append(place)
	for sink: int in _sinks:
		if _sinks[sink] == player:
			stores.append(Vector2i(sink, 0))
	for places: Array[Vector2i] in [needy, main_store] as Array[Array]:
		var best: Vector2i = _nearest(from, places)
		if best.x != Ware.NOWHERE:
			return best
	return _nearest(from, stores)


func _nearest(from: int, places: Array[Vector2i]) -> Vector2i:
	var best: Vector2i = Vector2i(Ware.NOWHERE, 0)
	var best_ticks: int = 0
	for place: Vector2i in places:
		var ticks: int = network.ticks_between(from, place.x)
		if ticks < 0:
			continue
		if best.x == Ware.NOWHERE or ticks < best_ticks or (ticks == best_ticks and place.x < best.x):
			best = place
			best_ticks = ticks
	return best


func _aim(ware: Ware, place: Vector2i, tick: int) -> void:
	stop_expecting(ware.house, ware.type)
	ware.target = place.x
	ware.house = place.y
	if ware.house != 0:
		houses.all[ware.house].coming[ware.type] += 1
	if ware.target != Ware.NOWHERE:
		ware.stranded_since = 0
	elif ware.stranded_since == 0:
		ware.stranded_since = tick


## Das Gebäude rechnet nicht mehr mit dieser Ware.
func stop_expecting(house: int, type: int) -> void:
	if houses.all.has(house):
		houses.all[house].coming[type] -= 1


## Waren je Art, die niemand bestellt hat und die nur ins Lager gehen.
func unordered_wares(player: int) -> Array[Array]:
	var found: Array[Array] = []
	for type: int in data.wares.size():
		found.append([])
	for ware: Ware in wares.values():
		if ware.player == player and houses.all.has(ware.house) and houses.is_storage(houses.all[ware.house]):
			found[ware.type].append(ware)
	return found


## Lenkt die nächste dieser Waren zum Gebäude um und nimmt sie aus der Liste.
func divert(candidates: Array, building: Building) -> bool:
	var flag: int = houses.flag_of(building)
	var best: Ware = null
	var best_ticks: int = 0
	for ware: Ware in candidates:
		var ticks: int = network.ticks_between(ware.node if ware.node != Ware.NOWHERE else ware.reserved, flag)
		if ticks >= 0 and (best == null or ticks < best_ticks):
			best = ware
			best_ticks = ticks
	if best == null:
		return false
	candidates.erase(best)
	_aim(best, Vector2i(flag, building.id), 0)
	return true


## Ware an der Flagge des Gebäudes, die nur noch hineingetragen werden muss.
func ware_waiting_for(building: Building) -> Ware:
	for id: int in network.flags[houses.flag_of(building)].wares:
		if wares[id].house == building.id and wares[id].carrier == 0:
			return wares[id]
	return null


## Ein Bewohner nimmt die Ware von der eigenen Flagge in die Hand.
func pick_up_own(ware: Ware) -> void:
	_take_from_flag(ware)
	wares.erase(ware.id)


func receive(building: Building, type: int) -> void:
	building.coming[type] -= 1
	building.stock[type] += 1
	delivered[building.player][type] += 1


func count_loss(player: int, type: int, at_node: int) -> void:
	lost[player][type] += 1
	fresh_losses.append(Vector2i(player, at_node))


func _retarget_all(tick: int) -> void:
	for id: int in wares.keys():
		var ware: Ware = wares[id]
		var from: int = ware.node if ware.node != Ware.NOWHERE else ware.reserved
		var exists: bool = houses.all.has(ware.house) if ware.house != 0 else _sinks.has(ware.target)
		if not exists or network.ticks_between(from, ware.target) < 0:
			_aim(ware, _find_target(from, ware.player, ware.type), tick)
		# Der Empfänger ist direkt dort entstanden, wo die Ware liegt.
		if ware.node != Ware.NOWHERE and ware.target == ware.node:
			# Ins Gebäude holt sie dessen Bewohner. Ist ihr Platz an der Flagge
			# schon neu vergeben, nimmt der Träger sie erst mit und bringt sie zurück.
			if ware.carrier != 0 and (ware.house == 0 or has_room(network.flags[ware.node])):
				_release_orders(carriers[ware.carrier])
			if ware.house == 0:
				_take_from_flag(ware)
				_deliver(ware)


func _drop_stranded(tick: int) -> void:
	for id: int in wares.keys():
		var ware: Ware = wares[id]
		if ware.stranded_since != 0 and ware.carrier == 0 and tick - ware.stranded_since >= data.lost_after_ticks:
			_lose(ware, ware.node)


func _deliver(ware: Ware) -> void:
	delivered[ware.player][ware.type] += 1
	used[ware.player][ware.type] += 1
	wares.erase(ware.id)


func _lose(ware: Ware, at_node: int) -> void:
	if ware.node != Ware.NOWHERE:
		if ware.carrier != 0:
			_release_orders(carriers[ware.carrier])
		_take_from_flag(ware)
	elif ware.reserved != Ware.NOWHERE:
		network.flags[ware.reserved].incoming -= 1
	stop_expecting(ware.house, ware.type)
	count_loss(ware.player, ware.type, at_node)
	wares.erase(ware.id)


func _take_from_flag(ware: Ware) -> void:
	var flag: RoadFlag = network.flags[ware.node]
	flag.wares.remove_at(flag.wares.find(ware.id))
	ware.node = Ware.NOWHERE


## Ordnet eine Warenart neu ein; die übrigen rücken auf.
func set_rank(player: int, type: int, rank: int) -> void:
	var order: PackedInt32Array = transport_order(player)
	order.remove_at(order.find(type))
	order.insert(clampi(rank, 0, order.size()), type)
	for i: int in order.size():
		ranks[player][order[i]] = i


## Warenarten in der Reihenfolge, in der sie getragen werden.
func transport_order(player: int) -> PackedInt32Array:
	var order: PackedInt32Array = PackedInt32Array()
	for rank: int in data.wares.size():
		order.append(ranks[player].find(rank))
	return order


#endregion
#region Träger


func _is_overbooked(flag: RoadFlag) -> bool:
	return flag.wares.size() - flag.leaving + flag.incoming > data.flag_capacity


func has_room(flag: RoadFlag) -> bool:
	return flag.wares.size() - flag.leaving + flag.incoming < data.flag_capacity


func _step_carrier(segment: RoadSegment, carrier: Carrier, tick: int) -> void:
	if carrier.door != 0 and not _walk_through_door(segment, carrier):
		return
	if carrier.is_free() and (tick + carrier.id) % LOOK_INTERVAL == 0:
		_look_for_work(segment, carrier)
	if carrier.heading != 0:
		carrier.progress += 1
		if carrier.progress < segment.edge_ticks(carrier.index, carrier.heading):
			return
		carrier.index += carrier.heading
		carrier.heading = 0
		carrier.progress = 0
	if carrier.index == carrier.goal:
		if carrier.load != 0:
			_put_down(segment, carrier)
		elif carrier.fetch != 0:
			_pick_up(segment, carrier)
	carrier.heading = signi(carrier.goal - carrier.index)


## Trägt die Ware von der Flagge ins Gebäude und kommt zurück.
## Liefert true, sobald der Träger wieder frei an der Flagge steht.
func _walk_through_door(segment: RoadSegment, carrier: Carrier) -> bool:
	var flag: int = segment.path[carrier.index]
	var inside: int = map.grid.neighbor(flag, HexGrid.Dir.NW)
	carrier.progress += 1
	if carrier.door > 0:
		var ware: Ware = wares[carrier.load]
		if not houses.all.has(ware.house) or ware.target != flag:
			carrier.door = 0
			carrier.progress = 0
			return true
		if carrier.progress < rules.step_ticks(flag, inside):
			return false
		network.flags[flag].incoming -= 1
		receive(houses.all[ware.house], ware.type)
		wares.erase(ware.id)
		carrier.load = 0
		carrier.door = -1
		carrier.progress = 0
		return false
	if carrier.progress < rules.step_ticks(inside, flag):
		return false
	carrier.door = 0
	carrier.progress = 0
	if carrier.fetch == 0:
		_take_back(segment, carrier, flag)
	return true


## Verspricht dem Träger eine Ware für den Rückweg. Ist drüben alles voll, geht
## das nur im Tausch gegen eine, die von dort herüber will. Ohne den Tausch
## käme an einer viel befahrenen Straße die Gegenrichtung nie an die Reihe.
func _take_back(segment: RoadSegment, carrier: Carrier, node: int) -> void:
	var other: RoadFlag = network.flags[segment.other_end(node)]
	var back: Ware = _waiting_ware(network.flags[node], segment.id)
	if back == null:
		return
	if has_room(other):
		_assign(back, segment, carrier)
		return
	var swapped: Ware = _waiting_ware(other, segment.id)
	if swapped != null:
		_assign(back, segment, carrier)
		_assign(swapped, segment, carrier)


func _look_for_work(segment: RoadSegment, carrier: Carrier) -> void:
	carrier.goal = segment.middle()
	var best: Ware = null
	var best_walk: int = 0
	var blocked: RoadFlag = null
	for end: int in [segment.first(), segment.last()]:
		var from: RoadFlag = network.flags[end]
		if from.wares.is_empty():
			continue
		var ware: Ware = _waiting_ware(from, segment.id)
		if ware == null:
			continue
		if not has_room(network.flags[segment.other_end(end)]):
			blocked = from
			continue
		var walk: int = absi(carrier.index - segment.end_index(end))
		if best == null or _rank(ware) < _rank(best) or (_rank(ware) == _rank(best) and walk < best_walk):
			best = ware
			best_walk = walk
	if best != null and blocked != null:
		_take_back(segment, carrier, blocked.node)
	elif best != null:
		_assign(best, segment, carrier)
	elif blocked != null:
		_resolve_jam(blocked)


func _rank(ware: Ware) -> int:
	return ranks[ware.player][ware.type]


## Dringendste freie Ware, die über diesen Abschnitt will; 0 = irgendeinen.
func _waiting_ware(flag: RoadFlag, segment_id: int) -> Ware:
	var best: Ware = null
	for id: int in flag.wares:
		var ware: Ware = wares[id]
		if ware.carrier != 0 or ware.target == Ware.NOWHERE or ware.target == flag.node:
			continue
		if segment_id != 0 and network.next_segment(flag.node, ware.target) != segment_id:
			continue
		if best == null or _rank(ware) < _rank(best):
			best = ware
	return best


## Verspricht dem Träger die Ware und hält am anderen Ende einen Platz frei.
func _assign(ware: Ware, segment: RoadSegment, carrier: Carrier) -> void:
	var end: int = segment.other_end(ware.node)
	ware.carrier = carrier.id
	ware.reserved = end
	network.flags[ware.node].leaving += 1
	network.flags[end].incoming += 1
	if carrier.fetch == 0:
		carrier.fetch = ware.id
		if carrier.load == 0:
			carrier.goal = segment.end_index(ware.node)
	else:
		carrier.pledge = ware.id


## Nimmt zugesagte, noch liegende Waren zurück.
func _release_orders(carrier: Carrier) -> void:
	for id: int in [carrier.fetch, carrier.pledge]:
		if id == 0:
			continue
		var ware: Ware = wares[id]
		network.flags[ware.node].leaving -= 1
		network.flags[ware.reserved].incoming -= 1
		ware.carrier = 0
		ware.reserved = Ware.NOWHERE
	carrier.fetch = 0
	carrier.pledge = 0


func _pick_up(segment: RoadSegment, carrier: Carrier) -> void:
	var ware: Ware = wares[carrier.fetch]
	network.flags[ware.node].leaving -= 1
	_take_from_flag(ware)
	carrier.load = ware.id
	carrier.fetch = carrier.pledge
	carrier.pledge = 0
	carrier.goal = segment.end_index(ware.reserved)


## Übergibt die Ware am Ende des Abschnitts und nimmt möglichst eine mit zurück.
func _put_down(segment: RoadSegment, carrier: Carrier) -> void:
	var ware: Ware = wares[carrier.load]
	var here: RoadFlag = network.flags[ware.reserved]
	if ware.house != 0 and ware.target == here.node:
		carrier.door = 1
		return
	if carrier.fetch == 0:
		_take_back(segment, carrier, here.node)
	var arrived: bool = ware.target == here.node
	if not arrived and carrier.fetch == 0 and here.wares.size() >= data.flag_capacity:
		return # Der zugesagte Platz wird gleich frei.
	here.incoming -= 1
	ware.carrier = 0
	ware.reserved = Ware.NOWHERE
	carrier.load = 0
	if carrier.fetch != 0:
		_pick_up(segment, carrier)
	if arrived:
		_deliver(ware)
	else:
		ware.node = here.node
		here.wares.append(ware.id)
	if carrier.is_free():
		_look_for_work(segment, carrier)


## Folgt ab einer blockierten Flagge jeweils der dringendsten Ware. Schließt
## sich dabei ein Kreis voller Flaggen, rückt überall gleichzeitig eine nach:
## An jeder Flagge wird ein Platz frei und einer belegt.
func _resolve_jam(start: RoadFlag) -> void:
	var visited: Dictionary[int, int] = {}
	var chain: Array[Ware] = []
	var workers: Array[Carrier] = []
	var flag: RoadFlag = start
	while not visited.has(flag.node):
		var ware: Ware = _waiting_ware(flag, 0)
		if ware == null:
			return
		var segment: RoadSegment = network.segments[network.next_segment(flag.node, ware.target)]
		var worker: Carrier = _free_carrier(segment)
		if worker == null:
			return
		visited[flag.node] = chain.size()
		chain.append(ware)
		workers.append(worker)
		flag = network.flags[segment.other_end(flag.node)]
		if has_room(flag):
			return
	# Wollen zwei Nachbarn tauschen, übernimmt ein Träger beide Richtungen.
	for i: int in range(visited[flag.node], chain.size()):
		_assign(chain[i], network.segments[workers[i].segment], workers[i])


func _free_carrier(segment: RoadSegment) -> Carrier:
	for id: int in segment.carriers:
		if carriers[id].is_free():
			return carriers[id]
	return null


## Ein Lasttier kommt dazu, wenn der Träger ein ganzes Messfenster lang
## ausgelastet war und trotzdem Waren warten.
func _send_pack_animals() -> void:
	for id: int in network.segments:
		var segment: RoadSegment = network.segments[id]
		var overloaded: bool = segment.busy * 100 >= data.pack_animal_load * data.load_window
		segment.busy = 0
		if not overloaded or segment.carriers.size() > 1 or segment.wants_animal:
			continue
		if _waiting_ware(network.flags[segment.first()], id) != null or _waiting_ware(network.flags[segment.last()], id) != null:
			if houses.realms[segment.player] != Houses.Realm.NONE:
				segment.wants_animal = true
			else:
				_add_carrier(segment, Carrier.Kind.PACK_ANIMAL, 0)


#endregion


func to_dict() -> Dictionary:
	var ware_list: Array[Array] = []
	for ware: Ware in wares.values():
		ware_list.append(ware.to_array())
	var carrier_list: Array[Array] = []
	for carrier: Carrier in carriers.values():
		carrier_list.append(carrier.to_array())
	var house_list: Array[Array] = []
	for building: Building in houses.all.values():
		house_list.append(building.to_array())
	var setting_list: Array[Array] = []
	for setting: PlayerSettings in houses.settings:
		setting_list.append(setting.to_array())
	return {
		"realms": houses.realms,
		"peoples": houses.peoples.map(func(id: StringName) -> String: return String(id)),
		"settings": setting_list,
		"houses": house_list,
		"routes_changed": _routes_changed,
		"used": used,
		"network": network.to_dict(),
		"wares": ware_list,
		"carriers": carrier_list,
		"next_ware_id": next_ware_id,
		"next_carrier_id": next_carrier_id,
		"ranks": ranks,
		"created": created,
		"delivered": delivered,
		"lost": lost,
	}


static func from_dict(road_rules: RoadRules, source: Dictionary) -> Transport:
	var transport: Transport = Transport.new(road_rules, 0)
	transport.network = RoadNetwork.from_dict(road_rules, source["network"])
	transport.next_ware_id = source["next_ware_id"]
	transport.next_carrier_id = source["next_carrier_id"]
	transport.ranks.assign(source["ranks"])
	transport.created.assign(source["created"])
	transport.delivered.assign(source["delivered"])
	transport.lost.assign(source["lost"])
	transport.used.assign(source["used"])
	transport._routes_changed = source["routes_changed"]
	transport.houses.realms = source["realms"]
	var peoples: Array[StringName] = []
	for id: String in source["peoples"]:
		peoples.append(StringName(id))
	transport.houses.set_peoples(peoples)
	for entry: Array in source["settings"]:
		transport.houses.settings.append(PlayerSettings.from_array(transport.data, entry))
	for entry: Array in source["houses"]:
		var building: Building = Building.from_array(entry)
		transport.houses.all[building.id] = building
	for building: Building in transport.houses.all.values():
		for order: Vector2i in building.outbox:
			if transport.houses.all.has(order.y):
				transport.houses.all[order.y].coming[order.x] += 1
	for entry: Array in source["carriers"]:
		var carrier: Carrier = Carrier.from_array(entry)
		transport.carriers[carrier.id] = carrier
	for entry: Array in source["wares"]:
		var ware: Ware = Ware.from_array(entry)
		transport.wares[ware.id] = ware
		if transport.houses.all.has(ware.house):
			transport.houses.all[ware.house].coming[ware.type] += 1
		if ware.node != Ware.NOWHERE and ware.carrier != 0:
			transport.network.flags[ware.node].leaving += 1
		if ware.reserved != Ware.NOWHERE:
			transport.network.flags[ware.reserved].incoming += 1
	transport._index_depots()
	return transport
