class_name Building
extends RefCounted
## Ein Gebäude auf der Karte, von der Baustelle bis zum Betrieb.

## Mittlere und große Bauplätze werden zuerst eingeebnet.
enum Phase { LEVELING, CONSTRUCTION, DONE }

const NOTHING: int = -1
const ANIMAL: int = -2

var id: int
var type: StringName
var node: int
var player: int
var phase: int = Phase.CONSTRUCTION
## Vorhandene Waren je Art.
var stock: PackedInt32Array = PackedInt32Array()
## Bereits verbaute Waren je Art.
var built_in: PackedInt32Array = PackedInt32Array()
## Fertige Bauabschnitte; je Ware einer.
var steps_done: int = 0
## Zugeteilter Siedler, unterwegs oder vor Ort; 0 = keiner.
var crew: int = 0
## Lager: freie Siedler und Lasttiere.
var settlers: int = 0
var animals: int = 0
## Lager: bestellte Waren, die noch hinausgetragen werden; x = Art, y = Empfänger.
var outbox: Array[Vector2i] = []
## Der Arbeiter findet nichts mehr zu tun.
var exhausted: bool = false
## Bis zu diesem Takt wird das nicht erneut gemeldet.
var quiet_until: int = 0
## Was gerade entsteht: Warenart, ANIMAL oder NOTHING.
var product: int = NOTHING
## Fertige Arbeitsgänge, für abwechselnde Erzeugnisse.
var cycles: int = 0
## Waren je Art, die hierher unterwegs sind. Ergibt sich beim Laden neu.
var coming: PackedInt32Array = PackedInt32Array()


static func create(new_id: int, new_type: StringName, at_node: int, for_player: int, ware_count: int) -> Building:
	var building: Building = Building.new()
	building.id = new_id
	building.type = new_type
	building.node = at_node
	building.player = for_player
	building.stock.resize(ware_count)
	building.built_in.resize(ware_count)
	building.coming.resize(ware_count)
	return building


func to_array() -> Array:
	return [id, String(type), node, player, phase, stock, built_in, steps_done, crew, settlers, animals, outbox, exhausted, quiet_until, product, cycles]


static func from_array(source: Array) -> Building:
	var amounts: PackedInt32Array = source[5]
	var building: Building = create(source[0], StringName(str(source[1])), source[2], source[3], amounts.size())
	building.phase = source[4]
	building.stock = amounts
	building.built_in = source[6]
	building.steps_done = source[7]
	building.crew = source[8]
	building.settlers = source[9]
	building.animals = source[10]
	building.outbox.assign(source[11])
	building.exhausted = source[12]
	building.quiet_until = source[13]
	building.product = source[14]
	building.cycles = source[15]
	return building
