class_name AiSea
extends RefCounted
## Seefahrt eines Computergegners auf Inselkarten: erkunden, neue Ufer
## besiedeln und Gegner übers Meer angreifen. Kennt nur entdeckte Ufer.

const K: Dictionary = SimCommand.Kind
## Umkreis, in dem freies Land für einen neuen Hafen zählt.
const LAND_RADIUS: int = 7
const MOUNTAIN_VALUE: int = 2

var player: int
## Ausgesuchter Platz für den nächsten Hafen; so lange wird dafür gespart.
var goal: int = HexGrid.NONE
## Auch ohne Inselkarte liegt der Gegner jenseits des Wassers: Zu Fuß kam es nie zum Kampf.
var is_cut_off: bool = false

var _sim: GameSim
var _rules: AiRules
var _houses: Houses


func _init(sim: GameSim, for_player: int) -> void:
	_sim = sim
	player = for_player
	_rules = sim.data.ai
	_houses = sim.transport.houses


## Nur dann lohnt der Aufwand; die Landschaft kennt jeder aus dem Hauptmenü.
func is_needed() -> bool:
	return is_cut_off or _sim.map.landscape == WorldMap.Landscape.ISLANDS


## Gibt höchstens eine Fahrt in Auftrag. houses: Größe des Reichs.
## can_settle: Es ist genug für eine Expedition da.
## seeks_enemy: Kein Gegner ist bekannt, also fährt auch bei erkundetem Meer jemand nachsehen.
func step(houses: int, can_settle: bool, seeks_enemy: bool = false) -> bool:
	var harbor: Building = _idle_harbor()
	if harbor == null or _sim.shipping.count_ships(player) == 0:
		goal = HexGrid.NONE
		return false
	goal = HexGrid.NONE
	if houses >= _rules.colony_houses and _houses.harbors(player).size() <= _rules.max_colonies:
		goal = _best_site()
	if goal != HexGrid.NONE and can_settle:
		_sim.queue(SimCommand.create(K.SETTLE, player, goal))
		goal = HexGrid.NONE
		return true
	if seeks_enemy or _sim.shipping.unknown_water(player, _sim.shipping.routes.anchor_of(harbor.node)) != HexGrid.NONE:
		_sim.queue(SimCommand.create(K.EXPLORE_SEA, player, harbor.node))
		return true
	return false


## Fertiger Hafen, in dem gerade nichts vorbereitet wird, solange auch sonst keine Fahrt läuft.
func _idle_harbor() -> Building:
	for voyage: Voyage in _sim.shipping.voyages.values():
		if voyage.player == player:
			return null
	for harbor: Building in _houses.harbors(player):
		if _sim.shipping.routes.anchor_of(harbor.node) != HexGrid.NONE:
			return harbor
	return null


## Bekannter Hafenplatz mit dem meisten freien Land; Berge zählen doppelt.
func _best_site() -> int:
	var map: WorldMap = _sim.map
	var sight: Vision = _sim.vision[player]
	var best: int = HexGrid.NONE
	var most: int = _rules.min_colony_land - 1
	for site: int in _sim.shipping.landing_sites(player):
		var value: int = 0
		for node: int in map.grid.nodes_in_radius(site, LAND_RADIUS):
			if sight.explored[node] == 0 or map.owner[node] != WorldMap.NO_OWNER or map.terrain[node * 2] == WorldMap.Terrain.WATER:
				continue
			value += MOUNTAIN_VALUE if map.terrain[node * 2] == WorldMap.Terrain.MOUNTAIN else 1
		if value > most:
			best = site
			most = value
	return best


func is_raiding() -> bool:
	for voyage: Voyage in _sim.shipping.voyages.values():
		if voyage.player == player and voyage.kind == Voyage.Kind.RAID:
			return true
	return false
