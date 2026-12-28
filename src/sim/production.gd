class_name Production
extends RefCounted
## Entscheidet, was ein Betrieb im Haus als Nächstes herstellt und woran es hakt.

enum Obstacle { NONE, INPUT, LIMIT, NO_ORDER, NO_DEPOSIT, ENOUGH_SHIPS }

var transport: Transport
var houses: Houses
var map: WorldMap
var data: GameData
## Schiffe je Spieler; Shipping hält die Zahl aktuell.
var ships: PackedInt32Array = PackedInt32Array()


func _init(goods: Transport) -> void:
	transport = goods
	houses = goods.houses
	map = goods.map
	data = goods.data
	ships.resize(goods.created.size())


func obstacle(building: Building) -> int:
	var work: GameData.WorkDef = houses.def_of(building).work
	if work.deposit != 0 and _vein(building, work) == HexGrid.NONE:
		return Obstacle.NO_DEPOSIT
	if work.makes_tools:
		if next_tool(building.player) == Building.NOTHING:
			return Obstacle.NO_ORDER
	elif work.ship_parts > 0:
		if ships[building.player] >= houses.settings[building.player].ships:
			return Obstacle.ENOUGH_SHIPS
	elif not work.outputs.is_empty() and is_enough(building.player, _next_output(building, work)):
		return Obstacle.LIMIT
	for input: GameData.InputDef in work.inputs:
		if _pick(building, input) == Building.NOTHING:
			return Obstacle.INPUT
	return Obstacle.NONE


## Verbraucht die Zutaten und beginnt; false, wenn es gerade nicht geht.
func start(building: Building) -> bool:
	if obstacle(building) != Obstacle.NONE:
		return false
	var work: GameData.WorkDef = houses.def_of(building).work
	if work.makes_tools:
		building.product = next_tool(building.player)
	elif work.makes_animals:
		building.product = Building.ANIMAL
	elif work.ship_parts > 0:
		building.product = Building.SHIP
	else:
		building.product = _next_output(building, work)
	for input: GameData.InputDef in work.inputs:
		var type: int = _pick(building, input)
		building.stock[type] -= 1
		transport.used[building.player][type] += 1
	if work.deposit != 0:
		var node: int = _vein(building, work)
		map.set_deposit(node, work.deposit, map.deposit_amount(node) - 1)
	building.cycles += 1
	return true


func is_enough(player: int, type: int) -> bool:
	var limit: int = houses.settings[player].limits[type]
	return limit != PlayerSettings.NO_LIMIT and houses.stored(player, type) >= limit


## Zuerst Werkzeug, auf das ein Betrieb wartet, dann der größte Fehlbestand.
func next_tool(player: int) -> int:
	var short: PackedInt32Array = PackedInt32Array()
	short.resize(data.wares.size())
	for building: Building in houses.all.values():
		if building.player != player:
			continue
		if houses.wants_worker(building) and houses.def_of(building).work.tool >= 0:
			short[houses.def_of(building).work.tool] += 1
		if building.product >= 0:
			short[building.product] -= 1
	for ware: Ware in transport.wares.values():
		if ware.player == player:
			short[ware.type] -= 1
	var best: int = Building.NOTHING
	var best_score: int = 0
	for type: int in data.wares.size():
		if not data.wares[type].is_tool:
			continue
		short[type] -= houses.stored(player, type)
		var score: int = short[type] * 1000 if short[type] > 0 else short[type] + houses.settings[player].tool_targets[type]
		if score > best_score:
			best = type
			best_score = score
	return best


static func _next_output(building: Building, work: GameData.WorkDef) -> int:
	return work.outputs[building.cycles % work.outputs.size()]


## Von gleichwertigen Zutaten die, von der am meisten da ist.
static func _pick(building: Building, input: GameData.InputDef) -> int:
	var best: int = Building.NOTHING
	for type: int in input.types:
		if building.stock[type] > 0 and (best < 0 or building.stock[type] > building.stock[best]):
			best = type
	return best


func _vein(building: Building, work: GameData.WorkDef) -> int:
	for node: int in map.grid.nodes_in_radius(building.node, work.radius):
		if map.deposit_kind(node) == work.deposit and map.deposit_amount(node) > 0:
			return node
	return HexGrid.NONE
