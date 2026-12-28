class_name Territory
extends RefCounted
## Wem welches Land gehört. Gebiet halten das Hauptquartier und jedes bezogene
## Militärgebäude. Ein neues Gebäude nimmt nur herrenloses Land; erst wenn
## eines erobert wird oder fällt, wechselt Land den Besitzer. Was auf
## verlorenem Land steht, geht unter.

var economy: Economy
var houses: Houses
var transport: Transport
var map: WorldMap
var grid: HexGrid
var data: GameData
var vision: Array[Vision]
## Zählt hoch, sobald ein Gebäude Land gewinnt oder verliert.
var version: int = 0


func _init(for_economy: Economy, sight: Array[Vision]) -> void:
	economy = for_economy
	houses = economy.houses
	transport = economy.transport
	map = economy.map
	grid = economy.grid
	data = economy.data
	vision = sight


## Das Gebäude ist bezogen und sichert von nun an seine Umgebung.
func claim(building: Building) -> void:
	_hold(building)
	for node: int in grid.nodes_in_radius(building.node, houses.land_radius(building)):
		if map.owner[node] == WorldMap.NO_OWNER:
			map.set_owner(node, building.player)


func _hold(building: Building) -> void:
	building.holds_land = true
	map.touch(building.node)
	version += 1
	vision[building.player].add_source(building.id, building.node, houses.land_radius(building) + data.vision_margin)


## Entfernt ein Gebäude. Hielt es Land, fällt dieses an den Nachbarn oder wird frei.
func raze(id: int) -> void:
	var building: Building = houses.all[id]
	economy.remove(id)
	if not building.holds_land:
		return
	version += 1
	vision[building.player].remove_source(id)
	var radius: int = houses.land_radius(building)
	var holders: Array[Building] = _holders_near(building.node, radius)
	var lost: PackedInt32Array = PackedInt32Array()
	for node: int in grid.nodes_in_radius(building.node, radius):
		if map.owner[node] == building.player and not _is_held(node, building.player, holders):
			map.set_owner(node, _nearest_owner(node, holders))
			lost.append(node)
	_clear_lost(lost)


## Das Gebäude wechselt den Besitzer. Sein Umland geht an den, der näher steht.
## Liefert das Gebäude unter seiner neuen Kennung.
func capture(id: int, player: int) -> Building:
	var old: Building = houses.all[id]
	economy.remove(id)
	vision[old.player].remove_source(id)
	transport.remove_flag(houses.flag_of(old))
	var building: Building = economy.place(old.type, old.node, player)
	building.phase = Building.Phase.DONE
	_hold(building)
	var radius: int = houses.land_radius(building)
	var holders: Array[Building] = _holders_near(building.node, radius)
	# Bei gleichem Abstand gewinnt der erste, also der Eroberer.
	holders.erase(building)
	holders.push_front(building)
	var lost: PackedInt32Array = PackedInt32Array()
	for node: int in grid.nodes_in_radius(building.node, radius):
		var owner: int = _nearest_owner(node, holders)
		if map.owner[node] != owner:
			map.set_owner(node, owner)
			lost.append(node)
	_clear_lost(lost)
	return building


func _holders_near(node: int, radius: int) -> Array[Building]:
	var found: Array[Building] = []
	for building: Building in houses.all.values():
		if building.holds_land and grid.distance(node, building.node) <= radius + houses.land_radius(building):
			found.append(building)
	return found


func _is_held(node: int, player: int, holders: Array[Building]) -> bool:
	for building: Building in holders:
		if building.player == player and grid.distance(node, building.node) <= houses.land_radius(building):
			return true
	return false


func _nearest_owner(node: int, holders: Array[Building]) -> int:
	var owner: int = WorldMap.NO_OWNER
	var least: int = 0
	for building: Building in holders:
		var distance: int = grid.distance(node, building.node)
		if distance <= houses.land_radius(building) and (owner == WorldMap.NO_OWNER or distance < least):
			owner = building.player
			least = distance
	return owner


## Räumt alles ab, was nicht mehr auf dem Land seines Besitzers steht.
func _clear_lost(nodes: PackedInt32Array) -> void:
	var fallen: Dictionary[int, int] = {}
	var place: Dictionary[int, int] = {}
	for node: int in nodes:
		var owner: int = map.owner[node]
		match map.object_kind[node]:
			WorldMap.Obj.BUILDING, WorldMap.Obj.BUILDING_PART:
				_burn(map.object_ref[node], owner, fallen, place)
			WorldMap.Obj.FLAG:
				if transport.network.flags[node].player == owner:
					continue
				var behind: int = grid.neighbor(node, HexGrid.Dir.NW)
				if map.object_kind[behind] == WorldMap.Obj.BUILDING:
					_burn(map.object_ref[behind], owner, fallen, place)
				transport.remove_flag(node)
			WorldMap.Obj.ROAD:
				var road: int = map.object_ref[node]
				if transport.network.segments[road].player != owner:
					transport.remove_road(road)
	for player: int in fallen:
		var text: String = "Mit dem Land ging ein Gebäude verloren" if fallen[player] == 1 else "Mit dem Land gingen %d Gebäude verloren" % fallen[player]
		economy.tell_at(player, place[player], text, true)


func _burn(id: int, new_owner: int, fallen: Dictionary[int, int], place: Dictionary[int, int]) -> void:
	var building: Building = houses.all[id]
	if building.player == new_owner:
		return
	fallen[building.player] = fallen.get(building.player, 0) + 1
	place[building.player] = building.node
	raze(id)
