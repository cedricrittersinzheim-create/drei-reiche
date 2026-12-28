class_name Carrier
extends RefCounted
## Träger oder Lasttier eines Straßenabschnitts. Trägt höchstens eine Ware.

enum Kind { SETTLER, PACK_ANIMAL }

var id: int
var kind: int
var segment: int
## Letzter erreichter Knoten im Weg des Abschnitts.
var index: int = 0
## -1, 0 oder 1: Richtung der gerade begangenen Kante.
var heading: int = 0
## Takte auf dieser Kante.
var progress: int = 0
var goal: int = 0
## Ware in der Hand, 0 = keine.
var load: int = 0
## Ware, die als Nächstes aufgenommen wird, und eine zugesagte danach.
var fetch: int = 0
var pledge: int = 0
## 1 = geht mit der Ware ins Gebäude an der Flagge, -1 = kommt heraus.
var door: int = 0


func is_free() -> bool:
	return load == 0 and fetch == 0 and door == 0


func to_array() -> Array:
	return [id, kind, segment, index, heading, progress, goal, load, fetch, pledge, door]


static func from_array(source: Array) -> Carrier:
	var carrier: Carrier = Carrier.new()
	carrier.id = source[0]
	carrier.kind = source[1]
	carrier.segment = source[2]
	carrier.index = source[3]
	carrier.heading = source[4]
	carrier.progress = source[5]
	carrier.goal = source[6]
	carrier.load = source[7]
	carrier.fetch = source[8]
	carrier.pledge = source[9]
	carrier.door = source[10]
	return carrier
