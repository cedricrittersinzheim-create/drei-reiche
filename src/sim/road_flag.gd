class_name RoadFlag
extends RefCounted
## Flagge als Umschlagplatz: angeschlossene Abschnitte und liegende Waren.

## Testaufbau bis zum Hauptquartier in M3.
enum Depot { NONE, SOURCE, SINK }

var node: int
var player: int
var segments: PackedInt32Array = PackedInt32Array()
var wares: PackedInt32Array = PackedInt32Array()
## Liegende Waren, die ein Träger fest zugesagt hat.
var leaving: int = 0
## Freigehaltene Plätze für Waren, die unterwegs hierher sind.
var incoming: int = 0
var depot: int = Depot.NONE
var depot_ware: int = 0
## Quelle: Takt der nächsten Ware.
var depot_due: int = 0


static func create(at_node: int, for_player: int) -> RoadFlag:
	var flag: RoadFlag = RoadFlag.new()
	flag.node = at_node
	flag.player = for_player
	return flag


## leaving und incoming ergeben sich beim Laden aus den Waren.
func to_array() -> Array:
	return [node, player, segments, wares, depot, depot_ware, depot_due]


static func from_array(source: Array) -> RoadFlag:
	var flag: RoadFlag = create(source[0], source[1])
	flag.segments = source[2]
	flag.wares = source[3]
	flag.depot = source[4]
	flag.depot_ware = source[5]
	flag.depot_due = source[6]
	return flag
