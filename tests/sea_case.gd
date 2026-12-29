class_name SeaCase
extends EconomyCase
## Zwei Küsten mit Meer dazwischen: links das eigene Reich, rechts auf Wunsch
## ein zweites. Beide Ufer sind flach.

const WIDTH: int = 60
const ROW: int = 30
const SHORE: int = 22
const FAR_SHORE: int = 34


## rival: Im Osten steht ein zweites Reich, sonst ist das Land dort frei.
func _two_coasts(rival: bool = false) -> GameSim:
	var sim: GameSim = flat_sim(WIDTH)
	var grid: HexGrid = sim.map.grid
	for node: int in grid.count:
		if node % WIDTH > SHORE and node % WIDTH < FAR_SHORE:
			sim.map.heights[node] = sim.data.sea_level - 2
	for triangle: int in grid.count * 2:
		# Wie der Kartengenerator: Was über den Rand ragt, ist Wasser.
		if grid.triangle_nodes(triangle).is_empty():
			sim.map.terrain[triangle] = WorldMap.Terrain.WATER
		for node: int in grid.triangle_nodes(triangle):
			if sim.map.heights[node] < sim.data.sea_level:
				sim.map.terrain[triangle] = WorldMap.Terrain.WATER
	sim.map.owner.fill(WorldMap.NO_OWNER)
	sim.map.starts = PackedInt32Array([grid.index(11, ROW)])
	if rival:
		sim.map.starts.append(grid.index(46, ROW))
		sim.vision.append(Vision.new(grid))
	sim.rules = BuildRules.new(sim.map, sim.data)
	sim.start_systems(sim.map.starts.size())
	for player: int in sim.map.starts.size():
		sim.place_headquarters(sim.map.starts[player], player)
	sim.rules.recompute_all()
	return sim


## Fertiger Hafen am eigenen Ufer mit Straße zum Hauptquartier und Lagerarbeiter.
func _home_harbor(sim: GameSim, ships: int) -> Building:
	var harbor: Building = _ready_house(sim, &"hafen", Vector2i(SHORE - 2 - 11, 0))
	for i: int in ships:
		sim.shipping.add_ship(0, sim.shipping.routes.anchor_of(harbor.node))
	_run(sim, 1)
	return harbor


## Fertiger Hafen am anderen Ufer, der Land hält, ohne dass eine Fahrt nötig war.
func _far_harbor(sim: GameSim, row: int = ROW) -> Building:
	var node: int = sim.map.grid.index(FAR_SHORE + 2, row)
	check(sim.rules.check_building(node, WorldMap.NO_OWNER, BuildRules.BuildClass.HARBOR) == BuildRules.Reason.OK, "Freier Hafenplatz drüben")
	var harbor: Building = sim.economy.place(&"hafen", node, 0)
	harbor.phase = Building.Phase.DONE
	sim.territory.claim(harbor)
	sim.rules.update()
	sim.transport.sites_changed()
	return harbor


## Speichert, lädt und vergleicht den weiteren Verlauf.
func _check_reload(sim: GameSim, label: String, ticks: int = 200) -> void:
	var copy: SaveGame.LoadResult = SaveGame.decode(sim.data, SaveGame.encode(sim))
	check_eq(copy.error, "", label)
	check_eq(copy.sim.checksum(), sim.checksum(), label + ": gleich nach dem Laden")
	var twin: SaveGame.LoadResult = SaveGame.decode(sim.data, SaveGame.encode(sim))
	_run(copy.sim, ticks)
	_run(twin.sim, ticks)
	check_eq(copy.sim.checksum(), twin.sim.checksum(), label + ": gleicher Verlauf")
