class_name Military
extends RefCounted
## Soldaten: Ausbildung, Besatzungen, Beförderung, Angriff und Zweikampf.
## Der Spieler gibt nur Vorgaben und Angriffsziele; wer geht, entscheidet sich hier.
##
## Vor jedem Tor kämpft immer nur ein Paar. Fällt der Angreifer, rückt der
## nächste Wartende nach; ist das Haus leer, stürmt der Sieger hinein.

const PLAN_INTERVAL: int = 10
## Nur jede wievielte Planung einen Fußmarsch zu einem abgeschnittenen Haus sucht.
const MARCH_PLANS: int = 40
const CARE_INTERVAL: int = 20
## Kennungen für die Sicht marschierender Soldaten.
const SIGHT_ID_BASE: int = 1 << 29
## So nah am Tor reihen sich Angreifer ein.
const QUEUE_RADIUS: int = 2
const QUEUE_WAIT: int = 10
## Umweg, den ein Angriff höchstens macht, zusätzlich zur Reichweite.
const DETOUR: int = 6
## Ein Angriff auf dasselbe Gebäude wird höchstens einmal je Minute gemeldet.
const NOTICE_PAUSE: int = 1200

var economy: Economy
var territory: Territory
var houses: Houses
var transport: Transport
var rules: RoadRules
var map: WorldMap
var grid: HexGrid
var data: GameData
var vision: Array[Vision]
## Im Kampf gefallene Soldaten je Spieler.
var fallen: PackedInt32Array = PackedInt32Array()
## Letzter verbliebener Spieler oder -1.
var winner: int = -1

var _seed: int
var _tick: int = 0
var _border: Dictionary[int, bool] = {}
var _border_version: int = -1


func _init(land: Territory, map_seed: int) -> void:
	territory = land
	economy = land.economy
	houses = land.houses
	transport = land.transport
	rules = economy.rules
	map = land.map
	grid = land.grid
	data = land.data
	vision = land.vision
	_seed = map_seed
	fallen.resize(vision.size())


func step(tick: int) -> void:
	_tick = tick
	if tick % PLAN_INTERVAL < vision.size():
		_staff_buildings(tick % PLAN_INTERVAL)
	if tick % data.recruit_ticks < vision.size():
		_recruit(tick % data.recruit_ticks)
	if tick % CARE_INTERVAL == 0:
		_care_for_garrisons()
	for settler: Settler in economy.settlers.values():
		if settler.job != Settler.Job.SOLDIER or not economy.settlers.has(settler.id):
			continue
		if not settler.is_walking() and settler.task != Settler.Task.HOME:
			_step_soldier(settler)
		if economy.settlers.has(settler.id):
			_update_sight(settler)


#region Ausbildung und Besatzung


## Aus einem Siedler und der Ausrüstung seines Volkes wird ein Soldat.
func _recruit(player: int) -> void:
	for store: Building in houses.storages(player):
		if store.settlers <= houses.settings[player].reserve:
			continue
		var equipment: PackedInt32Array = houses.people_of(player).recruits
		var complete: bool = true
		for type: int in equipment:
			complete = complete and store.stock[type] > 0
		if not complete:
			continue
		for type: int in equipment:
			store.stock[type] -= 1
			transport.used[player][type] += 1
		store.settlers -= 1
		store.soldiers.resize(data.ranks.size())
		store.soldiers[0] += 1


## Soldaten, die gerade in das Gebäude unterwegs sind, je Gebäude.
func arriving() -> Dictionary[int, int]:
	var result: Dictionary[int, int] = {}
	for settler: Settler in economy.settlers.values():
		if settler.job == Settler.Job.SOLDIER and settler.task == Settler.Task.TRAVEL:
			result[settler.target] = result.get(settler.target, 0) + 1
	return result


func wanted_soldiers(building: Building) -> int:
	var settings: PlayerSettings = houses.settings[building.player]
	var level: int = settings.border_level if is_at_border(building) else settings.interior_level
	return maxi(1, ceili_div(houses.def_of(building).military.soldiers * level, data.max_level))


static func ceili_div(amount: int, by: int) -> int:
	return (amount + by - 1) / by


## Liegt ein fremdes Militärgebäude in Angriffsweite?
func is_at_border(building: Building) -> bool:
	if _border_version != territory.version:
		_border_version = territory.version
		_border.clear()
	if not _border.has(building.id):
		var found: bool = false
		for other: Building in houses.all.values():
			found = found or (other.holds_land and other.player != building.player and grid.distance(other.node, building.node) <= data.attack_radius)
		_border[building.id] = found
	return _border[building.id]


func _staff_buildings(player: int) -> void:
	var stores: Array[Building] = houses.storages(player)
	if stores.is_empty():
		return
	var expected: Dictionary[int, int] = arriving()
	for building: Building in houses.all.values():
		if building.player != player or building.phase != Building.Phase.DONE or houses.def_of(building).military == null:
			continue
		var wanted: int = wanted_soldiers(building)
		var present: int = building.garrison.size() + (1 if building.guard != 0 else 0)
		if present + expected.get(building.id, 0) < wanted:
			var store: Building = economy.nearest(stores, houses.flag_of(building),
				func(candidate: Building) -> bool: return houses.soldier_count(candidate) > 0)
			if store != null:
				# An die Grenze gehen die Besten, ins Hinterland die Neuen.
				_march_to(store, take_soldier(store, is_at_border(building)), building)
			elif building.holds_land and (_tick / PLAN_INTERVAL + building.id) % MARCH_PLANS == 0 and not economy.is_connected_to(building, stores):
				_send_on_foot(stores, building, wanted - present - expected.get(building.id, 0))
		elif present > wanted and building.garrison.size() > 1 and building.besieger == 0 and economy.is_connected_to(building, stores):
			var leaver: Settler = Settler.soldier(player, building.node, take_soldier(building, false))
			economy.register(leaver)
			economy.send_home(leaver)


## Verstärkung für ein gehaltenes Haus ohne Straße, etwa nach einer Eroberung
## jenseits eines Gebirges: Sie läuft querfeldein aus dem nächsten Lager.
func _send_on_foot(stores: Array[Building], building: Building, count: int) -> void:
	var from: Building = null
	for store: Building in stores:
		if houses.soldier_count(store) > 0 and (from == null or grid.distance(store.node, building.node) < grid.distance(from.node, building.node)):
			from = store
	if from == null or _walk_route(from.node, houses.flag_of(building)).is_empty():
		return
	for i: int in mini(count, houses.soldier_count(from)):
		_march_to(from, take_soldier(from, is_at_border(building)), building)


## Schickt den besten Soldaten eines Lagers in ein anderes.
func transfer(from: Building, to: Building) -> void:
	_march_to(from, take_soldier(from, true), to)


func _march_to(from: Building, state: Vector2i, to: Building) -> void:
	var soldier: Settler = Settler.soldier(from.player, from.node, state)
	soldier.target = to.id
	economy.register(soldier)


## Nimmt den stärksten oder schwächsten Soldaten aus dem Gebäude.
func take_soldier(building: Building, strongest: bool) -> Vector2i:
	if not building.garrison.is_empty():
		var best: Vector2i = building.garrison[0]
		for state: Vector2i in building.garrison:
			if (state > best) == strongest and state != best:
				best = state
		building.garrison.erase(best)
		return best
	var chosen: int = -1
	for rank: int in building.soldiers.size():
		if building.soldiers[rank] > 0 and (chosen < 0 or strongest):
			chosen = rank
	building.soldiers[chosen] -= 1
	return Vector2i(chosen, data.ranks[chosen].health)


## Verwundete genesen, und Münzen bringen den Schwächsten einen Rang weiter.
func _care_for_garrisons() -> void:
	var heal: bool = _tick / CARE_INTERVAL % maxi(1, data.heal_ticks / CARE_INTERVAL) == 0
	for building: Building in houses.all.values():
		if building.garrison.is_empty():
			continue
		if heal:
			for i: int in building.garrison.size():
				var state: Vector2i = building.garrison[i]
				building.garrison[i].y = mini(state.y + 1, data.ranks[state.x].health)
		if building.stock[data.coin] == 0 or not houses.wants_coins(building):
			building.training = 0
			continue
		building.training += CARE_INTERVAL
		if building.training < data.promote_ticks:
			continue
		building.training = 0
		building.stock[data.coin] -= 1
		transport.used[building.player][data.coin] += 1
		var state: Vector2i = take_soldier(building, false)
		var gain: int = data.ranks[state.x + 1].health - data.ranks[state.x].health
		building.garrison.append(Vector2i(state.x + 1, state.y + gain))


#endregion
#region Angriffsbefehl


## Gebäude mit entbehrlichen Soldaten in Reichweite. Einer bleibt immer zurück.
func _sources(player: int, target: Building) -> Array[Building]:
	var found: Array[Building] = []
	for building: Building in houses.all.values():
		if building.player == player and building.holds_land and houses.soldier_count(building) > 1 \
				and grid.distance(building.node, target.node) <= data.attack_radius:
			found.append(building)
	return found


## So viele Soldaten könnte der Spieler gegen dieses Gebäude schicken.
func available(player: int, target: Building) -> int:
	var total: int = 0
	for building: Building in _sources(player, target):
		total += houses.soldier_count(building) - 1
	return total


func _within_reach(sources: Array[Building], target: Building) -> Array[Building]:
	var area: Dictionary[int, bool] = rules.walkable_area(houses.flag_of(target), data.attack_radius + DETOUR)
	return sources.filter(func(building: Building) -> bool: return area.has(houses.flag_of(building)))


## Verfügbare Soldaten, die auch einen Weg dorthin haben.
func available_on_foot(player: int, target: Building) -> int:
	var total: int = 0
	for building: Building in _within_reach(_sources(player, target), target):
		total += houses.soldier_count(building) - 1
	return total


## Schickt die stärksten verfügbaren Soldaten los. Liefert einen Hinderungsgrund oder "".
func attack(player: int, target: Building, count: int) -> String:
	var sources: Array[Building] = _sources(player, target)
	if sources.is_empty():
		return "Keine Soldaten in Reichweite. Ein Mann bleibt immer im Gebäude"
	sources = _within_reach(sources, target)
	if sources.is_empty():
		return "Dorthin führt kein Weg"
	var leaving: Dictionary[int, int] = {}
	for i: int in count:
		var best: Building = null
		var best_rank: Vector2i = Vector2i.ZERO
		for building: Building in sources:
			if houses.soldier_count(building) < 2:
				continue
			var rank: Vector2i = Vector2i(_top_rank(building), -grid.distance(building.node, target.node))
			if best == null or rank > best_rank:
				best = building
				best_rank = rank
		if best == null:
			break
		var soldier: Settler = Settler.soldier(player, best.node, take_soldier(best, true))
		soldier.task = Settler.Task.MARCH
		soldier.target = target.id
		soldier.origin = best.id
		soldier.timer = leaving.get(best.id, 0) * data.leave_ticks
		leaving[best.id] = leaving.get(best.id, 0) + 1
		economy.register(soldier)
	return ""


func _top_rank(building: Building) -> int:
	var top: int = 0
	for state: Vector2i in building.garrison:
		top = maxi(top, state.x)
	for rank: int in building.soldiers.size():
		if building.soldiers[rank] > 0:
			top = maxi(top, rank)
	return top


#endregion
#region Soldaten unterwegs


func _step_soldier(settler: Settler) -> void:
	match settler.task:
		Settler.Task.TRAVEL:
			_travel(settler)
		Settler.Task.MARCH:
			_march(settler)
		Settler.Task.SIEGE:
			if not economy.settlers.has(settler.foe):
				settler.task = Settler.Task.MARCH
		Settler.Task.STORM:
			_storm(settler)
		Settler.Task.SALLY:
			settler.task = Settler.Task.DEFEND
			settler.timer = data.blow_ticks
		Settler.Task.DEFEND:
			_exchange_blows(settler)
		Settler.Task.RETREAT:
			_return_inside(settler)
		Settler.Task.BOARD:
			_board(settler)


func _target_of(settler: Settler) -> Building:
	return houses.all.get(settler.target)


## Verlegung in ein eigenes Gebäude, möglichst über Straßen.
func _travel(settler: Settler) -> void:
	var building: Building = _target_of(settler)
	if building == null or building.player != settler.player:
		_dismiss(settler)
		return
	if settler.node() == building.node and houses.is_storage(building):
		vision[settler.player].remove_source(SIGHT_ID_BASE + settler.id)
		economy.check_in(settler, building)
		return
	if settler.node() == building.node:
		var present: int = building.garrison.size() + (1 if building.guard != 0 else 0)
		if present < houses.def_of(building).military.soldiers:
			_move_in(settler, building)
		else:
			_leave(settler)
		return
	var route: PackedInt32Array = economy.route_to_house(settler.node(), building)
	if route.is_empty():
		route = _walk_route(settler.node(), houses.flag_of(building))
		if not route.is_empty():
			route.append(building.node)
	if route.is_empty():
		_leave(settler)
	else:
		settler.walk(route, Settler.Task.TRAVEL)


func _move_in(settler: Settler, building: Building) -> void:
	building.garrison.append(Vector2i(settler.rank, settler.health))
	erase(settler)
	if not building.holds_land:
		territory.claim(building)
		economy.tell(building, "%s ist besetzt" % houses.def_of(building).name, false)


## Querfeldein bis zu einem Knoten; aus einem Haus heraus zuerst zur Flagge.
func _walk_route(from: int, to: int) -> PackedInt32Array:
	var route: PackedInt32Array = PackedInt32Array()
	var here: int = from
	if map.object_kind[from] == WorldMap.Obj.BUILDING:
		route.append(from)
		here = grid.neighbor(from, HexGrid.Dir.SE)
	var walk: PackedInt32Array = rules.find_walk(here, to, data.attack_radius + DETOUR)
	if walk.is_empty():
		return PackedInt32Array()
	route.append_array(walk)
	return route


## Der Kampf ist vorbei: ins eroberte Haus, zurück nach Hause oder ins Lager.
func _dismiss(settler: Settler) -> void:
	var expected: Dictionary[int, int] = arriving()
	expected[settler.target] = expected.get(settler.target, 0) - (1 if settler.task == Settler.Task.TRAVEL else 0)
	for id: int in [settler.target, settler.origin]:
		var building: Building = houses.all.get(id)
		if building == null or building.player != settler.player or houses.def_of(building).military == null:
			continue
		if building.garrison.size() + expected.get(id, 0) + (1 if building.guard != 0 else 0) < houses.def_of(building).military.soldiers:
			settler.target = id
			settler.origin = 0
			settler.foe = 0
			settler.task = Settler.Task.TRAVEL
			return
	_leave(settler)


## Zurück zum Schiff, das am Ufer wartet, sonst ins nächste Lager.
func _leave(settler: Settler) -> void:
	if settler.ship == 0:
		economy.send_home(settler)
		return
	settler.target = 0
	settler.origin = 0
	settler.foe = 0
	settler.task = Settler.Task.BOARD


func _board(settler: Settler) -> void:
	if settler.node() == settler.flag:
		economy.boarding.append(settler)
		return
	var route: PackedInt32Array = _walk_route(settler.node(), settler.flag)
	if route.is_empty():
		economy.send_home(settler)
	else:
		settler.walk(route, Settler.Task.BOARD)


func _march(settler: Settler) -> void:
	if settler.timer > 0:
		settler.timer -= 1
		return
	var building: Building = _target_of(settler)
	if building == null or building.player == settler.player:
		_dismiss(settler)
		return
	var gate: int = houses.flag_of(building)
	var inside: bool = map.object_kind[settler.node()] == WorldMap.Obj.BUILDING
	if inside or grid.distance(settler.node(), gate) > QUEUE_RADIUS:
		var route: PackedInt32Array = _walk_route(settler.node(), gate)
		if route.is_empty():
			_dismiss(settler)
		else:
			settler.walk(route.slice(0, maxi(2, route.size() - QUEUE_RADIUS)), Settler.Task.MARCH)
		return
	if building.besieger == 0:
		building.besieger = settler.id
		if _tick >= building.quiet_until:
			building.quiet_until = _tick + NOTICE_PAUSE
			economy.tell(building, "%s wird angegriffen" % houses.def_of(building).name, true)
	if building.besieger != settler.id:
		_queue_up(settler, gate)
	elif settler.node() != gate:
		var route: PackedInt32Array = _walk_route(settler.node(), gate)
		if route.is_empty():
			building.besieger = 0
			_dismiss(settler)
		else:
			settler.walk(route, Settler.Task.MARCH)
	else:
		_challenge(settler, building)


## Wer warten muss, macht dem Tor Platz und stellt sich an eine freie Stelle.
func _queue_up(settler: Settler, gate: int) -> void:
	settler.timer = QUEUE_WAIT
	var taken: Dictionary[int, bool] = {gate: true}
	for other: Settler in economy.settlers.values():
		if other.job == Settler.Job.SOLDIER and other.id != settler.id:
			taken[other.trail[other.trail.size() - 1]] = true
	if not taken.has(settler.node()):
		return
	for node: int in grid.nodes_in_radius(gate, QUEUE_RADIUS):
		if taken.has(node) or map.object_kind[node] in [WorldMap.Obj.BUILDING, WorldMap.Obj.BUILDING_PART, WorldMap.Obj.TREE, WorldMap.Obj.ROCK]:
			continue
		var path: PackedInt32Array = rules.find_walk(settler.node(), node, QUEUE_RADIUS * 2)
		if not path.is_empty():
			settler.walk(path, Settler.Task.MARCH)
			return


## Der Angreifer steht am Tor: Ein Verteidiger kommt heraus, oder es geht hinein.
func _challenge(settler: Settler, building: Building) -> void:
	if building.guard != 0:
		return # Der letzte Verteidiger ist noch auf dem Rückweg.
	var gate: int = settler.node()
	if houses.soldier_count(building) == 0:
		settler.walk(PackedInt32Array([gate, building.node]), Settler.Task.STORM)
		return
	var guard: Settler = Settler.soldier(building.player, building.node, take_soldier(building, true))
	guard.target = building.id
	guard.foe = settler.id
	economy.register(guard)
	guard.walk(PackedInt32Array([building.node, gate]), Settler.Task.SALLY)
	building.guard = guard.id
	settler.foe = guard.id
	settler.task = Settler.Task.SIEGE


#endregion
#region Kampf


## Beide schlagen gleich oft zu; der Stärkere trifft öfter.
func _exchange_blows(guard: Settler) -> void:
	guard.timer -= 1
	if guard.timer > 0:
		return
	guard.timer = data.blow_ticks
	var building: Building = _target_of(guard)
	var attacker: Settler = economy.settlers.get(guard.foe)
	if attacker == null:
		# Sein Reich ist inzwischen untergegangen.
		_withdraw(guard, building)
		return
	var strength: int = data.ranks[guard.rank].strength
	var roll: int = SimRng.hash3(_seed + guard.id, attacker.id, _tick) % (strength + data.ranks[attacker.rank].strength)
	var hit: Settler = attacker if roll < strength else guard
	hit.health -= 1
	if hit.health > 0:
		return
	fallen[hit.player] += 1
	erase(hit)
	if hit == guard:
		building.guard = 0
		attacker.foe = 0
		attacker.task = Settler.Task.MARCH
	else:
		building.besieger = 0
		_withdraw(guard, building)


func _withdraw(guard: Settler, building: Building) -> void:
	guard.foe = 0
	guard.walk(PackedInt32Array([guard.node(), building.node]), Settler.Task.RETREAT)


func _return_inside(guard: Settler) -> void:
	var building: Building = _target_of(guard)
	building.guard = 0
	if houses.def_of(building).military != null:
		building.garrison.append(Vector2i(guard.rank, guard.health))
	else:
		building.soldiers[guard.rank] += 1
	erase(guard)


func _storm(settler: Settler) -> void:
	var building: Building = _target_of(settler)
	if houses.soldier_count(building) > 0:
		# Inzwischen kam Verstärkung an.
		settler.walk(PackedInt32Array([building.node, houses.flag_of(building)]), Settler.Task.MARCH)
		return
	var loser: int = building.player
	var name: String = houses.def_of(building).name
	economy.tell_at(loser, building.node, "%s verloren" % name, true)
	var falls: bool = houses.def_of(building).military == null
	economy.tell_at(settler.player, building.node, "%s %s" % [name, "zerstört" if falls else "erobert"], false)
	if falls:
		territory.raze(building.id)
		_dismiss(settler)
	else:
		var old_id: int = building.id
		building = territory.capture(old_id, settler.player)
		for other: Settler in economy.settlers.values():
			if other.target == old_id and other.task == Settler.Task.MARCH:
				other.target = building.id
		building.garrison.append(Vector2i(settler.rank, settler.health))
		erase(settler)
	check_defeat(loser)


func erase(settler: Settler) -> void:
	vision[settler.player].remove_source(SIGHT_ID_BASE + settler.id)
	economy.settlers.erase(settler.id)


## Angreifer sehen ihre Umgebung.
func _update_sight(settler: Settler) -> void:
	var key: int = SIGHT_ID_BASE + settler.id
	var sight: Vision = vision[settler.player]
	var is_attacking: bool = settler.task in [Settler.Task.MARCH, Settler.Task.SIEGE, Settler.Task.STORM]
	if is_attacking and sight.sources.has(key) and sight.sources[key].x == settler.node():
		return
	sight.remove_source(key)
	if is_attacking:
		sight.add_source(key, settler.node(), data.soldier_vision)


#endregion
#region Niederlage und Sieg


## Wer kein Gebiet mehr hält, scheidet aus. Bleibt einer übrig, hat er gewonnen.
func check_defeat(player: int) -> void:
	if houses.realms[player] != Houses.Realm.ALIVE:
		return
	for building: Building in houses.all.values():
		if building.player == player and building.holds_land:
			return
	houses.realms[player] = Houses.Realm.DEFEATED
	for settler: Settler in economy.settlers.values():
		if settler.player == player:
			_give_up(settler)
	var left: PackedInt32Array = PackedInt32Array()
	for other: int in houses.realms.size():
		if houses.realms[other] == Houses.Realm.ALIVE:
			left.append(other)
		if other != player:
			economy.tell_at(other, map.starts[player], "Ein Reich ist untergegangen", false)
	if left.size() == 1 and winner < 0:
		winner = left[0]


func _give_up(settler: Settler) -> void:
	if settler.job == Settler.Job.SOLDIER:
		var building: Building = _target_of(settler)
		if building != null and building.besieger == settler.id:
			building.besieger = 0
	if settler.load != Settler.NOTHING:
		transport.count_loss(settler.player, settler.load, settler.node())
		transport.stop_expecting(settler.load_house, settler.load)
	if settler.tool != Settler.NOTHING:
		transport.count_loss(settler.player, settler.tool, settler.node())
	erase(settler)


#endregion


func to_dict() -> Dictionary:
	return {"fallen": fallen, "winner": winner}


func restore(source: Dictionary) -> void:
	fallen = source["fallen"]
	winner = source["winner"]
