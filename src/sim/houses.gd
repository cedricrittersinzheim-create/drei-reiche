class_name Houses
extends RefCounted
## Verzeichnis aller Gebäude und ihres Warenbedarfs. Transport und Wirtschaft
## fragen hier nach, wer was braucht.

## NONE: nie ein Hauptquartier gehabt. Nur Testaufbauten; ihre Träger kommen
## aus dem Nichts, weil es kein Lager gibt, das sie schicken könnte.
enum Realm { NONE, ALIVE, DEFEATED }

var data: GameData
var grid: HexGrid
var all: Dictionary[int, Building] = {}
var settings: Array[PlayerSettings] = []
var realms: PackedByteArray = PackedByteArray()
## Kennung des Volkes je Spieler.
var peoples: Array[StringName] = []

var _defs: Array[GameData.PeopleDef] = []


func _init(game_data: GameData, hex_grid: HexGrid) -> void:
	data = game_data
	grid = hex_grid


func set_peoples(ids: Array[StringName]) -> void:
	peoples = ids
	_defs.clear()
	for id: StringName in ids:
		_defs.append(data.people(id))


func people_of(player: int) -> GameData.PeopleDef:
	return _defs[player]


func def_of(building: Building) -> GameData.BuildingDef:
	return _defs[building.player].buildings[building.type]


func flag_of(building: Building) -> int:
	return grid.neighbor(building.node, HexGrid.Dir.SE)


func is_storage(building: Building) -> bool:
	return building.phase == Building.Phase.DONE and def_of(building).storage


## Fertiger Hafen?
func is_harbor(building: Building) -> bool:
	return building.phase == Building.Phase.DONE and def_of(building).size == BuildRules.BuildClass.HARBOR


func harbors(player: int) -> Array[Building]:
	var found: Array[Building] = []
	for building: Building in all.values():
		if building.player == player and is_harbor(building):
			found.append(building)
	return found


func storages(player: int) -> Array[Building]:
	var found: Array[Building] = []
	for building: Building in all.values():
		if building.player == player and is_storage(building):
			found.append(building)
	return found


func has_storage(player: int) -> bool:
	return not storages(player).is_empty()


## Hier kommen Zuzügler, Werkzeug und Ausrüstung an: das Hauptquartier, nach
## dessen Fall das älteste Lager.
func main_storage(player: int) -> Building:
	var stores: Array[Building] = storages(player)
	for store: Building in stores:
		if def_of(store).headquarters:
			return store
	return null if stores.is_empty() else stores[0]


func wants_coins(building: Building) -> bool:
	if not building.holds_land or not building.accepts_coins or def_of(building).military == null:
		return false
	for soldier: Vector2i in building.garrison:
		if soldier.x < data.ranks.size() - 1:
			return true
	return false


func soldier_count(building: Building) -> int:
	var total: int = building.garrison.size()
	for amount: int in building.soldiers:
		total += amount
	return total


## Umkreis, den das Gebäude hält, sobald es bezogen ist.
func land_radius(building: Building) -> int:
	var def: GameData.BuildingDef = def_of(building)
	if def.military != null:
		return def.military.radius
	return data.start_territory_radius if def.headquarters else data.harbor_radius


func stored(player: int, type: int) -> int:
	var total: int = 0
	for store: Building in storages(player):
		total += store.stock[type]
	return total


func free_settlers(player: int) -> int:
	var total: int = 0
	for store: Building in storages(player):
		total += store.settlers
	return total


## Warenarten, die das Gebäude in seiner jetzigen Phase brauchen kann.
func needed_types(building: Building) -> PackedInt32Array:
	var result: PackedInt32Array = PackedInt32Array()
	var def: GameData.BuildingDef = def_of(building)
	if building.phase == Building.Phase.CONSTRUCTION:
		for id: StringName in def.cost:
			result.append(data.ware_index(id))
	elif building.phase == Building.Phase.DONE and def.work != null:
		for input: GameData.InputDef in def.work.inputs:
			result.append_array(input.types)
	elif wants_coins(building):
		result.append(data.coin)
	return result


## So viele Waren dieser Art fehlen noch, abzüglich der bereits bestellten.
func missing(building: Building, type: int) -> int:
	var def: GameData.BuildingDef = def_of(building)
	if building.phase == Building.Phase.CONSTRUCTION:
		return maxi(0, def.cost.get(data.wares[type].id, 0) - building.built_in[type] - building.stock[type] - building.coming[type])
	if building.phase != Building.Phase.DONE:
		return 0
	if def.military != null:
		return maxi(0, def.military.coins - building.stock[type] - building.coming[type]) if type == data.coin and wants_coins(building) else 0
	if def.work == null:
		return 0
	var input: GameData.InputDef = def.work.input_for(type)
	if input == null or settings[building.player].share(type, def.id) == 0:
		return 0
	return maxi(0, input.stock - _supply(building, input))


func _supply(building: Building, input: GameData.InputDef) -> int:
	var total: int = 0
	for type: int in input.types:
		total += building.stock[type] + building.coming[type]
	return total


## Wer den kleinsten Wert hat, bekommt die nächste Ware: Baustellen zuerst,
## dann der im Verhältnis zu seinem Anteil am schlechtesten versorgte Betrieb.
func urgency(building: Building, type: int) -> int:
	if building.phase != Building.Phase.DONE:
		return -1
	var def: GameData.BuildingDef = def_of(building)
	if def.military != null:
		return (building.stock[type] + building.coming[type]) * 60 / data.default_share
	return _supply(building, def.work.input_for(type)) * 60 / settings[building.player].share(type, def.id)


## Fertiger Betrieb, dem noch der Arbeiter fehlt?
func wants_worker(building: Building) -> bool:
	return building.phase == Building.Phase.DONE and building.crew == 0 and def_of(building).work != null


func total_steps(building: Building) -> int:
	var total: int = 0
	for amount: int in def_of(building).cost.values():
		total += amount
	return total
