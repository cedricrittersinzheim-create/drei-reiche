class_name SettlementBuilder
extends RefCounted
## Baut für Tests, Messungen und Bilder eine Siedlung mit denselben Befehlen
## wie ein Spieler: Gebäude an den nächsten freien Platz, Straße zum Netz.


const CANDIDATES: int = 8
const LONGEST_ROAD: int = 14


## finished: steht sofort fertig da, ohne Bauzeit und Kosten.
## toward: so nah wie möglich an diesem Knoten statt am Hauptquartier.
## Liefert das Gebäude oder null, wenn kein Platz mit Anschluss frei ist.
static func add(sim: GameSim, player: int, id: StringName, finished: bool = false, toward: int = HexGrid.NONE) -> Building:
	var start: int = sim.map.starts[player]
	var work: GameData.WorkDef = sim.transport.houses.people_of(player).buildings[id].work
	var wanted: int = 0
	if work != null:
		wanted = WorldMap.Deposit.FISH if work.action == "fish" else work.deposit
	var nodes: PackedInt32Array = sim.map.grid.nodes_in_radius(start, sim.data.start_territory_radius)
	if toward != HexGrid.NONE:
		nodes = _own_land_toward(sim, player, toward)
	for node: int in nodes:
		if sim.check_placement(node, player, id) != BuildRules.Reason.OK:
			continue
		if wanted != 0 and not _has_deposit(sim, node, work.radius, wanted):
			continue
		sim.queue(SimCommand.create(SimCommand.Kind.PLACE_BUILDING, player, node, id))
		sim.step()
		var building: Building = sim.buildings[sim.map.object_ref[node]]
		if finished:
			building.phase = Building.Phase.DONE
		# Erst jetzt planen: Das Haus belegt mehr als seinen Knoten.
		var road: PackedInt32Array = _road_to_network(sim, player, sim.map.grid.neighbor(node, HexGrid.Dir.SE))
		if not road.is_empty():
			sim.queue(SimCommand.road(player, road, true))
			sim.step()
			return building
		sim.queue(SimCommand.create(SimCommand.Kind.DEMOLISH, player, node))
		sim.step()
	return null


static func _own_land_toward(sim: GameSim, player: int, goal: int) -> PackedInt32Array:
	var ranked: Array[Vector2i] = []
	for node: int in sim.map.grid.count:
		if sim.map.owner[node] == player:
			ranked.append(Vector2i(sim.map.grid.distance(node, goal), node))
	ranked.sort()
	var result: PackedInt32Array = PackedInt32Array()
	for entry: Vector2i in ranked:
		result.append(entry.y)
	return result


static func _has_deposit(sim: GameSim, center: int, radius: int, kind: int) -> bool:
	for node: int in sim.map.grid.nodes_in_radius(center, radius):
		if sim.map.deposit_kind(node) == kind:
			return true
	return false


## Straße zu einer der nächsten Flaggen im Netz, mit der man am schnellsten
## beim Hauptquartier ist; leer, wenn nur ein großer Umweg bliebe.
static func _road_to_network(sim: GameSim, player: int, door: int) -> PackedInt32Array:
	var hub: int = sim.map.grid.neighbor(sim.map.starts[player], HexGrid.Dir.SE)
	var near: Array[Vector2i] = []
	for flag: int in sim.transport.network.flags:
		if flag != door and sim.transport.network.ticks_between(hub, flag) >= 0:
			near.append(Vector2i(sim.map.grid.distance(flag, door), flag))
	near.sort()
	var best: PackedInt32Array = PackedInt32Array()
	var best_ticks: int = 0
	for candidate: Vector2i in near.slice(0, CANDIDATES):
		var path: PackedInt32Array = sim.transport.rules.find_path(candidate.y, door, player)
		if path.is_empty() or sim.transport.rules.check_path(path, player) != BuildRules.Reason.OK:
			continue
		var ticks: int = sim.transport.rules.path_ticks(path) + sim.transport.network.ticks_between(hub, candidate.y)
		if best.is_empty() or ticks < best_ticks:
			best = path
			best_ticks = ticks
	return best if best.size() <= LONGEST_ROAD else PackedInt32Array()
