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
var wares: Dictionary[int, Ware] = {}
var carriers: Dictionary[int, Carrier] = {}
var next_ware_id: int = 1
var next_carrier_id: int = 1
## Je Spieler: Warenart -> Rang; Rang 0 wird zuerst getragen.
var ranks: Array[PackedInt32Array] = []
## Je Spieler: Warenart -> Anzahl.
var created: Array[PackedInt32Array] = []
var delivered: Array[PackedInt32Array] = []
var lost: Array[PackedInt32Array] = []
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
	network = RoadNetwork.new(rules)
	for player: int in players:
		var order: PackedInt32Array = PackedInt32Array()
		for type: int in data.wares.size():
			order.append(type)
		ranks.append(order)
		created.append(_zeros())
		delivered.append(_zeros())
		lost.append(_zeros())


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
		if not carriers[segment.carriers[0]].is_free():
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
	_add_carrier(segment, Carrier.Kind.SETTLER, 0)
	if with_flags:
		for i: int in range(2, path.size() - 2):
			if rules.rules.check_flag(path[i], player) == BuildRules.Reason.OK:
				put_flag(path[i], player)


## Getragene Waren gehen mit der Straße verloren, wartende suchen neue Wege.
func remove_road(id: int) -> void:
	var segment: RoadSegment = network.segments[id]
	for carrier_id: int in segment.carriers:
		var carrier: Carrier = carriers[carrier_id]
		_release_orders(carrier)
		if carrier.load != 0:
			_lose(wares[carrier.load], _position(segment, carrier))
		carriers.erase(carrier_id)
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


func _add_carrier(segment: RoadSegment, kind: int, index: int) -> void:
	var carrier: Carrier = Carrier.new()
	carrier.id = next_carrier_id
	next_carrier_id += 1
	carrier.kind = kind
	carrier.segment = segment.id
	carrier.index = index
	carrier.goal = segment.middle()
	carriers[carrier.id] = carrier
	segment.carriers.append(carrier.id)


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
		# Der Träger steht vorn, das Lasttier dahinter.
		if carrier.kind == Carrier.Kind.SETTLER:
			half.carriers.insert(0, carrier_id)
		else:
			half.carriers.append(carrier_id)
	for half: RoadSegment in halves:
		if half.carriers.is_empty() or carriers[half.carriers[0]].kind != Carrier.Kind.SETTLER:
			_add_carrier(half, Carrier.Kind.SETTLER, half.end_index(node))
			var newest: int = half.carriers[half.carriers.size() - 1]
			half.carriers.remove_at(half.carriers.size() - 1)
			half.carriers.insert(0, newest)


func _position(segment: RoadSegment, carrier: Carrier) -> int:
	return segment.path[carrier.index]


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
		var target: int = _find_target(node, flag.player)
		if target == Ware.NOWHERE:
			continue
		flag.depot_due = tick + data.source_interval
		var ware: Ware = Ware.new()
		ware.id = next_ware_id
		next_ware_id += 1
		ware.type = flag.depot_ware
		ware.player = flag.player
		ware.node = node
		ware.target = target
		wares[ware.id] = ware
		flag.wares.append(ware.id)
		created[ware.player][ware.type] += 1


## Nächster erreichbarer Empfänger; bei Gleichstand die kleinere Knotennummer.
func _find_target(from: int, player: int) -> int:
	var best: int = Ware.NOWHERE
	var best_ticks: int = 0
	for sink: int in _sinks:
		if _sinks[sink] != player:
			continue
		var ticks: int = network.ticks_between(from, sink)
		if ticks < 0:
			continue
		if best == Ware.NOWHERE or ticks < best_ticks or (ticks == best_ticks and sink < best):
			best = sink
			best_ticks = ticks
	return best


func _retarget_all(tick: int) -> void:
	for id: int in wares.keys():
		var ware: Ware = wares[id]
		var from: int = ware.node if ware.node != Ware.NOWHERE else ware.reserved
		if ware.target == Ware.NOWHERE or not _sinks.has(ware.target) or network.ticks_between(from, ware.target) < 0:
			ware.target = _find_target(from, ware.player)
			if ware.target != Ware.NOWHERE:
				ware.stranded_since = 0
			elif ware.stranded_since == 0:
				ware.stranded_since = tick
		# Der Empfänger ist direkt dort entstanden, wo die Ware liegt.
		if ware.node != Ware.NOWHERE and ware.target == ware.node:
			if ware.carrier != 0:
				_release_orders(carriers[ware.carrier])
			_take_from_flag(ware)
			_deliver(ware)


func _drop_stranded(tick: int) -> void:
	for id: int in wares.keys():
		var ware: Ware = wares[id]
		if ware.stranded_since != 0 and ware.carrier == 0 and tick - ware.stranded_since >= data.lost_after_ticks:
			_lose(ware, ware.node)


func _deliver(ware: Ware) -> void:
	delivered[ware.player][ware.type] += 1
	wares.erase(ware.id)


func _lose(ware: Ware, at_node: int) -> void:
	if ware.node != Ware.NOWHERE:
		if ware.carrier != 0:
			_release_orders(carriers[ware.carrier])
		_take_from_flag(ware)
	elif ware.reserved != Ware.NOWHERE:
		network.flags[ware.reserved].incoming -= 1
	lost[ware.player][ware.type] += 1
	fresh_losses.append(Vector2i(ware.player, at_node))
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


func has_room(flag: RoadFlag) -> bool:
	return flag.wares.size() - flag.leaving + flag.incoming < data.flag_capacity


func _step_carrier(segment: RoadSegment, carrier: Carrier, tick: int) -> void:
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
	if best != null:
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
		if ware.carrier != 0 or ware.target == Ware.NOWHERE:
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
	if carrier.fetch == 0 and has_room(network.flags[segment.other_end(here.node)]):
		var back: Ware = _waiting_ware(here, segment.id)
		if back != null:
			_assign(back, segment, carrier)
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
		if not overloaded or segment.carriers.size() > 1:
			continue
		if _waiting_ware(network.flags[segment.first()], id) != null or _waiting_ware(network.flags[segment.last()], id) != null:
			_add_carrier(segment, Carrier.Kind.PACK_ANIMAL, 0)


#endregion


func to_dict() -> Dictionary:
	var ware_list: Array[Array] = []
	for ware: Ware in wares.values():
		ware_list.append(ware.to_array())
	var carrier_list: Array[Array] = []
	for carrier: Carrier in carriers.values():
		carrier_list.append(carrier.to_array())
	return {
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
	for entry: Array in source["carriers"]:
		var carrier: Carrier = Carrier.from_array(entry)
		transport.carriers[carrier.id] = carrier
	for entry: Array in source["wares"]:
		var ware: Ware = Ware.from_array(entry)
		transport.wares[ware.id] = ware
		if ware.node != Ware.NOWHERE and ware.carrier != 0:
			transport.network.flags[ware.node].leaving += 1
		if ware.reserved != Ware.NOWHERE:
			transport.network.flags[ware.reserved].incoming += 1
	transport._index_depots()
	return transport
