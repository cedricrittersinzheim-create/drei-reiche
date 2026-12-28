class_name Ware
extends RefCounted
## Eine einzelne Ware. Sie liegt entweder an einer Flagge oder wird getragen.

const NOWHERE: int = -1

enum State { LYING, AWAITING_PICKUP, CARRIED }

var id: int
var type: int
var player: int
## Flagge, an der sie liegt; NOWHERE, solange sie getragen wird.
var node: int
## Träger, der sie holt oder trägt; 0 = keiner.
var carrier: int = 0
## Flagge, an der für sie ein Platz freigehalten wird.
var reserved: int = NOWHERE
## Flagge des Empfängers.
var target: int = NOWHERE
## Gebäude an dieser Flagge; 0 = Testabnehmer.
var house: int = 0
## Seit diesem Takt gibt es keinen erreichbaren Empfänger; 0 = alles in Ordnung.
var stranded_since: int = 0


func state() -> int:
	if node == NOWHERE:
		return State.CARRIED
	return State.LYING if carrier == 0 else State.AWAITING_PICKUP


func to_array() -> Array:
	return [id, type, player, node, carrier, reserved, target, stranded_since, house]


static func from_array(source: Array) -> Ware:
	var ware: Ware = Ware.new()
	ware.id = source[0]
	ware.type = source[1]
	ware.player = source[2]
	ware.node = source[3]
	ware.carrier = source[4]
	ware.reserved = source[5]
	ware.target = source[6]
	ware.stranded_since = source[7]
	ware.house = source[8]
	return ware
