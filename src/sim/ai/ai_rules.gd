class_name AiRules
extends RefCounted
## Vorgaben für Computergegner aus data/ai.json. Schwierigkeitsgrade ändern
## Tempo und Angriffslust; Waren oder Wissen bekommt niemand geschenkt.


class Level:
	extends RefCounted
	var id: StringName
	var name: String
	## Abstand zwischen zwei Entscheidungen.
	var think_ticks: int
	## So viele Baustellen gleichzeitig.
	var max_sites: int
	## Vorher greift die KI niemanden an.
	var peace_ticks: int
	## Nötige Übermacht gegenüber der geschätzten Besatzung.
	var attack_percent: int
	## Nach so langer Kampfpause genügt ein Angreifer weniger.
	var patience_ticks: int


## Ausbau und Vorgaben eines Volkes.
class Plan:
	extends RefCounted
	## Gebäude in der Reihenfolge, in der eine Siedlung wächst.
	var steps: Array[StringName] = []
	## Danach immer wieder von vorn.
	var repeat: Array[StringName] = []
	## Die ersten Schritte des Plans dürfen auch die letzten Bretter nehmen.
	var core_steps: int
	## Dasselbe für Inselkarten, mit Hafen und Werft.
	var island_steps: Array[StringName] = []
	var limits: Dictionary[StringName, int] = {}
	## "ware:gebäude" -> Anteil bei knapper Ware.
	var shares: Dictionary[StringName, int] = {}
	var tool_targets: Dictionary[StringName, int] = {}


var levels: Array[Level] = []
var default_level: int = 0
## Kennung des Volkes -> sein Plan.
var plans: Dictionary[StringName, Plan] = {}
var board_reserve: int
## Unter diesem Vorrat geht Steinabbau vor.
var stone_low: int
## So viele freie Siedler müssen für eine neue Baustelle bereitstehen.
var min_settlers: int
## Freie Siedler je Lager, die das Militär nicht einzieht.
var reserve: int
## Ab diesem Vorrat lohnt kein weiterer Betrieb derselben Art.
var plenty: int
## So oft wiederholt sich die Liste repeat höchstens.
var max_rounds: int
## So viele Bauplätze werden je Suche verglichen.
var samples: int
## Für so viele der besten wird eine Straße gesucht.
var finalists: int
var retry_ticks: int
## Gewünschte Militärgebäude: Grundzahl und eins je so viele übrige Gebäude.
var military_base: int
var houses_per_post: int
## Mit so vielen Soldaten ohne Aufgabe entsteht auch darüber hinaus ein Posten.
var idle_soldiers: int
## Für die Seefahrt auf Inselkarten: Schiffe, höchstens so viele Häfen an fremden
## Ufern, und so viel freies Land muss ein neuer Hafen mindestens bieten.
var island_ships: int
var max_colonies: int
## Erst ab so vielen Gebäuden denkt die KI an Expeditionen.
var colony_houses: int
var min_colony_land: int
## Besatzung der Posten im Krieg auf Inselkarten.
var island_border: int
## So viele Militärgebäude genügen auf Inselkarten; wer mehr Soldaten hat, greift an.
var island_posts: int
## Nach so langer Kampfpause auf Inseln räumt die KI einen entbehrlichen Posten.
var gather_ticks: int
## So viele Betriebe darf das höchstens kosten.
var gather_loss: int
## So lange nach dem Frieden ohne Kampf gilt ein Reich als abgeschnitten.
var cut_off_ticks: int
