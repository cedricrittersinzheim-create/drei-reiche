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
	var under_way: Dictionary[int, int] = {}
	for id: int in transport.wares:
		var ware: Ware = transport.wares[id]
		under_way[ware.player] = under_way.get(ware.player, 0) + 1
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
		if segment.carriers.is_empty() or segment.carriers.size() > 2:
			errors.append("Abschnitt %d hat %d Träger" % [id, segment.carriers.size()])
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
		var made: int = _sum(transport.created[player])
		if made != _sum(transport.delivered[player]) + _sum(transport.lost[player]) + under_way.get(player, 0):
			errors.append("Waren von Spieler %d gehen nicht auf" % player)
	return errors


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
