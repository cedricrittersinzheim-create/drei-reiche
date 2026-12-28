class_name MilitaryCase
extends EconomyCase
## Zwei Reiche auf ebener Karte, für Tests von Gebiet und Kampf.

const SIZE: int = 72
const ROW: int = 36


func _two_realms(distance: int = 34) -> GameSim:
	var sim: GameSim = flat_sim(SIZE)
	sim.map.owner.fill(WorldMap.NO_OWNER)
	sim.map.starts = PackedInt32Array([sim.map.grid.index(16, ROW), sim.map.grid.index(16 + distance, ROW)])
	sim.vision.append(Vision.new(sim.map.grid))
	sim.start_systems(2)
	for player: int in 2:
		sim.place_headquarters(sim.map.starts[player], player)
	sim.rules.recompute_all()
	return sim


## Fertiges, besetztes Militärgebäude ohne Anschluss; offset vom Startplatz.
func _post(sim: GameSim, player: int, type: StringName, offset: Vector2i, garrison: Array[Vector2i]) -> Building:
	var node: int = sim.map.starts[player] + offset.y * SIZE + offset.x
	check_eq(sim.check_placement(node, player, type), BuildRules.Reason.OK, "Bauplatz %s" % offset)
	var building: Building = sim.economy.place(type, node, player)
	building.phase = Building.Phase.DONE
	building.garrison = garrison
	sim.territory.claim(building)
	sim.rules.update()
	# Damit die Menschenbilanz stimmt, kommen sie aus dem Hauptquartier.
	var main: Building = sim.transport.houses.main_storage(player)
	main.soldiers[0] -= garrison.size()
	return building


func _at(sim: GameSim, node: int) -> Building:
	return sim.buildings.get(sim.map.object_ref[node] if sim.map.object_kind[node] == WorldMap.Obj.BUILDING else 0)


func _attack(sim: GameSim, player: int, target: Building, count: int) -> void:
	sim.queue(SimCommand.at_house(K.ATTACK, player, target.node, count))
	sim.step()


## Jeder Knoten gehört einem Reich, das ihn von einem seiner Gebäude aus erreicht.
func _check_land(sim: GameSim, label: String) -> void:
	var held: Array[PackedByteArray] = []
	for player: int in sim.player_count():
		var none: PackedByteArray = PackedByteArray()
		none.resize(sim.map.grid.count)
		held.append(none)
	for building: Building in sim.buildings.values():
		if building.holds_land:
			for node: int in sim.map.grid.nodes_in_radius(building.node, sim.transport.houses.land_radius(building)):
				held[building.player][node] = 1
	var wrong: int = 0
	for node: int in sim.map.grid.count:
		var owner: int = sim.map.owner[node]
		if owner == WorldMap.NO_OWNER:
			for player: int in sim.player_count():
				wrong += held[player][node]
		elif held[owner][node] == 0:
			wrong += 1
	check_eq(wrong, 0, label + ": Knoten mit falschem Besitzer")
	for flag: RoadFlag in sim.transport.network.flags.values():
		check(sim.map.owner[flag.node] == flag.player, label + ": Flagge auf fremdem Land")
	for segment: RoadSegment in sim.transport.network.segments.values():
		for node: int in segment.path:
			check(sim.map.owner[node] == segment.player, label + ": Straße auf fremdem Land")
