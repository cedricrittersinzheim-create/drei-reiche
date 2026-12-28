class_name GameSim
extends RefCounted
## Die vollständige Partie. Läuft ohne Szenenbaum und ohne Grafik.
## Gleicher Startwert und gleiche Befehle in gleichen Takten ergeben
## denselben Zustand; checksum() macht das prüfbar.

## Ereignisse für die Oberfläche; gehören nicht zum Spielzustand.
class SimEvent:
	extends RefCounted
	var player: int
	var node: int
	var text: String
	var is_error: bool


const MAX_PENDING_EVENTS: int = 200
## Kennungen für Entwickler-Späher liegen außerhalb der Gebäudekennungen.
const SCOUT_ID_BASE: int = 1 << 30

var data: GameData
var map: WorldMap
var rules: BuildRules
var transport: Transport
var vision: Array[Vision] = []
var buildings: Dictionary[int, Building] = {}
var tick: int = 0
var map_seed: int
var next_building_id: int = 1
var next_scout_id: int = SCOUT_ID_BASE

var _commands: Array[SimCommand] = []
var _events: Array[SimEvent] = []
## Takt -> Bäume, die dann eine Stufe wachsen.
var _growth: Dictionary[int, PackedInt32Array] = {}


static func new_game(game_data: GameData, seed_value: int, size: int, players: int) -> GameSim:
	var sim: GameSim = GameSim.new()
	sim.data = game_data
	sim.map_seed = seed_value
	sim.map = MapGenerator.generate(game_data, seed_value, size, players)
	for player: int in players:
		sim.vision.append(Vision.new(sim.map.grid))
		sim.vision[player].add_source(0, sim.map.starts[player], game_data.start_vision_radius)
		for node: int in sim.map.grid.nodes_in_radius(sim.map.starts[player], game_data.start_territory_radius):
			sim.map.set_owner(node, player)
	for node: int in sim.map.grid.count:
		if sim.map.object_kind[node] == WorldMap.Obj.TREE:
			sim._schedule_growth(node)
	sim.rules = BuildRules.new(sim.map, game_data)
	sim.transport = Transport.new(RoadRules.new(sim.rules), players)
	return sim


func player_count() -> int:
	return vision.size()


## Befehle wirken erst beim nächsten Takt, in der Reihenfolge ihres Eingangs.
func queue(command: SimCommand) -> void:
	_commands.append(command)


func step() -> void:
	tick += 1
	var pending: Array[SimCommand] = _commands
	_commands = []
	for command: SimCommand in pending:
		_execute(command)
		rules.update()
	transport.step(tick)
	_report_losses()
	_grow_trees()
	rules.update()


## Übergibt aufgelaufene Ereignisse und leert die Liste.
func take_events() -> Array[SimEvent]:
	var result: Array[SimEvent] = _events
	_events = []
	return result


func _execute(command: SimCommand) -> void:
	if command.player < 0 or command.player >= player_count() or not map.grid.is_valid(command.node):
		return
	match command.kind:
		SimCommand.Kind.PLACE_FLAG:
			var reason: int = rules.check_flag(command.node, command.player)
			if reason == BuildRules.Reason.OK:
				transport.put_flag(command.node, command.player)
			else:
				_report(command, BuildRules.REASON_TEXT[reason], true)
		SimCommand.Kind.PLACE_BUILDING:
			_place_building(command)
		SimCommand.Kind.DEMOLISH:
			_demolish(command)
		SimCommand.Kind.DEV_ADD_SCOUT:
			vision[command.player].add_source(next_scout_id, command.node, data.scout_vision_radius)
			next_scout_id += 1
		SimCommand.Kind.DEV_REMOVE_SCOUTS:
			for id: int in vision[command.player].sources.keys():
				if id >= SCOUT_ID_BASE:
					vision[command.player].remove_source(id)
		SimCommand.Kind.BUILD_ROAD:
			_build_road(command)
		SimCommand.Kind.SET_TRANSPORT_RANK:
			var type: int = data.ware_index(command.building)
			if type >= 0:
				transport.set_rank(command.player, type, command.value)
		SimCommand.Kind.DEV_SET_SOURCE, SimCommand.Kind.DEV_SET_SINK, SimCommand.Kind.DEV_CLEAR_DEPOT:
			_set_depot(command)


func _build_road(command: SimCommand) -> void:
	var reason: int = transport.rules.check_path(command.path, command.player)
	if reason == BuildRules.Reason.OK:
		transport.build_road(command.path, command.player, command.value == 1)
	else:
		_report(command, BuildRules.REASON_TEXT[reason], true)


func _set_depot(command: SimCommand) -> void:
	var flag: RoadFlag = transport.network.flags.get(command.node)
	if flag == null or flag.player != command.player:
		_report(command, "Dafür ist eine eigene Flagge nötig", true)
		return
	match command.kind:
		SimCommand.Kind.DEV_SET_SOURCE:
			var type: int = data.ware_index(command.building)
			if type < 0:
				_report(command, "Unbekannte Ware", true)
				return
			transport.set_depot(command.node, RoadFlag.Depot.SOURCE, type, tick)
			_report(command, "Testquelle: %s" % data.wares[type].name, false)
		SimCommand.Kind.DEV_SET_SINK:
			transport.set_depot(command.node, RoadFlag.Depot.SINK, 0, tick)
			_report(command, "Testabnehmer nimmt alle Waren an", false)
		_:
			transport.set_depot(command.node, RoadFlag.Depot.NONE, 0, tick)


func _report_losses() -> void:
	if transport.fresh_losses.is_empty():
		return
	for player: int in player_count():
		var count: int = 0
		var node: int = 0
		for loss: Vector2i in transport.fresh_losses:
			if loss.x == player:
				count += 1
				node = loss.y
		if count > 0:
			_announce(player, node, "Eine Ware ist verloren gegangen" if count == 1 else "%d Waren sind verloren gegangen" % count, true)
	transport.fresh_losses.clear()


func _place_building(command: SimCommand) -> void:
	if not data.buildings.has(command.building):
		_report(command, "Unbekanntes Gebäude", true)
		return
	var def: GameData.BuildingDef = data.buildings[command.building]
	var reason: int = rules.check_building(command.node, command.player, def.size)
	if reason != BuildRules.Reason.OK:
		_report(command, BuildRules.REASON_TEXT[reason], true)
		return
	var building: Building = Building.create(next_building_id, def.id, command.node, command.player)
	next_building_id += 1
	buildings[building.id] = building
	var entrance: int = map.grid.neighbor(command.node, HexGrid.Dir.SE)
	if map.object_kind[entrance] != WorldMap.Obj.FLAG:
		transport.put_flag(entrance, command.player)
	map.set_object(command.node, WorldMap.Obj.BUILDING, 0, building.id)
	for part: int in rules.footprint(command.node, def.size):
		map.set_object(part, WorldMap.Obj.BUILDING_PART, 0, building.id)
	_report(command, "%s: Bauplatz abgesteckt" % def.name, false)


func _demolish(command: SimCommand) -> void:
	if map.owner[command.node] != command.player:
		_report(command, BuildRules.REASON_TEXT[BuildRules.Reason.OUTSIDE_TERRITORY], true)
		return
	match map.object_kind[command.node]:
		WorldMap.Obj.BUILDING, WorldMap.Obj.BUILDING_PART:
			_remove_building(map.object_ref[command.node])
			_report(command, "Baustelle aufgehoben", false)
		WorldMap.Obj.FLAG:
			# Ohne Flagge verliert ein Gebäude seinen Anschluss und fällt mit.
			var house: int = map.grid.neighbor(command.node, HexGrid.Dir.NW)
			if map.object_kind[house] == WorldMap.Obj.BUILDING:
				_remove_building(map.object_ref[house])
			transport.remove_flag(command.node)
			_report(command, "Flagge entfernt", false)
		WorldMap.Obj.ROAD:
			transport.remove_road(map.object_ref[command.node])
			_report(command, "Straße abgerissen", false)
		_:
			_report(command, "Hier gibt es nichts abzureißen", true)


func _remove_building(id: int) -> void:
	var building: Building = buildings[id]
	buildings.erase(id)
	map.clear_object(building.node)
	for part: int in rules.footprint(building.node, data.buildings[building.type].size):
		map.clear_object(part)


func _report(command: SimCommand, text: String, is_error: bool) -> void:
	_announce(command.player, command.node, text, is_error)


func _announce(player: int, node: int, text: String, is_error: bool) -> void:
	var event: SimEvent = SimEvent.new()
	event.player = player
	event.node = node
	event.text = text
	event.is_error = is_error
	_events.append(event)
	if _events.size() > MAX_PENDING_EVENTS:
		_events.pop_front()


## Die Wartezeit hängt nur von Knoten und Takt ab, nicht von der Reihenfolge.
func _schedule_growth(node: int) -> void:
	if map.tree_stage(node) >= data.tree_stages - 1:
		return
	var spread: int = data.tree_growth_max - data.tree_growth_min + 1
	var due: int = tick + data.tree_growth_min + SimRng.hash3(map_seed, node, tick) % spread
	map.growth_tick[node] = due
	_enqueue_growth(node, due)


func _enqueue_growth(node: int, due: int) -> void:
	if not _growth.has(due):
		_growth[due] = PackedInt32Array()
	_growth[due].append(node)


func _grow_trees() -> void:
	if not _growth.has(tick):
		return
	for node: int in _growth[tick]:
		# Der Baum kann inzwischen gefällt oder ersetzt worden sein.
		if map.object_kind[node] != WorldMap.Obj.TREE or map.growth_tick[node] != tick:
			continue
		map.set_object(node, WorldMap.Obj.TREE, map.object_data[node] + 16)
		_schedule_growth(node)
	_growth.erase(tick)


func to_dict() -> Dictionary:
	var vision_list: Array[Dictionary] = []
	for entry: Vision in vision:
		vision_list.append(entry.to_dict())
	var building_list: Array[Array] = []
	for building: Building in buildings.values():
		building_list.append(building.to_array())
	var command_list: Array[Array] = []
	for command: SimCommand in _commands:
		command_list.append(command.to_array())
	return {
		"tick": tick,
		"seed": map_seed,
		"width": map.grid.width,
		"height": map.grid.height,
		"heights": map.heights,
		"terrain": map.terrain,
		"object_kind": map.object_kind,
		"object_data": map.object_data,
		"object_ref": map.object_ref,
		"growth_tick": map.growth_tick,
		"owner": map.owner,
		"starts": map.starts,
		"vision": vision_list,
		"buildings": building_list,
		"next_building_id": next_building_id,
		"next_scout_id": next_scout_id,
		"commands": command_list,
		"transport": transport.to_dict(),
	}


static func from_dict(game_data: GameData, source: Dictionary) -> GameSim:
	var sim: GameSim = GameSim.new()
	sim.data = game_data
	sim.tick = source["tick"]
	sim.map_seed = source["seed"]
	sim.next_building_id = source["next_building_id"]
	sim.next_scout_id = source["next_scout_id"]
	var world: WorldMap = WorldMap.new(source["width"], source["height"])
	world.heights = source["heights"]
	world.terrain = source["terrain"]
	world.object_kind = source["object_kind"]
	world.object_data = source["object_data"]
	world.object_ref = source["object_ref"]
	world.growth_tick = source["growth_tick"]
	world.owner = source["owner"]
	world.starts = source["starts"]
	sim.map = world
	for entry: Dictionary in source["vision"]:
		sim.vision.append(Vision.from_dict(world.grid, entry))
	for entry: Array in source["buildings"]:
		var building: Building = Building.from_array(entry)
		sim.buildings[building.id] = building
	for entry: Array in source["commands"]:
		sim._commands.append(SimCommand.from_array(entry))
	for node: int in world.grid.count:
		if world.growth_tick[node] > 0:
			sim._enqueue_growth(node, world.growth_tick[node])
	sim.rules = BuildRules.new(world, game_data)
	sim.transport = Transport.from_dict(RoadRules.new(sim.rules), source["transport"])
	return sim


## Prüfsumme über den gesamten Spielzustand.
func checksum() -> String:
	var hashing: HashingContext = HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(var_to_bytes(to_dict()))
	hashing.update(rules.classes)
	return hashing.finish().hex_encode()
