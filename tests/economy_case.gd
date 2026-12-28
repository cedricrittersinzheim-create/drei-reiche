class_name EconomyCase
extends TransportCase
## Gemeinsame Hilfen für Tests mit Hauptquartier und Betrieben.


## Ebene Karte mit Hauptquartier am Startplatz.
func _colony() -> GameSim:
	var sim: GameSim = flat_sim(32)
	sim.economy.place_headquarters(sim.map.starts[0], 0)
	sim.rules.update()
	return sim


func _hq(sim: GameSim) -> Building:
	return sim.buildings[sim.map.object_ref[sim.map.starts[0]]]


func _hq_flag(sim: GameSim) -> int:
	return sim.transport.houses.flag_of(_hq(sim))


## Baustelle mit Straße zum Hauptquartier.
func _site(sim: GameSim, type: StringName, offset: Vector2i) -> Building:
	var start: Vector2i = Vector2i(sim.map.starts[0] % sim.map.grid.width, sim.map.starts[0] / sim.map.grid.width)
	var node: int = sim.map.grid.index(start.x + offset.x, start.y + offset.y)
	order(sim, K.PLACE_BUILDING, node, type)
	var building: Building = sim.buildings[sim.map.object_ref[node]]
	_road(sim, _hq_flag(sim), sim.transport.houses.flag_of(building), true)
	return building


## Läuft, bis die Bedingung gilt; prüft dabei laufend den ganzen Zustand.
func _until(sim: GameSim, limit: int, condition: Callable, label: String) -> int:
	for i: int in limit:
		if condition.call():
			return i
		sim.step()
		if i % 20 == 0:
			_check_all(sim, "%s, Takt %d" % [label, sim.tick])
	check(false, "%s: nicht innerhalb von %d Takten" % [label, limit])
	return limit


func _is_done(building: Building) -> bool:
	return building.phase == Building.Phase.DONE


## Stellt einen fertigen, angeschlossenen Betrieb hin, ohne auf den Bau zu warten.
func _ready_house(sim: GameSim, type: StringName, offset: Vector2i) -> Building:
	order(sim, K.PLACE_BUILDING, _offset(sim, offset), type)
	var building: Building = sim.buildings[sim.map.object_ref[_offset(sim, offset)]]
	building.phase = Building.Phase.DONE
	_road(sim, _hq_flag(sim), sim.transport.houses.flag_of(building), true)
	return building


## Legt Waren ins Hauptquartier; die Bilanz bleibt dabei richtig.
func _give(sim: GameSim, id: StringName, amount: int) -> void:
	var type: int = sim.data.ware_index(id)
	_hq(sim).stock[type] += amount
	sim.transport.created[0][type] += amount


func _stock(sim: GameSim, id: StringName) -> int:
	return _hq(sim).stock[sim.data.ware_index(id)]


func _made(sim: GameSim, id: StringName) -> int:
	return sim.transport.created[0][sim.data.ware_index(id)]


func _adjust(sim: GameSim, kind: int, id: StringName, value: int) -> void:
	sim.queue(SimCommand.setting(kind, 0, id, value))
	sim.step()


## Berg rund um einen Knoten, der dafür passende Untergrund für ein Bergwerk.
func _mountain(sim: GameSim, center: int, radius: int) -> void:
	for node: int in sim.map.grid.nodes_in_radius(center, radius):
		for triangle: int in sim.map.grid.triangles_around(node):
			sim.map.set_terrain(triangle, WorldMap.Terrain.MOUNTAIN)
	sim.rules.update()


func _offset(sim: GameSim, offset: Vector2i) -> int:
	return sim.map.starts[0] + offset.y * sim.map.grid.width + offset.x
