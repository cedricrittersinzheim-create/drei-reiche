class_name Settler
extends RefCounted
## Ein Siedler unterwegs oder in seinem Betrieb. Träger auf ihrem Abschnitt
## führt Transport als Carrier; freie Siedler zählt das Lager.

enum Job { CARRIER, PACK_ANIMAL, LEVELER, BUILDER, WORKER, PORTER, GEOLOGIST, SOLDIER, PASSENGER }
## TRAVEL zum Arbeitsplatz, HOME ins Lager, INSIDE im Gebäude, OUT zum
## Arbeitsort, WORK dort tätig, BACK zur Flagge, ENTER ins Gebäude.
## Soldaten: MARCH zum Ziel und warten davor, SIEGE Zweikampf am Tor, STORM
## hinein; SALLY dem Angreifer entgegen, DEFEND Zweikampf, RETREAT zurück,
## BOARD zum wartenden Schiff. Ein PASSENGER geht zu einem Hafen, um auszureisen.
enum Task { TRAVEL, HOME, INSIDE, OUT, WORK, BACK, ENTER, MARCH, SIEGE, STORM, SALLY, DEFEND, RETREAT, BOARD }

const NOTHING: int = -1

var id: int
var player: int
var job: int
var task: int = Task.TRAVEL
## Arbeitsplatz: Gebäude oder Straßenabschnitt.
var house: int = 0
var segment: int = 0
## Knoten des laufenden Wegs, darin der letzte erreichte und die Takte seitdem.
var trail: PackedInt32Array
var at: int = 0
var progress: int = 0
var timer: int = 0
## Bearbeiteter Knoten: Baum, Fels, Pflanzstelle oder Planierstelle.
var spot: int = HexGrid.NONE
## Warenart in der Hand und das Gebäude, für das sie bestellt ist (0 = offen).
var load: int = NOTHING
var load_house: int = 0
## Werkzeug seines Berufs; es kehrt mit ihm ins Lager zurück.
var tool: int = NOTHING
## Geologe: Zielflagge und übrige Proben.
var flag: int = HexGrid.NONE
var samples: int = 0
## Jäger: verfolgtes Tier, 0 = keins.
var prey: int = 0
## Soldat: Rang, Gesundheit, Zielgebäude, Heimatgebäude und Gegner im Zweikampf.
var rank: int = 0
var health: int = 0
var target: int = 0
var origin: int = 0
var foe: int = 0
## Soldat: Schiff, das auf ihn wartet. Es liegt am Uferknoten flag.
var ship: int = 0


static func create(for_player: int, new_job: int, at_node: int) -> Settler:
	var settler: Settler = Settler.new()
	settler.player = for_player
	settler.job = new_job
	settler.trail = PackedInt32Array([at_node])
	return settler


static func soldier(for_player: int, at_node: int, state: Vector2i) -> Settler:
	var settler: Settler = create(for_player, Job.SOLDIER, at_node)
	settler.rank = state.x
	settler.health = state.y
	return settler


func node() -> int:
	return trail[at]


func is_walking() -> bool:
	return at < trail.size() - 1


func walk(along: PackedInt32Array, next_task: int) -> void:
	trail = along
	at = 0
	progress = 0
	task = next_task


## Vergisst den weiteren Weg; eine angefangene Kante geht er zu Ende.
func forget_trail() -> void:
	trail = trail.slice(at, at + 2)
	at = 0


func to_array() -> Array:
	return [id, player, job, task, house, segment, trail, at, progress, timer, spot, load, load_house, tool, flag, samples, prey, rank, health, target, origin, foe, ship]


static func from_array(source: Array) -> Settler:
	var settler: Settler = Settler.new()
	settler.id = source[0]
	settler.player = source[1]
	settler.job = source[2]
	settler.task = source[3]
	settler.house = source[4]
	settler.segment = source[5]
	settler.trail = source[6]
	settler.at = source[7]
	settler.progress = source[8]
	settler.timer = source[9]
	settler.spot = source[10]
	settler.load = source[11]
	settler.load_house = source[12]
	settler.tool = source[13]
	settler.flag = source[14]
	settler.samples = source[15]
	settler.prey = source[16]
	settler.rank = source[17]
	settler.health = source[18]
	settler.target = source[19]
	settler.origin = source[20]
	settler.foe = source[21]
	settler.ship = source[22]
	return settler
