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
var economy: Economy
var forest: Forest
var vision: Array[Vision] = []
## Dasselbe Verzeichnis wie transport.houses.all.
var buildings: Dictionary[int, Building]:
	get:
		return transport.houses.all
var tick: int = 0
var map_seed: int
var next_scout_id: int = SCOUT_ID_BASE

var _commands: Array[SimCommand] = []
var _events: Array[SimEvent] = []


static func new_game(game_data: GameData, seed_value: int, size: int, players: int) -> GameSim:
	var sim: GameSim = GameSim.new()
	sim.data = game_data
	sim.map_seed = seed_value
	sim.map = MapGenerator.generate(game_data, seed_value, size, players)
	for player: int in players:
		sim.vision.append(Vision.new(sim.map.grid))
		sim.vision[player].add_source(0, sim.map.starts[player], game_data.start_vision_radius)
	sim.claim_start_territory()
	sim.rules = BuildRules.new(sim.map, game_data)
	sim.rules.update()
	DepositPlacer.place(sim.rules, seed_value)
	sim.start_systems(players)
	sim.forest.schedule_all(0)
	sim.economy.wildlife.populate()
	for player: int in players:
		sim.economy.place_headquarters(sim.map.starts[player], player)
	sim.rules.update()
	return sim


## Knoten zwischen zwei Startplätzen gehören dem näheren.
func claim_start_territory() -> void:
	for player: int in map.starts.size():
		for node: int in map.grid.nodes_in_radius(map.starts[player], data.start_territory_radius):
			var holder: int = map.owner[node]
			if holder == WorldMap.NO_OWNER or map.grid.distance(node, map.starts[player]) < map.grid.distance(node, map.starts[holder]):
				map.set_owner(node, player)


## Verkehr, Wald und Wirtschaft auf einer fertigen Karte.
func start_systems(players: int) -> void:
	transport = Transport.new(RoadRules.new(rules), players)
	forest = Forest.new(map, data, map_seed)
	economy = Economy.new(transport, forest, map_seed)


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
	economy.step(tick)
	_report_losses()
	for notice: Economy.Notice in economy.notices:
		_announce(notice.player, notice.node, notice.text, notice.is_error)
	economy.notices.clear()
	forest.step(tick)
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
		SimCommand.Kind.SEND_GEOLOGIST:
			_send_geologist(command)
		SimCommand.Kind.SET_STOCK_LIMIT, SimCommand.Kind.SET_TOOL_TARGET, SimCommand.Kind.SET_SHARE:
			_change_setting(command)


func _send_geologist(command: SimCommand) -> void:
	var flag: RoadFlag = transport.network.flags.get(command.node)
	if flag == null or flag.player != command.player:
		_report(command, "Dafür ist eine eigene Flagge nötig", true)
		return
	var problem: String = economy.send_geologist(command.node, command.player)
	_report(command, "Ein Geologe ist unterwegs" if problem.is_empty() else problem, not problem.is_empty())


func _change_setting(command: SimCommand) -> void:
	var parts: PackedStringArray = String(command.building).split(":")
	var type: int = data.ware_index(StringName(parts[0]))
	if type < 0:
		return
	var settings: PlayerSettings = transport.houses.settings[command.player]
	match command.kind:
		SimCommand.Kind.SET_STOCK_LIMIT:
			settings.limits[type] = maxi(command.value, PlayerSettings.NO_LIMIT)
		SimCommand.Kind.SET_TOOL_TARGET:
			if data.wares[type].is_tool:
				settings.tool_targets[type] = clampi(command.value, 0, data.max_tool_target)
		SimCommand.Kind.SET_SHARE:
			var consumer: GameData.BuildingDef = data.buildings.get(StringName(parts[1])) if parts.size() == 2 else null
			if consumer != null and consumer.work != null and consumer.work.input_for(type) != null:
				settings.set_share(type, consumer.id, command.value)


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
	if def.headquarters:
		_report(command, "Es gibt nur ein Hauptquartier", true)
		return
	economy.place(def.id, command.node, command.player)
	_report(command, "%s: Bauplatz abgesteckt" % def.name, false)


func _demolish(command: SimCommand) -> void:
	if map.owner[command.node] != command.player:
		_report(command, BuildRules.REASON_TEXT[BuildRules.Reason.OUTSIDE_TERRITORY], true)
		return
	var house: int = _house_at(command.node)
	if house != 0 and data.buildings[buildings[house].type].headquarters:
		_report(command, "Das Hauptquartier kann nicht abgerissen werden", true)
		return
	match map.object_kind[command.node]:
		WorldMap.Obj.BUILDING, WorldMap.Obj.BUILDING_PART:
			var done: bool = buildings[house].phase == Building.Phase.DONE
			economy.remove(house)
			_report(command, "Gebäude abgerissen" if done else "Baustelle aufgehoben", false)
		WorldMap.Obj.FLAG:
			# Ohne Flagge verliert ein Gebäude seinen Anschluss und fällt mit.
			if house != 0:
				economy.remove(house)
			transport.remove_flag(command.node)
			_report(command, "Flagge entfernt", false)
		WorldMap.Obj.ROAD:
			transport.remove_road(map.object_ref[command.node])
			_report(command, "Straße abgerissen", false)
		WorldMap.Obj.FIELD:
			map.clear_object(command.node)
			_report(command, "Feld entfernt", false)
		_:
			_report(command, "Hier gibt es nichts abzureißen", true)


## Gebäude auf dem Knoten oder an der Flagge dort; 0 = keins.
func _house_at(node: int) -> int:
	match map.object_kind[node]:
		WorldMap.Obj.BUILDING, WorldMap.Obj.BUILDING_PART:
			return map.object_ref[node]
		WorldMap.Obj.FLAG:
			var behind: int = map.grid.neighbor(node, HexGrid.Dir.NW)
			if map.object_kind[behind] == WorldMap.Obj.BUILDING:
				return map.object_ref[behind]
	return 0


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


func to_dict() -> Dictionary:
	var vision_list: Array[Dictionary] = []
	for entry: Vision in vision:
		vision_list.append(entry.to_dict())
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
		"deposit": map.deposit,
		"growth_tick": map.growth_tick,
		"owner": map.owner,
		"starts": map.starts,
		"vision": vision_list,
		"next_scout_id": next_scout_id,
		"commands": command_list,
		"transport": transport.to_dict(),
		"economy": economy.to_dict(),
	}


static func from_dict(game_data: GameData, source: Dictionary) -> GameSim:
	var sim: GameSim = GameSim.new()
	sim.data = game_data
	sim.tick = source["tick"]
	sim.map_seed = source["seed"]
	sim.next_scout_id = source["next_scout_id"]
	var world: WorldMap = WorldMap.new(source["width"], source["height"])
	world.heights = source["heights"]
	world.terrain = source["terrain"]
	world.object_kind = source["object_kind"]
	world.object_data = source["object_data"]
	world.object_ref = source["object_ref"]
	world.deposit = source["deposit"]
	world.growth_tick = source["growth_tick"]
	world.owner = source["owner"]
	world.starts = source["starts"]
	sim.map = world
	for entry: Dictionary in source["vision"]:
		sim.vision.append(Vision.from_dict(world.grid, entry))
	for entry: Array in source["commands"]:
		sim._commands.append(SimCommand.from_array(entry))
	sim.rules = BuildRules.new(world, game_data)
	sim.transport = Transport.from_dict(RoadRules.new(sim.rules), source["transport"])
	sim.forest = Forest.new(world, game_data, sim.map_seed)
	sim.forest.restore()
	sim.economy = Economy.new(sim.transport, sim.forest, sim.map_seed)
	sim.economy.restore(source["economy"])
	return sim


## Für Spielstände aus der Zeit vor dem Hauptquartier: Es entsteht auf dem
## nächsten freien Bauplatz, sonst wird der Startplatz dafür geräumt.
func add_missing_headquarters() -> void:
	for player: int in player_count():
		if transport.houses.has_storage(player):
			continue
		var place: int = _free_site(player)
		if place == HexGrid.NONE:
			place = map.starts[player]
			for node: int in map.grid.nodes_in_radius(place, 2):
				_clear_site(node)
			rules.update()
		economy.place_headquarters(place, player)
		rules.update()


func _free_site(player: int) -> int:
	for radius: int in data.start_territory_radius:
		for node: int in map.grid.ring(map.starts[player], radius):
			if rules.check_building(node, player, BuildRules.BuildClass.LARGE) == BuildRules.Reason.OK:
				return node
	return HexGrid.NONE


func _clear_site(node: int) -> void:
	if _house_at(node) != 0:
		economy.remove(_house_at(node))
	match map.object_kind[node]:
		WorldMap.Obj.FLAG:
			transport.remove_flag(node)
		WorldMap.Obj.ROAD:
			transport.remove_road(map.object_ref[node])
	map.clear_object(node)


## Prüfsumme über den gesamten Spielzustand.
func checksum() -> String:
	var hashing: HashingContext = HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(var_to_bytes(to_dict()))
	hashing.update(rules.classes)
	return hashing.finish().hex_encode()
