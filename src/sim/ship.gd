class_name Ship
extends RefCounted
## Ein Schiff mit seiner Ladung. Es fährt von Wasserknoten zu Wasserknoten und
## braucht keine eigene Besatzung.

## Laden und Löschen geht Stück für Stück über den Steg. SETTLE wartet, bis der
## Hafen einer Expedition steht, LAND setzt Soldaten ab, AWAIT wartet auf sie.
enum Task { IDLE, SAIL, LOAD, UNLOAD, SETTLE, LAND, AWAIT }

## Was außer Waren an Bord sein kann. Warenarten sind nicht negativ.
const ANIMAL: int = Building.ANIMAL
const PERSON: int = -3
## Rang 0; höhere Ränge liegen darunter.
const SOLDIER: int = -10

var id: int
var player: int
var task: int = Task.IDLE
## Wasserknoten des laufenden Kurses, darin der letzte erreichte und die Takte seitdem.
var course: PackedInt32Array
var at: int = 0
var progress: int = 0
## Hafen, zu dem es fährt oder an dem es liegt; 0 = keiner.
var harbor: int = 0
## Fahrt, die es ausführt; 0 = gewöhnliche Fracht.
var voyage: int = 0
## x = Ware oder Passagier, y = Zielhafen, negativ = Fahrt.
var cargo: Array[Vector2i] = []
## Gerade auf dem Steg; z = Takte seit dem Aufbruch.
var moving: Array[Vector3i] = []
var timer: int = 0


static func create(for_player: int, at_node: int) -> Ship:
	var ship: Ship = Ship.new()
	ship.player = for_player
	ship.course = PackedInt32Array([at_node])
	return ship


static func is_soldier(kind: int) -> bool:
	return kind <= SOLDIER


static func rank_of(kind: int) -> int:
	return SOLDIER - kind


func node() -> int:
	return course[at]


func is_sailing() -> bool:
	return at < course.size() - 1


func is_empty() -> bool:
	return cargo.is_empty() and moving.is_empty()


func to_array() -> Array:
	return [id, player, task, course, at, progress, harbor, voyage, cargo, moving, timer]


static func from_array(source: Array) -> Ship:
	var ship: Ship = Ship.new()
	ship.id = source[0]
	ship.player = source[1]
	ship.task = source[2]
	ship.course = source[3]
	ship.at = source[4]
	ship.progress = source[5]
	ship.harbor = source[6]
	ship.voyage = source[7]
	ship.cargo.assign(source[8])
	ship.moving.assign(source[9])
	ship.timer = source[10]
	return ship
