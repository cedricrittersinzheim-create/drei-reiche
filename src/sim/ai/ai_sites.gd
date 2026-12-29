class_name AiSites
extends RefCounted
## Sucht für einen Computergegner Bauplätze und Straßen. Bewertet nur, was der
## Spieler sehen kann; Vorkommen im Berg verraten allein die Schilder seiner Geologen.


class Plan:
	extends RefCounted
	var id: StringName
	var node: int
	## Straße von einer Flagge im Netz bis vor die Tür; leer, wenn schon Anschluss besteht.
	var road: PackedInt32Array = PackedInt32Array()


## Länger wird keine Straße, und so viele Knoten untersucht eine Suche höchstens.
const LONGEST_ROAD: int = 18
const PATH_LIMIT: int = 400
const SHORTCUT_LIMIT: int = 120
## Nähe zu gleichartigen Betrieben, die sich gegenseitig stören.
const CROWD_RADIUS: int = 6
const MIN_ROCKS: int = 3
const MIN_WATER: int = 6
const MIN_FIELDS: int = 10
const MIN_LAND: int = 10
## Wenige Stichproben, damit der Geologe nicht immer denselben Berg absucht.
const PROSPECT_SAMPLES: int = 6
## Von fremdem Land genügt jeder soundsovielte Knoten.
const LAND_STRIDE: int = 5
const POST_SAMPLES: int = 12
const MIN_ROCKFACE: int = 8
## Ab dieser Entfernung zu einem Gegner zählt Stärke mehr als Fläche.
const FRONT_DISTANCE: int = 24
const LARGE_SITE_VALUE: int = 12
const MIXED: int = 255

var player: int

var _sim: GameSim
var _map: WorldMap
var _grid: HexGrid
var _data: GameData
var _houses: Houses
var _people: GameData.PeopleDef
## Untergrund rings um jeden Knoten, wenn er einheitlich ist, sonst MIXED.
## Das Gelände ändert sich im Spiel nicht.
var _ground: PackedByteArray = PackedByteArray()
var _land: PackedInt32Array = PackedInt32Array()
var _land_version: int = -1
var _supply: PackedInt32Array = PackedInt32Array()
var _supply_tick: int = -1


func _init(sim: GameSim, for_player: int) -> void:
	_sim = sim
	player = for_player
	_map = sim.map
	_grid = sim.map.grid
	_data = sim.data
	_houses = sim.transport.houses
	_people = _houses.people_of(player)
	_ground.resize(_grid.count)
	for node: int in _grid.count:
		var kind: int = _map.terrain[node * 2]
		_ground[node] = kind if _map.is_surrounded_by(node, kind) else MIXED


## Eigenes Land, aufsteigend nach Knoten.
func land() -> PackedInt32Array:
	if _land_version != _sim.territory.version:
		_land_version = _sim.territory.version
		_land = PackedInt32Array()
		for node: int in _grid.count:
			if _map.owner[node] == player:
				_land.append(node)
	return _land


func hub() -> int:
	var store: Building = _houses.main_storage(player)
	return HexGrid.NONE if store == null else _houses.flag_of(store)


func own_houses() -> Array[Building]:
	var result: Array[Building] = []
	for building: Building in _sim.buildings.values():
		if building.player == player:
			result.append(building)
	return result


## Gegnerische Militärgebäude, von denen der Spieler weiß. Außer Sicht gilt,
## was er zuletzt gesehen hat.
func known_enemies() -> Array[Building]:
	var sight: Vision = _sim.vision[player]
	var result: Array[Building] = []
	for building: Building in _sim.buildings.values():
		if building.player == player or not building.holds_land:
			continue
		if sight.sees(building.node) or (sight.known_kind[building.node] == WorldMap.Obj.BUILDING and sight.known_look[building.node] & 64 != 0):
			result.append(building)
	return result


#region Betriebe


## Bester Platz für einen Betrieb oder ein Lager, samt Straße; null, wenn keiner taugt.
func find(id: StringName, rng: SimRng) -> Plan:
	var def: GameData.BuildingDef = _people.buildings[id]
	var houses: Array[Building] = own_houses()
	var ranked: Array[Vector2i] = []
	for node: int in _sample(_open_sites(def), rng):
		var value: int = _value(node, def, houses)
		if value < 0:
			continue
		if not def.storage:
			value -= _storage_distance(node, houses) * 2
		if def.size < BuildRules.BuildClass.LARGE and _sim.rules.classes[node] >= BuildRules.BuildClass.LARGE and _sim.rules.classes[node] != BuildRules.BuildClass.MINE:
			value -= LARGE_SITE_VALUE
		ranked.append(Vector2i(-value, node))
	return _first_reachable(id, ranked)


func _open_sites(def: GameData.BuildingDef) -> PackedInt32Array:
	var found: PackedInt32Array = PackedInt32Array()
	var vein: Dictionary[int, bool] = {}
	if def.work != null and def.work.deposit != 0:
		for sign: Geology.Sign in _sim.economy.geology.signs.values():
			if sign.player == player and sign.kind == def.work.deposit and sign.level > 0:
				for node: int in _grid.nodes_in_radius(sign.node, 1):
					vein[node] = true
	for node: int in land():
		if def.coast and _sim.shipping.routes.anchor_of(node) == HexGrid.NONE:
			continue
		if BuildRules.class_allows(_sim.rules.classes[node], def.size) and (def.size != BuildRules.BuildClass.MINE or vein.has(node)):
			found.append(node)
	return found


## Zeigt ein Schild eine Ader, an der noch ein Bergwerk Platz hat?
func has_vein(kind: int) -> bool:
	for sign: Geology.Sign in _sim.economy.geology.signs.values():
		if sign.player != player or sign.kind != kind or sign.level == 0:
			continue
		for node: int in _grid.nodes_in_radius(sign.node, 1):
			if _map.owner[node] == player and BuildRules.class_allows(_sim.rules.classes[node], BuildRules.BuildClass.MINE):
				return true
	return false


## Zufällige Auswahl, damit eine Suche nie lange dauert.
func _sample(nodes: PackedInt32Array, rng: SimRng, count: int = _data.ai.samples) -> PackedInt32Array:
	if nodes.size() <= count:
		return nodes
	for i: int in count:
		var other: int = rng.between(i, nodes.size() - 1)
		var node: int = nodes[i]
		nodes[i] = nodes[other]
		nodes[other] = node
	return nodes.slice(0, count)


## Eignung in etwa von 0 bis 100; -1 = untauglich.
func _value(node: int, def: GameData.BuildingDef, houses: Array[Building]) -> int:
	if def.storage:
		return mini(100, _storage_distance(node, houses) * 5)
	var work: GameData.WorkDef = def.work
	var rivals: int = 0
	var partners: int = 0
	for building: Building in houses:
		if _grid.distance(building.node, node) > CROWD_RADIUS or _houses.def_of(building).work == null:
			continue
		var action: String = _houses.def_of(building).work.action
		if action == work.action:
			rivals += 1
		elif (action == "plant" and work.action == "fell") or (action == "fell" and work.action == "plant"):
			partners += 1
	match work.action:
		"fell":
			var trees: int = _count(node, work.radius, WorldMap.Obj.TREE)
			return -1 if trees < 3 and partners == 0 else mini(trees * 3, 60) + partners * 30 - rivals * 25
		"plant":
			return mini(_count(node, work.radius, WorldMap.Obj.NONE), 60) + partners * 30 - rivals * 20
		"quarry":
			var rocks: int = _count(node, work.radius, WorldMap.Obj.ROCK)
			return -1 if rocks < MIN_ROCKS else mini(rocks * 8, 100)
		"fish":
			var water: int = _water(node, work.radius)
			return -1 if water < MIN_WATER else mini(water * 2, 80) - rivals * 30
		"hunt":
			return 50 - rivals * 40
		"farm":
			var ground: int = _fields(node, work.radius)
			return -1 if ground < MIN_FIELDS else ground * 3 - rivals * 15
		"mine":
			var found: int = 0
			for near: int in _grid.nodes_in_radius(node, work.radius):
				var sign: Geology.Sign = _sim.economy.geology.signs.get(near)
				if sign != null and sign.player == player and sign.kind == work.deposit:
					found += sign.level
			return -1 if found == 0 else mini(found * 12, 100)
	return 60


func _count(center: int, radius: int, kind: int) -> int:
	var total: int = 0
	for node: int in _grid.nodes_in_radius(center, radius):
		if _map.object_kind[node] == kind:
			total += 1
	return total


func _water(center: int, radius: int) -> int:
	var total: int = 0
	for node: int in _grid.nodes_in_radius(center, radius):
		if _ground[node] == WorldMap.Terrain.WATER:
			total += 1
	return total


## Platz für Felder samt den schon bestellten rings um einen Bauernhof.
func farmland(center: int) -> int:
	var radius: int = _people.buildings[&"bauernhof"].work.radius
	return _fields(center, radius) + _count(center, radius, WorldMap.Obj.FIELD)


func _fields(center: int, radius: int) -> int:
	var total: int = 0
	for node: int in _grid.nodes_in_radius(center, radius):
		if _map.object_kind[node] == WorldMap.Obj.NONE and _map.owner[node] == player and _ground[node] == WorldMap.Terrain.MEADOW:
			total += 1
	return total


func _storage_distance(node: int, houses: Array[Building]) -> int:
	var least: int = 1000
	for building: Building in houses:
		if _houses.def_of(building).storage:
			least = mini(least, _grid.distance(building.node, node))
	return least


#endregion
#region Militär


## Platz für das nächste Militärgebäude: viel neues Land, gern Berge, zum Gegner hin.
## Liefert auch den Typ, passend zum Vorrat. null = kein Zugewinn möglich.
func find_post(rng: SimRng, stock: Dictionary[StringName, int]) -> Plan:
	var hostile: PackedInt32Array = _hostile_nodes()
	var sites: PackedInt32Array = _outer_sites()
	var ranked: Array[Vector2i] = []
	var near_front: Dictionary[int, bool] = {}
	for node: int in _sample(sites, rng, POST_SAMPLES):
		if _sim.check_placement(node, player, &"militaer_1") != BuildRules.Reason.OK:
			continue
		var gain: int = _new_land(node)
		var front: int = 1000
		for enemy: int in hostile:
			front = mini(front, _grid.distance(enemy, node))
		if front <= FRONT_DISTANCE:
			near_front[node] = true
			gain += (FRONT_DISTANCE - front) * 2 + MIN_LAND + _sim.rules.classes[node] * 10
		if gain >= MIN_LAND:
			ranked.append(Vector2i(-gain, node))
	var plan: Plan = _first_reachable(&"militaer_1", ranked)
	if plan != null:
		plan.id = _post_type(plan.node, near_front.has(plan.node), stock)
	return plan


## Bekannte Gebäude der Gegner. Ist keins zu sehen, etwa jenseits einer Meerenge,
## zeigt fremdes Land, wo die Front liegt.
func _hostile_nodes() -> PackedInt32Array:
	var result: PackedInt32Array = PackedInt32Array()
	for enemy: Building in known_enemies():
		result.append(enemy.node)
	if result.is_empty():
		var sight: Vision = _sim.vision[player]
		for node: int in range(0, _grid.count, LAND_STRIDE):
			var holder: int = _map.owner[node] if sight.sees(node) else sight.known_owner[node]
			if holder != WorldMap.NO_OWNER and holder != player:
				result.append(node)
	return result


## Bauplätze, die weit von den eigenen Militärgebäuden liegen, also am Rand.
func _outer_sites() -> PackedInt32Array:
	var holders: PackedInt32Array = PackedInt32Array()
	for building: Building in own_houses():
		if building.holds_land or _houses.def_of(building).military != null:
			holders.append(building.node)
	var ranked: Array[Vector2i] = []
	for node: int in land():
		if not BuildRules.class_allows(_sim.rules.classes[node], BuildRules.BuildClass.SMALL):
			continue
		var least: int = 1000
		for holder: int in holders:
			least = mini(least, _grid.distance(holder, node))
			if least < _data.military_spacing:
				break
		if least >= _data.military_spacing:
			ranked.append(Vector2i(-least, node))
	ranked.sort()
	var result: PackedInt32Array = PackedInt32Array()
	for entry: Vector2i in ranked.slice(0, _data.ai.samples * 3):
		result.append(entry.y)
	return result


## Wie viel Land käme hinzu? Stichprobe auf drei Ringen.
func _new_land(node: int) -> int:
	var sight: Vision = _sim.vision[player]
	var gain: int = 0
	for radius: int in [4, 6, 8]:
		for near: int in _grid.ring(node, radius):
			if _map.owner[near] == WorldMap.NO_OWNER and sight.explored[near] == 1 and _ground[near] != WorldMap.Terrain.WATER:
				gain += 2 if _ground[near] == WorldMap.Terrain.MOUNTAIN else 1
	return gain


## stock: was nach Abzug aller Baustellen je Baustoff übrig ist.
static func affords(def: GameData.BuildingDef, stock: Dictionary[StringName, int]) -> bool:
	for id: StringName in def.cost:
		if stock.get(id, 0) < def.cost[id]:
			return false
	return true


## An der Front das größte Haus, das passt und bezahlbar ist, sonst ein kleines.
func _post_type(node: int, at_front: bool, stock: Dictionary[StringName, int]) -> StringName:
	var best: StringName = &"militaer_1"
	for def: GameData.BuildingDef in _people.buildings.values():
		if def.military == null or not affords(def, stock) or _sim.check_placement(node, player, def.id) != BuildRules.Reason.OK:
			continue
		if not at_front and def.size > BuildRules.BuildClass.SMALL:
			continue
		if def.military.radius > _people.buildings[best].military.radius:
			best = def.id
	return best


#endregion
#region Straßen


func _first_reachable(id: StringName, ranked: Array[Vector2i]) -> Plan:
	ranked.sort()
	var flags: Dictionary[int, int] = network_flags()
	var size: int = _people.buildings[id].size
	for entry: Vector2i in ranked.slice(0, _data.ai.finalists):
		var plan: Plan = Plan.new()
		plan.id = id
		plan.node = entry.y
		var door: int = _grid.neighbor(entry.y, HexGrid.Dir.SE)
		if is_connected_flag(door):
			return plan
		var blocked: PackedInt32Array = _sim.rules.footprint(entry.y, size)
		blocked.append(entry.y)
		plan.road = _road_to(door, flags, blocked)
		if not plan.road.is_empty():
			return plan
	return null


func is_connected_flag(node: int) -> bool:
	return _sim.transport.network.flags.has(node) and _supply_ticks(node, supply_flags()) >= 0


## Von hier kommt Nachschub: Hauptlager und Häfen, auch auf anderen Inseln.
func supply_flags() -> PackedInt32Array:
	if _supply_tick == _sim.tick:
		return _supply
	_supply_tick = _sim.tick
	_supply = PackedInt32Array()
	if hub() != HexGrid.NONE:
		_supply.append(hub())
	for harbor: Building in _houses.harbors(player):
		if _houses.flag_of(harbor) not in _supply:
			_supply.append(_houses.flag_of(harbor))
	return _supply


## Militärgebäude im Hinterland, an dem die wenigsten Betriebe allein hängen.
## null, wenn es bei jedem mehr als max_loss wären.
func spare_post(max_loss: int = 0) -> Building:
	var best: Building = null
	var least: int = max_loss + 1
	var holders: Array[Building] = own_houses().filter(func(building: Building) -> bool: return building.holds_land)
	for post: Building in holders:
		if _houses.def_of(post).military == null or post.besieger != 0 or _sim.military.is_at_border(post):
			continue
		var loss: int = 0
		for building: Building in own_houses():
			if building == post or building.holds_land or _grid.distance(building.node, post.node) > _houses.land_radius(post) + 1:
				continue
			# Auch Flagge und Nachbarn müssen auf eigenem Land bleiben.
			if not holders.any(func(other: Building) -> bool:
				return other != post and _grid.distance(building.node, other.node) < _houses.land_radius(other)):
				loss += 1
		if loss < least:
			least = loss
			best = post
	return best


func _supply_ticks(node: int, sources: PackedInt32Array) -> int:
	var least: int = -1
	for source: int in sources:
		var ticks: int = _sim.transport.network.ticks_between(node, source)
		if ticks >= 0 and (least < 0 or ticks < least):
			least = ticks
	return least


## Alle Flaggen mit Nachschub und die Gehzeit zu dessen nächster Quelle.
func network_flags() -> Dictionary[int, int]:
	var sources: PackedInt32Array = supply_flags()
	var result: Dictionary[int, int] = {}
	var network: RoadNetwork = _sim.transport.network
	for flag: RoadFlag in network.flags.values():
		if flag.player == player:
			var ticks: int = _supply_ticks(flag.node, sources)
			if ticks >= 0:
				result[flag.node] = ticks
	return result


## Straße von einer Flagge im Netz zu einem Knoten; leer, wenn keine sinnvolle möglich ist.
func road_to(door: int) -> PackedInt32Array:
	return _road_to(door, network_flags(), PackedInt32Array())


func _road_to(door: int, flags: Dictionary[int, int], blocked: PackedInt32Array) -> PackedInt32Array:
	return _checked(_sim.transport.rules.find_connection(door, flags, player, blocked, PATH_LIMIT))


func shortcut(from: int, to: int) -> PackedInt32Array:
	return _checked(_sim.transport.rules.find_connection(to, {from: 0}, player, PackedInt32Array(), SHORTCUT_LIMIT))


func _checked(path: PackedInt32Array) -> PackedInt32Array:
	if path.size() > LONGEST_ROAD or _sim.transport.rules.check_path(path, player) != BuildRules.Reason.OK:
		return PackedInt32Array()
	return path


#endregion
#region Geologen


## Flagge im Netz mit viel unerforschtem Berg ringsum oder NONE.
func prospect_flag(rng: SimRng) -> int:
	var flags: PackedInt32Array = PackedInt32Array()
	flags.append_array(network_flags().keys())
	return _best_rockface(_sample(flags, rng, PROSPECT_SAMPLES))


## Straße zu einer neuen Flagge am Berg; leer, wenn kein lohnender Ort erreichbar ist.
func prospect_road(rng: SimRng) -> PackedInt32Array:
	var spots: PackedInt32Array = PackedInt32Array()
	for node: int in land():
		if _sim.rules.classes[node] != BuildRules.BuildClass.NONE:
			spots.append(node)
	var spot: int = _best_rockface(_sample(spots, rng, PROSPECT_SAMPLES))
	return PackedInt32Array() if spot == HexGrid.NONE else road_to(spot)


func _best_rockface(nodes: PackedInt32Array) -> int:
	var best: int = HexGrid.NONE
	var most: int = MIN_ROCKFACE - 1
	for node: int in nodes:
		var open: int = 0
		for near: int in _grid.nodes_in_radius(node, _data.geologist_radius):
			if _ground[near] == WorldMap.Terrain.MOUNTAIN and _map.owner[near] == player and _sim.economy.geology.is_open(near, player):
				open += 1
		if open > most:
			best = node
			most = open
	return best


#endregion
