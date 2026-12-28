class_name Voyage
extends RefCounted
## Eine Fahrt auf Befehl: einen Hafen gründen, das Meer erkunden oder Soldaten
## an eine fremde Küste bringen.

enum Kind { SETTLE, EXPLORE, RAID }

var id: int
var player: int
var kind: int
## Hafen, in dem sie beginnt und in den sie zurückkehrt.
var harbor: int
## SETTLE: Bauplatz. RAID: Gebäude.
var goal: int = 0
## Ankerplatz am Ziel und der Uferknoten daneben.
var anchor: int = HexGrid.NONE
var shore: int = HexGrid.NONE
## Was noch im Hafen fehlt; x = Ware oder Passagier, y = Anzahl.
var wanted: Array[Vector2i] = []
## Alles gepackt; sobald ein Schiff frei ist, geht es los.
var ready: bool = false
var since: int = 0
## EXPLORE: So viele unbekannte Gewässer steuert das Schiff noch an.
var legs: int = 0


## Kennzeichen seiner Ladung, siehe Ship.cargo.
func label() -> int:
	return -id


func to_array() -> Array:
	return [id, player, kind, harbor, goal, anchor, shore, wanted, ready, since, legs]


static func from_array(source: Array) -> Voyage:
	var voyage: Voyage = Voyage.new()
	voyage.id = source[0]
	voyage.player = source[1]
	voyage.kind = source[2]
	voyage.harbor = source[3]
	voyage.goal = source[4]
	voyage.anchor = source[5]
	voyage.shore = source[6]
	voyage.wanted.assign(source[7])
	voyage.ready = source[8]
	voyage.since = source[9]
	voyage.legs = source[10]
	return voyage
