class_name AiPlayer
extends RefCounted
## Ein Computergegner. Er denkt in festen Abständen nach, trifft dann höchstens
## eine Entscheidung und gibt sie als SimCommand auf, genau wie ein Mensch.

const K: Dictionary = SimCommand.Kind
## So oft wird versucht, ein abgeschnittenes Haus anzuschließen.
const MAX_RECONNECTS: int = 5
## Rhythmus der Nebenaufgaben, in Denkschritten.
const FIGHT_TURN: int = 3
const TIDY_TURN: int = 5
const SHORTCUT_TURN: int = 7
const SEA_TURN: int = 10
## Sucht so oft nach Erz, solange für etwas Knappes keine Ader bekannt ist.
const SCOUT_TURN: int = 4
## Eine Abkürzung lohnt, wenn der Weg im Netz so viel länger ist als der direkte.
const DETOUR_FACTOR: int = 3
const SHORTCUT_REACH: int = 7
const SPARE_SETTLERS: int = 4
## So viele Soldaten sammeln sich im Seekrieg, ehe neue Posten entstehen.
const WAR_RESERVE: int = 8
const NO_MATTER: int = 1000
const MAX_IDLE_FORESTERS: int = 2
## Jeder Abschnitt braucht einen Träger; weniger Flaggen sparen Leute.
const FLAG_SPACING: int = 3
## So schnell, schätzt die KI, füllt sich ein Posten und ein Hauptquartier wieder.
const REFILL_TICKS: int = 300
const RECRUIT_TICKS: int = 1500
## Im Frieden bleiben Leute für neue Posten übrig, danach füllt sich die Grenze.
const CAUTIOUS_LEVEL: int = 3

var player: int
var level: int

var _sim: GameSim
var _houses: Houses
var _data: GameData
var _rules: AiRules
var _people: GameData.PeopleDef
var _plan: AiRules.Plan
var _sites: AiSites
var _sea: AiSea
## Ausbauplan, passend zur Landschaft.
var _steps: Array[StringName]
var _rng: SimRng
var _born: int = 0
var _turn: int = 0
## Gebäudeart -> Takt, ab dem wieder ein Platz gesucht wird.
var _waiting: Dictionary[StringName, int] = {}
## Gebäude -> vergebliche Anschlussversuche.
var _failures: Dictionary[int, int] = {}
## Knoten eines angegriffenen Hauses -> vermutete Besatzung und Takt der Schätzung.
var _guesses: Dictionary[int, Vector2i] = {}
## Ende des letzten eigenen Angriffs.
var _last_fight: int = 0
## Wann zuletzt ein Posten geräumt wurde, um Soldaten zu sammeln.
var _last_gather: int = 0
## Laufender Angriff: Gebäude, Knoten, Besitzer, dessen Gefallene bisher, Takt, Angreifer.
var _raid: PackedInt32Array = PackedInt32Array()
## Neue Flagge am Berg, zu der noch ein Geologe soll.
var _scout_flag: int = HexGrid.NONE


func _init(sim: GameSim, for_player: int, at_level: int) -> void:
	_sim = sim
	player = for_player
	level = at_level
	_houses = sim.transport.houses
	_data = sim.data
	_rules = sim.data.ai
	_people = _houses.people_of(player)
	_plan = _rules.plans[_people.id]
	_sites = AiSites.new(sim, player)
	_sea = AiSea.new(sim, player)
	_steps = _plan.island_steps if _sea.is_needed() else _plan.steps
	_rng = SimRng.new(SimRng.hash3(sim.map_seed, 211, player))
	_born = sim.tick


func step() -> void:
	var pace: int = _rules.levels[level].think_ticks
	# Versetzt, damit nie zwei Gegner im selben Takt nachdenken.
	if (_sim.tick + player * pace / _data.max_players) % pace != 0 or _houses.realms[player] != Houses.Realm.ALIVE:
		return
	_turn += 1
	if _turn == 1:
		_set_up()
		return
	if _turn % FIGHT_TURN == 0 and _fight():
		return
	if _sites.hub() == HexGrid.NONE:
		return
	if _reconnect():
		return
	if _turn % TIDY_TURN == 0 and _tidy():
		return
	if _turn % SCOUT_TURN == 0 and _lacks_vein() and _prospect():
		return
	if _turn % SEA_TURN == 0 and not _sea.is_needed() and _is_cut_off():
		_take_to_the_sea()
		return
	if _turn % SEA_TURN == 0 and _sea.is_needed() and _sea.step(
			_sites.own_houses().size(), _can_settle(), _is_at_war() and _sites.known_enemies().is_empty()):
		return
	if _turn % SHORTCUT_TURN == 0 and _build_shortcut():
		return
	_build()


func _set_up() -> void:
	for id: StringName in _plan.limits:
		_sim.queue(SimCommand.setting(K.SET_STOCK_LIMIT, player, id, _plan.limits[id]))
	for id: StringName in _plan.tool_targets:
		_sim.queue(SimCommand.setting(K.SET_TOOL_TARGET, player, id, _plan.tool_targets[id]))
	for id: StringName in _plan.shares:
		_sim.queue(SimCommand.setting(K.SET_SHARE, player, id, _plan.shares[id]))
	_sim.queue(SimCommand.setting(K.SET_SHIPS, player, &"", _rules.island_ships if _sea.is_needed() else 0))
	_sim.queue(SimCommand.setting(K.SET_MILITARY, player, &"border", CAUTIOUS_LEVEL))
	_sim.queue(SimCommand.setting(K.SET_MILITARY, player, &"reserve", _rules.reserve))


#region Bauen


## Erfüllt den dringendsten Wunsch, für den Material und Werkzeug da sind.
func _build() -> void:
	var counts: Dictionary[StringName, int] = {}
	var sites: int = 0
	var unmanned: int = 0
	var posts: int = 0
	var stock: Dictionary[StringName, int] = {}
	for def: GameData.BuildingDef in _people.buildings.values():
		for id: StringName in def.cost:
			if not stock.has(id):
				stock[id] = _houses.stored(player, _data.ware_index(id))
	for building: Building in _sites.own_houses():
		counts[building.type] = counts.get(building.type, 0) + 1
		if building.phase != Building.Phase.DONE:
			sites += 1
			var cost: Dictionary[StringName, int] = _houses.def_of(building).cost
			for id: StringName in cost:
				stock[id] -= _open_cost(building, cost, id)
		if _houses.def_of(building).military != null:
			posts += 1
			unmanned += 0 if building.holds_land else 1
	# Ohne freie Siedler bleibt eine Baustelle nur liegen.
	if sites >= _rules.levels[level].max_sites or _houses.free_settlers(player) < _rules.min_settlers:
		return
	var wishes: Array[StringName] = _wishes(counts, stock.get(&"steine", 0))
	# Ohne Holz und Bretter kommt nichts anderes voran, auch kein Militärposten.
	var core: Array[StringName] = []
	_collect(_steps.slice(0, _plan.core_steps), counts, {}, core)
	var idle: int = _spare_soldiers() - unmanned
	if not core.is_empty():
		wishes = core
	elif _sea.is_needed() and (posts >= _rules.island_posts or (_is_at_war() and idle <= WAR_RESERVE)):
		pass # Weitere Soldaten warten im Lager auf die Überfahrt.
	elif idle > _rules.idle_soldiers or (idle > 0 and posts < _rules.military_base + (_sites.own_houses().size() - posts) / _rules.houses_per_post):
		if _is_possible(&"militaer_1"):
			wishes.push_front(&"militaer_1")
	for id: StringName in wishes:
		var def: GameData.BuildingDef = _people.buildings[id]
		var reserve: int = 0 if core.has(id) else _rules.board_reserve
		if _sea.goal != HexGrid.NONE and not core.has(id):
			reserve += _expedition_needs(_data.ware_index(&"bretter"))
		if stock[&"bretter"] < def.cost.get(&"bretter", 0) + reserve:
			return
		if not AiSites.affords(def, stock):
			continue
		var plan: AiSites.Plan = _sites.find(id, _rng) if def.military == null else _sites.find_post(_rng, stock)
		if plan != null:
			_place(plan)
			return
		_waiting[id] = _sim.tick + _rules.retry_ticks
		if def.work != null and def.work.deposit != 0:
			_prospect()
		return


## Eine Expedition soll den Ausbau daheim nicht lähmen.
func _can_settle() -> bool:
	for type: int in _data.wares.size():
		var count: int = _expedition_needs(type)
		if count > 0 and _houses.stored(player, type) < count + (_rules.board_reserve if _data.wares[type].id == &"bretter" else 0):
			return false
	return _houses.free_settlers(player) >= _data.settle_people + _rules.min_settlers


func _expedition_needs(type: int) -> int:
	return _sim.shipping.harbor_type(player).cost.get(_data.wares[type].id, 0) + _data.settle_wares[type]


func _open_cost(building: Building, cost: Dictionary[StringName, int], id: StringName) -> int:
	var type: int = _data.ware_index(id)
	return maxi(0, cost.get(id, 0) - building.built_in[type] - building.stock[type] - building.coming[type])


func _spare_soldiers() -> int:
	var total: int = 0
	for store: Building in _houses.storages(player):
		total += _houses.soldier_count(store)
	return total


## Was laut Plan fehlt, das Wichtigste zuerst.
func _wishes(counts: Dictionary[StringName, int], stones: int) -> Array[StringName]:
	var result: Array[StringName] = []
	if stones < _rules.stone_low and counts.get(&"steinmetz", 0) + counts.get(&"granitmine", 0) < 2:
		for id: StringName in [&"steinmetz", &"granitmine"] as Array[StringName]:
			if _is_possible(id):
				result.append(id)
	var needed: Dictionary[StringName, int] = {}
	_collect(_steps, counts, needed, result)
	for round_number: int in _rules.max_rounds:
		if not result.is_empty():
			break
		_collect(_plan.repeat, counts, needed, result)
	return result


func _collect(steps: Array[StringName], counts: Dictionary[StringName, int], needed: Dictionary[StringName, int], result: Array[StringName]) -> void:
	for id: StringName in steps:
		needed[id] = needed.get(id, 0) + 1
		if counts.get(id, 0) < needed[id] and not result.has(id) and _is_possible(id) and (counts.get(id, 0) == 0 or _is_useful(id)):
			result.append(id)


## Nicht erst vor Kurzem vergeblich gesucht, und das Werkzeug ist zu haben.
func _is_possible(id: StringName) -> bool:
	return _sim.tick >= _waiting.get(id, 0) and _has_tool_for(id)


## Ein weiterer Betrieb hilft nur, wenn sein Erzeugnis knapp ist und seine
## Zutaten nicht schon den vorhandenen fehlen.
func _is_useful(id: StringName) -> bool:
	var work: GameData.WorkDef = _people.buildings[id].work
	if work == null:
		return true
	if work.action == "plant":
		return _houses.stored(player, _data.ware_index(&"staemme")) < _rules.plenty and _idle_foresters() == 0
	for type: int in work.outputs:
		if _houses.stored(player, type) >= _rules.plenty:
			return false
	for input: GameData.InputDef in work.inputs:
		if not Array(input.types).any(func(type: int) -> bool: return _houses.stored(player, type) > 0):
			return false
	return true


## Liegt das Werkzeug bereit, oder kann die Schlosserei es liefern?
func _has_tool_for(id: StringName) -> bool:
	var work: GameData.WorkDef = _people.buildings[id].work
	if work == null or work.tool < 0:
		return true
	var free: int = _houses.stored(player, work.tool)
	var smith: bool = false
	var smelter: bool = false
	for building: Building in _sites.own_houses():
		var other: GameData.WorkDef = _houses.def_of(building).work
		if other == null:
			continue
		if other.tool == work.tool and (building.phase != Building.Phase.DONE or building.crew == 0):
			free -= 1
		if building.phase == Building.Phase.DONE and building.crew != 0:
			smith = smith or other.makes_tools
			smelter = smelter or other.outputs.has(_data.ware_index(&"eisen"))
	return free > 0 or (free == 0 and smith and (smelter or _houses.stored(player, _data.ware_index(&"eisen")) > 0))


func _place(plan: AiSites.Plan) -> void:
	_sim.queue(SimCommand.create(K.PLACE_BUILDING, player, plan.node, plan.id))
	if not plan.road.is_empty():
		_lay_road(plan.road)


func _lacks_vein() -> bool:
	for id: StringName in _people.buildings:
		var work: GameData.WorkDef = _people.buildings[id].work
		if work != null and work.deposit != 0 and _plan.steps.has(id) and _houses.stored(player, work.outputs[0]) < _rules.plenty and not _sites.has_vein(work.deposit):
			return true
	return false


## Schickt einen Geologen los; fehlt eine Flagge am Berg, entsteht sie zuerst.
func _prospect() -> bool:
	for settler: Settler in _sim.economy.settlers.values():
		if settler.player == player and settler.job == Settler.Job.GEOLOGIST:
			return false
	var flag: int = _scout_flag if _sites.is_connected_flag(_scout_flag) else _sites.prospect_flag(_rng)
	_scout_flag = HexGrid.NONE
	if flag != HexGrid.NONE:
		_sim.queue(SimCommand.create(K.SEND_GEOLOGIST, player, flag))
		return true
	var road: PackedInt32Array = _sites.prospect_road(_rng)
	if not road.is_empty():
		_scout_flag = road[road.size() - 1]
		_lay_road(road)
	return not road.is_empty()


#endregion
#region Straßennetz


func _lay_road(path: PackedInt32Array) -> void:
	_sim.queue(SimCommand.road(player, path))
	for i: int in range(FLAG_SPACING, path.size() - 2, FLAG_SPACING):
		if _sim.rules.check_flag(path[i], player) == BuildRules.Reason.OK:
			_sim.queue(SimCommand.create(K.PLACE_FLAG, player, path[i]))


## Schließt ein Haus ohne Weg zum Lager an; was sich nicht anschließen lässt, weicht.
func _reconnect() -> bool:
	for building: Building in _sites.own_houses():
		var flag: int = _houses.flag_of(building)
		if building.holds_land and _houses.def_of(building).size == BuildRules.BuildClass.HARBOR:
			continue # Den Hafen einer Expedition versorgt das Schiff.
		if _sites.is_connected_flag(flag):
			_failures.erase(building.id)
			continue
		var is_post: bool = _houses.def_of(building).military != null
		var tries: int = _failures.get(building.id, 0)
		if tries >= MAX_RECONNECTS and is_post and building.phase == Building.Phase.DONE:
			continue
		_failures[building.id] = tries + 1
		if tries >= MAX_RECONNECTS:
			_failures.erase(building.id)
			_sim.queue(SimCommand.create(K.DEMOLISH, player, building.node))
			return true
		var road: PackedInt32Array = _sites.road_to(flag)
		if not road.is_empty():
			_lay_road(road)
			return true
	return false


## Reißt erschöpfte Betriebe und Sackgassen ab. Siedler und Werkzeug kehren zurück.
func _tidy() -> bool:
	for id: int in _failures.keys():
		if not _sim.buildings.has(id):
			_failures.erase(id)
	for building: Building in _sites.own_houses():
		if building.exhausted and _is_hopeless(building):
			_sim.queue(SimCommand.create(K.DEMOLISH, player, building.node))
			return true
	var visited: Dictionary[int, bool] = {_scout_flag: true}
	for settler: Settler in _sim.economy.settlers.values():
		if settler.player == player and settler.job == Settler.Job.GEOLOGIST:
			visited[settler.flag] = true
	for flag: RoadFlag in _sim.transport.network.flags.values():
		if flag.player == player and flag.segments.size() < 2 and flag.wares.is_empty() and not visited.has(flag.node) \
				and _sim.map.object_kind[_sim.map.grid.neighbor(flag.node, HexGrid.Dir.NW)] != WorldMap.Obj.BUILDING:
			_sim.queue(SimCommand.create(K.DEMOLISH, player, flag.node))
			return true
	return false


func _idle_foresters() -> int:
	return _sites.own_houses().filter(func(building: Building) -> bool:
		return building.exhausted and _houses.def_of(building).work.action == "plant").size()


## Fische wachsen nach, und bei einem Förster auch Bäume. Fels und Erz nicht.
## Überzählige Förster nehmen den Feldern den Platz.
func _is_hopeless(building: Building) -> bool:
	match _houses.def_of(building).work.action:
		"quarry", "mine":
			return true
		"farm":
			return _sites.farmland(building.node) < AiSites.MIN_FIELDS / 2
		"plant":
			return _idle_foresters() > MAX_IDLE_FORESTERS and _houses.stored(player, _data.ware_index(&"staemme")) >= _rules.plenty
		"fell":
			for other: Building in _sites.own_houses():
				if _houses.def_of(other).work != null and _houses.def_of(other).work.action == "plant" \
						and _sim.map.grid.distance(other.node, building.node) <= AiSites.CROWD_RADIUS:
					return false
			return true
	return false


## Verbindet zwei nahe Flaggen, zwischen denen das Netz einen großen Umweg macht.
func _build_shortcut() -> bool:
	if _houses.free_settlers(player) < SPARE_SETTLERS:
		return false
	var network: RoadNetwork = _sim.transport.network
	var flags: PackedInt32Array = PackedInt32Array()
	for flag: RoadFlag in network.flags.values():
		if flag.player == player and not flag.segments.is_empty():
			flags.append(flag.node)
	if flags.size() < 2:
		return false
	var from: int = flags[_rng.below(flags.size())]
	var best: int = HexGrid.NONE
	var longest: int = 0
	for to: int in flags:
		var distance: int = _sim.map.grid.distance(from, to)
		if distance < 2 or distance > SHORTCUT_REACH:
			continue
		var gain: int = network.ticks_between(to, from) - distance * _data.road_walk_ticks * DETOUR_FACTOR
		if gain > longest:
			best = to
			longest = gain
	if best == HexGrid.NONE:
		return false
	var road: PackedInt32Array = _sites.shortcut(from, best)
	if road.is_empty() or _sim.transport.rules.path_ticks(road) * DETOUR_FACTOR > network.ticks_between(best, from):
		return false
	_lay_road(road)
	return true


#endregion
#region Kampf


## Lange Krieg, und noch nie war ein Gegner zu Fuß erreichbar.
func _is_cut_off() -> bool:
	return _last_fight == 0 and _raid.is_empty() and _sim.tick - _born >= _rules.levels[level].peace_ticks + _rules.cut_off_ticks


func _take_to_the_sea() -> void:
	_sea.is_cut_off = true
	_steps = _plan.island_steps
	_sim.queue(SimCommand.setting(K.SET_SHIPS, player, &"", _rules.island_ships))


## Weder Waffen noch Erz: Neue Soldaten wird es nicht geben.
func _is_spent() -> bool:
	# Schwert und Schild brauchen je ein Eisen; ein einzelner Rest hilft nicht.
	if _houses.stored(player, _data.ware_index(&"eisen")) + _houses.stored(player, _data.ware_index(&"eisenerz")) > 1:
		return false
	if _houses.stored(player, _data.ware_index(&"schwert")) > 0 and _houses.stored(player, _data.ware_index(&"schild")) > 0:
		return false
	return not _sites.own_houses().any(func(building: Building) -> bool:
		return building.type == &"eisenmine" and not building.exhausted)


func _is_at_war() -> bool:
	return _sim.tick - _born >= _rules.levels[level].peace_ticks


## Greift das leichteste bekannte Ziel an, wenn die Übermacht reicht. Immer nur
## ein Angriff zugleich, dafür mit allen verfügbaren Soldaten.
func _fight() -> bool:
	if not _is_at_war():
		return false
	# Übers Meer ziehen nur Soldaten aus den Lagern, nicht aus den Posten.
	var garrison: int = _rules.island_border if _sea.is_needed() else _data.max_level
	if _houses.settings[player].border_level != garrison:
		_sim.queue(SimCommand.setting(K.SET_MILITARY, player, &"border", garrison))
	if not _raid.is_empty():
		if _is_raid_running():
			return false
		_learn_from_raid()
	var promising: Array[Vector2i] = []
	for target: Building in _sites.known_enemies():
		var margin: int = _sim.military.available(player, target) - _needed_against(target)
		if margin >= 0:
			promising.append(Vector2i(-margin, target.id))
	if promising.is_empty():
		return _sea.is_needed() and _fight_by_sea()
	promising.sort()
	# Wege zu prüfen dauert: je Denkschritt nur das beste Ziel und reihum ein weiteres.
	var other: int = _turn / FIGHT_TURN % promising.size()
	for index: int in [0, other] if other > 0 else [0]:
		var target: Building = _sim.buildings[promising[index].y]
		var count: int = _sim.military.available_on_foot(player, target)
		if count > 0 and count >= _needed_against(target):
			_attack(target, count)
			return true
	return _sea.is_needed() and _fight_by_sea()


## Prüft je Denkschritt ein bekanntes Ziel; einen Landeplatz zu suchen dauert.
func _fight_by_sea() -> bool:
	var targets: Array[Building] = _sites.known_enemies()
	if targets.is_empty() or _sim.shipping.count_ships(player) == 0:
		return false
	var target: Building = targets[_turn / FIGHT_TURN % targets.size()]
	var count: int = _sim.shipping.available_by_sea(player, target)
	if count == 0 or count < _needed_against(target):
		return _gather_soldiers()
	var harbor: Building = _sim.shipping.muster_harbor(player, _sim.shipping.find_landing(player, target).x)
	if _sim.shipping.voyage_from(harbor) != null:
		# Der Angriff geht vor; was gepackt war, kommt zurück ins Lager.
		_sim.queue(SimCommand.create(K.CANCEL_VOYAGE, player, harbor.node))
	_attack(target, count, K.RAID)
	return true


## Kommen lange keine neuen Soldaten nach, räumt die KI entbehrliche Posten im Hinterland.
func _gather_soldiers() -> bool:
	var since: int = maxi(maxi(_last_fight, _last_gather), _born + _rules.levels[level].peace_ticks)
	if _sim.tick - since < _rules.gather_ticks or _spare_soldiers() > WAR_RESERVE:
		return false
	var post: Building = _sites.spare_post(NO_MATTER if _is_spent() else _rules.gather_loss)
	if post == null:
		return false
	_sim.queue(SimCommand.create(K.DEMOLISH, player, post.node))
	# Der nächste erst, wenn auch das nicht reicht.
	_last_gather = _sim.tick
	return true


func _attack(target: Building, count: int, order: int = K.ATTACK) -> void:
	_raid = PackedInt32Array([target.id, target.node, target.player, _sim.military.fallen[target.player], _sim.tick, count])
	_sim.queue(SimCommand.at_house(order, player, target.node, count))


func _is_raid_running() -> bool:
	# Der Befehl wirkt erst im nächsten Takt.
	if _sim.tick <= _raid[4] + 1 or _sea.is_raiding():
		return true
	for settler: Settler in _sim.economy.settlers.values():
		if settler.player == player and settler.job == Settler.Job.SOLDIER and settler.target == _raid[0] and settler.task != Settler.Task.TRAVEL:
			return true
	return false


## Wer den Kampf verfolgt, weiß, wie viele Verteidiger gefallen sind.
func _learn_from_raid() -> void:
	var target: Building = _sim.buildings.get(_raid[0])
	if target != null and target.player == _raid[2]:
		var expected: int = _guess_garrison(target)
		var beaten: int = _sim.military.fallen[_raid[2]] - _raid[3]
		# Wer viele Angreifer ohne eigene Verluste abwehrt, ist stärker als gedacht.
		var left: int = maxi(expected, _raid[5]) - beaten
		_guesses[target.node] = Vector2i(maxi(1, left), _sim.tick)
	else:
		_guesses.erase(_raid[1])
	_raid = PackedInt32Array()
	_last_fight = _sim.tick


## Die Besatzung ist von außen nicht zu sehen. Vermutet wird ein volles Haus,
## nach einem Kampf der Rest, der sich mit der Zeit wieder auffüllt.
func _guess_garrison(target: Building) -> int:
	var def: GameData.BuildingDef = _houses.def_of(target)
	var full: int = _data.start_soldiers
	if def.military != null:
		full = def.military.soldiers
	elif not def.headquarters:
		# In fremden Häfen steht meist nur die Wache.
		full = _data.harbor_guard * 2
	if not _guesses.has(target.node):
		return full
	var known: Vector2i = _guesses[target.node]
	var fresh: int = (_sim.tick - known.y) / (REFILL_TICKS if def.military != null else RECRUIT_TICKS)
	return maxi(known.x, mini(full, known.x + fresh))


func _needed_against(target: Building) -> int:
	var guess: int = _guess_garrison(target)
	var rules: AiRules.Level = _rules.levels[level]
	var calm: int = maxi(0, _sim.tick - maxi(_last_fight, _born + rules.peace_ticks))
	# Langes Belauern bringt nichts: Mit der Zeit genügen weniger Leute.
	# Wer keinen Nachschub mehr bekommt, wagt am Ende alles.
	var least: int = 1 if calm > _rules.cut_off_ticks and _is_spent() else Military.ceili_div(guess, 2)
	return maxi(least, Military.ceili_div(guess * rules.attack_percent, 100) - calm / rules.patience_ticks)


#endregion


func to_array() -> Array:
	return [player, level, _rng.state, _born, _turn, _waiting, _failures, _guesses, _raid, _last_fight, _scout_flag, _sea.goal, _last_gather, _sea.is_cut_off]


## Zustand eines Gegners, der erst jetzt in die Partie einsteigt.
static func fresh_state(for_player: int, at_level: int, map_seed: int, tick: int) -> Array:
	return [for_player, at_level, SimRng.hash3(map_seed, 211, for_player), tick, 0, {}, {}, {}, PackedInt32Array(), 0, HexGrid.NONE]


static func from_array(sim: GameSim, source: Array) -> AiPlayer:
	var brain: AiPlayer = AiPlayer.new(sim, source[0], source[1])
	brain._rng.state = source[2]
	brain._born = source[3]
	brain._turn = source[4]
	brain._waiting.assign(source[5])
	brain._failures.assign(source[6])
	brain._guesses.assign(source[7])
	brain._raid = source[8]
	brain._last_fight = source[9]
	brain._scout_flag = source[10]
	brain._sea.goal = source[11]
	brain._last_gather = source[12]
	if source[13]:
		brain._sea.is_cut_off = true
		brain._steps = brain._plan.island_steps
	return brain
