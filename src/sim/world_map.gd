class_name WorldMap
extends RefCounted
## Reiner Kartenzustand: Höhen, Untergründe, Objekte und Besitz.
## Kennt weder Regeln noch Darstellung. Änderungen laufen über die Setter,
## damit abhängige Systeme erfahren, welche Knoten betroffen sind.

enum Terrain { MEADOW, FOREST, MOUNTAIN, SAND, SWAMP, WATER, SNOW }
enum Obj { NONE, TREE, ROCK, FLAG, BUILDING, BUILDING_PART, ROAD, FIELD }
## Reihenfolge wie in data/rules.json.
enum Landscape { MIXED, RIVER, ISLANDS }
enum Deposit { NONE, COAL, IRON, GOLD, GRANITE, FISH }

const TERRAIN_COUNT: int = 7
const NO_OWNER: int = 255
const DEPOSIT_BITS: int = 5
const DEPOSIT_MASK: int = 31

var grid: HexGrid
## Wie die Karte entstand; im Flusstal wachsen auch Palmen nach.
var landscape: int = Landscape.MIXED
var heights: PackedByteArray
## Zwei Einträge je Knoten, siehe HexGrid.
var terrain: PackedByteArray
var object_kind: PackedByteArray
## Baum: Art | Wuchsstufe << 4.  Fels: Menge | Form << 4.  Flagge: Spieler.
## Feld: Wuchsstufe.
var object_data: PackedByteArray
## Gebäudekennung für BUILDING und BUILDING_PART, Abschnitt für ROAD, sonst 0.
var object_ref: PackedInt32Array
## Vorkommen je Knoten: Menge | Art << 5. Für Spieler unsichtbar.
var deposit: PackedByteArray
## Takt der nächsten Wuchsstufe, 0 = ausgewachsen oder ohne Wuchs.
var growth_tick: PackedInt32Array
var owner: PackedByteArray
## Startplatz je Spieler.
var starts: PackedInt32Array = PackedInt32Array()

## Geänderte Knoten für die Darstellung (Mengen, daher nach oben begrenzt).
## Sie gehören nicht zum Spielzustand und werden nie gespeichert.
var changed_ground: Dictionary[int, bool] = {}
var changed_objects: Dictionary[int, bool] = {}
var changed_owner: Dictionary[int, bool] = {}
## Knoten, deren Bauklasse neu berechnet werden muss.
var dirty_classes: Dictionary[int, bool] = {}
## Knoten mit neuer Höhe; das Straßennetz rechnet dort die Gehzeiten nach.
var dirty_heights: Dictionary[int, bool] = {}


func _init(map_width: int, map_height: int) -> void:
	grid = HexGrid.new(map_width, map_height)
	heights = _bytes(grid.count, 0)
	terrain = _bytes(grid.count * 2, Terrain.MEADOW)
	object_kind = _bytes(grid.count, Obj.NONE)
	object_data = _bytes(grid.count, 0)
	owner = _bytes(grid.count, NO_OWNER)
	deposit = _bytes(grid.count, 0)
	object_ref = PackedInt32Array()
	object_ref.resize(grid.count)
	growth_tick = PackedInt32Array()
	growth_tick.resize(grid.count)


static func _bytes(size: int, value: int) -> PackedByteArray:
	var result: PackedByteArray = PackedByteArray()
	result.resize(size)
	result.fill(value)
	return result


func set_height(node: int, value: int) -> void:
	if heights[node] == value:
		return
	heights[node] = value
	dirty_heights[node] = true
	changed_ground[node] = true
	_mark_classes(node)


func set_terrain(triangle: int, value: int) -> void:
	if terrain[triangle] == value:
		return
	terrain[triangle] = value
	for node: int in grid.triangle_nodes(triangle):
		changed_ground[node] = true
		_mark_classes(node)


func set_object(node: int, kind: int, data: int = 0, ref: int = 0) -> void:
	object_kind[node] = kind
	object_data[node] = data
	object_ref[node] = ref
	growth_tick[node] = 0
	changed_objects[node] = true
	_mark_classes(node)


## Meldet der Darstellung, dass ein Objekt anders aussieht.
func touch(node: int) -> void:
	changed_objects[node] = true


func clear_object(node: int) -> void:
	set_object(node, Obj.NONE)


func set_owner(node: int, player: int) -> void:
	if owner[node] == player:
		return
	owner[node] = player
	changed_owner[node] = true
	_mark_classes(node)


func set_deposit(node: int, kind: int, amount: int) -> void:
	deposit[node] = kind << DEPOSIT_BITS | amount


## Leere Vorkommen behalten ihre Art, damit Fische nachwachsen können.
func deposit_kind(node: int) -> int:
	return deposit[node] >> DEPOSIT_BITS


func deposit_amount(node: int) -> int:
	return deposit[node] & DEPOSIT_MASK


## Liegt der Knoten ganz auf Untergrund dieser Art?
func is_surrounded_by(node: int, kind: int) -> bool:
	for triangle: int in grid.triangles_around(node):
		if triangle < 0 or terrain[triangle] != kind:
			return false
	return true


func tree_species(node: int) -> int:
	return object_data[node] & 15


func tree_stage(node: int) -> int:
	return object_data[node] >> 4


func rock_amount(node: int) -> int:
	return object_data[node] & 15


## Eine Bauklasse hängt höchstens von Knoten im Abstand 2 ab.
func _mark_classes(node: int) -> void:
	for near: int in grid.nodes_in_radius(node, 2):
		dirty_classes[near] = true
