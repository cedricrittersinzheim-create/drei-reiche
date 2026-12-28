class_name Houses
extends RefCounted
## Verzeichnis aller Gebäude und ihres Warenbedarfs. Transport und Wirtschaft
## fragen hier nach, wer was braucht.

var data: GameData
var grid: HexGrid
var all: Dictionary[int, Building] = {}


func _init(game_data: GameData, hex_grid: HexGrid) -> void:
	data = game_data
	grid = hex_grid


func def_of(building: Building) -> GameData.BuildingDef:
	return data.buildings[building.type]


func flag_of(building: Building) -> int:
	return grid.neighbor(building.node, HexGrid.Dir.SE)


func is_storage(building: Building) -> bool:
	return building.phase == Building.Phase.DONE and def_of(building).storage


func storages(player: int) -> Array[Building]:
	var found: Array[Building] = []
	for building: Building in all.values():
		if building.player == player and is_storage(building):
			found.append(building)
	return found


func has_storage(player: int) -> bool:
	return not storages(player).is_empty()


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


## So viele Waren dieser Art fehlen noch, abzüglich der bereits bestellten.
func missing(building: Building, type: int) -> int:
	var need: int = 0
	var def: GameData.BuildingDef = def_of(building)
	match building.phase:
		Building.Phase.CONSTRUCTION:
			need = def.cost.get(data.wares[type].id, 0) - building.built_in[type]
		Building.Phase.DONE:
			if def.work != null and def.work.input == type:
				need = def.work.input_stock
	return maxi(0, need - building.stock[type] - building.coming[type])


func total_steps(building: Building) -> int:
	var total: int = 0
	for amount: int in def_of(building).cost.values():
		total += amount
	return total
