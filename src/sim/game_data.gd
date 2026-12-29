class_name GameData
extends RefCounted
## Lädt und prüft alle Spieldaten. Fehler werden gesammelt und klar benannt,
## damit das Spiel nie mit widersprüchlichen Regeln startet.

const LANDSCAPES: Array[StringName] = [&"gemischt", &"flusstal", &"inseln"]
const SIZES: PackedStringArray = ["small", "medium", "large", "mine", "harbor"]
const SLOPE_KEYS: PackedStringArray = ["small", "medium", "large", "mine"]
const ACTIONS: PackedStringArray = ["fell", "plant", "quarry", "fish", "hunt", "farm", "craft", "mine"]
## Reihenfolge entspricht WorldMap.Deposit ab COAL.
const DEPOSITS: PackedStringArray = ["coal", "iron", "gold", "granite"]
const USES: PackedStringArray = ["building", "mine", "flag", "none"]
## Reihenfolge entspricht WorldMap.Terrain.
const TERRAIN_IDS: PackedStringArray = ["wiese", "wald", "berg", "sand", "sumpf", "wasser", "schnee"]


## Zutat eines Betriebs: Jede der genannten Waren ist recht.
class InputDef:
	extends RefCounted
	var types: PackedInt32Array = PackedInt32Array()
	## So viele davon hält der Betrieb vorrätig.
	var stock: int


## Tätigkeit eines Betriebs. Warenarten sind Nummern, -1 = keine.
class WorkDef:
	extends RefCounted
	var action: String
	var worker: String
	var tool: int = -1
	## Je Arbeitsgang wird eine Ware jeder Zutat verbraucht.
	var inputs: Array[InputDef] = []
	## Mehrere Erzeugnisse entstehen abwechselnd.
	var outputs: PackedInt32Array = PackedInt32Array()
	var makes_tools: bool = false
	var makes_animals: bool = false
	## Eine Werft: So viele Arbeitsgänge ergeben ein Schiff.
	var ship_parts: int = 0
	## WorldMap.Deposit eines Bergwerks.
	var deposit: int = 0
	## So viele Felder legt ein Hof höchstens an.
	var fields: int = 0
	var radius: int = 0
	var work_ticks: int
	var rest_ticks: int = 0

	## Arbeitet der Betrieb im eigenen Haus?
	func is_indoor() -> bool:
		return action == "craft" or action == "mine"

	## Zutat, zu der diese Ware passt, oder null.
	func input_for(type: int) -> InputDef:
		for input: InputDef in inputs:
			if input.types.has(type):
				return input
		return null


class BuildingDef:
	extends RefCounted
	var id: StringName
	var name: String
	var size: int  ## BuildRules.BuildClass
	var cost: Dictionary[StringName, int] = {}
	var description: String
	## null, wenn hier niemand etwas herstellt.
	var work: WorkDef = null
	## null, wenn das Gebäude keine Soldaten aufnimmt.
	var military: MilitaryDef = null
	## Lagert Waren und beherbergt freie Siedler.
	var storage: bool = false
	## Steht von Anfang an und kann weder gebaut noch abgerissen werden.
	var headquarters: bool = false
	## Muss am Ufer eines schiffbaren Gewässers stehen.
	var coast: bool = false
	## Völker, die es bauen; leer = alle.
	var peoples: Array[StringName] = []


## Ein Volk: seine Gebäude samt eigenen Kosten und Abläufen.
class PeopleDef:
	extends RefCounted
	var id: StringName
	var name: String
	var description: String
	## Alles, was dieses Volk bauen kann, in der Reihenfolge der Datendatei.
	var buildings: Dictionary[StringName, BuildingDef] = {}
	## Ein Siedler braucht je eine dieser Waren, um Soldat zu werden.
	var recruits: PackedInt32Array = PackedInt32Array()
	var start_wares: PackedInt32Array = PackedInt32Array()
	## 1 für jede Ware, die bei diesem Volk vorkommt.
	var uses: PackedByteArray = PackedByteArray()


class MilitaryDef:
	extends RefCounted
	var soldiers: int
	var coins: int
	var radius: int


class RankDef:
	extends RefCounted
	var name: String
	var health: int
	var strength: int


class TerrainDef:
	extends RefCounted
	var id: StringName
	var name: String
	var walkable: bool
	var use: String


class WareDef:
	extends RefCounted
	var id: StringName
	var name: String
	var is_tool: bool = false
	var is_food: bool = false
	## Kann ein Volk für die Ausbildung von Soldaten verlangen.
	var is_recruiting: bool = false


class SlopeRule:
	extends RefCounted
	var direct: int
	var ring2: int
	var door_rise: int


class LandscapeDef:
	extends RefCounted
	var id: StringName
	var name: String
	var description: String


class MapSize:
	extends RefCounted
	var id: String
	var name: String
	var size: int


var errors: PackedStringArray = PackedStringArray()
var terrains: Array[TerrainDef] = []
var buildings: Dictionary[StringName, BuildingDef] = {}
## Das Volk von Reichen, für die keines gewählt ist, steht an erster Stelle.
var peoples: Array[PeopleDef] = []
## Reihenfolge der Datendatei, für Menüs.
var building_order: Array[StringName] = []
## Reihenfolge ist zugleich die anfängliche Transportreihenfolge.
var wares: Array[WareDef] = []
var slopes: Dictionary[String, SlopeRule] = {}
var map_sizes: Array[MapSize] = []
## In der Reihenfolge von WorldMap.Landscape.
var landscapes: Array[LandscapeDef] = []
var ticks_per_second: int
var max_height: int
var sea_level: int
var harbor_coast_radius: int
var harbor_min_water: int
var ship_step: int
var ship_capacity: int
## Abstand zwischen zwei Lasten auf dem Steg.
var ship_load: int
var ship_vision: int
## So weit reicht das Land eines Hafens, den eine Expedition gründet.
var harbor_radius: int
var default_ships: int
var max_ships: int
## So viele freie Siedler hält jeder Landesteil jenseits des Meeres vor.
var spare_settlers: int
## Wache eines Hafens, der Land hält.
var harbor_guard: int
var settle_people: int
## Zusätzlich zu den Baukosten des Hafens.
var settle_wares: PackedInt32Array = PackedInt32Array()
var explore_legs: int
var raid_max: int
var raid_gather: int
## So weit vom Ziel dürfen Soldaten an Land gehen.
var landing_radius: int
var start_territory_radius: int
var start_settlers: int
var start_pack_animals: int
## Anfangsbestand je Warenart.
var start_wares: PackedInt32Array = PackedInt32Array()
var headquarters: StringName = &""
var level_ticks: int
var build_ticks: int
var population_min_free: int
var population_arrival: int
var scout_vision_radius: int
## Dienstgrade vom niedrigsten zum höchsten.
var ranks: Array[RankDef] = []
var start_soldiers: int
var recruit_ticks: int
var promote_ticks: int
var heal_ticks: int
var blow_ticks: int
## Abstand, in dem Soldaten ein Gebäude nacheinander verlassen.
var leave_ticks: int
var attack_radius: int
## So viele Knoten liegen mindestens zwischen zwei Militärgebäuden.
var military_spacing: int
## So viel weiter als sein Gebiet blickt ein Militärgebäude.
var vision_margin: int
var soldier_vision: int
var max_level: int
var border_level: int
var interior_level: int
var max_reserve: int
var reserve: int
## Warenart, mit der Soldaten befördert werden.
var coin: int = -1
var tree_stages: int
var tree_growth_min: int
var tree_growth_max: int
var tree_species: int
## Anteil der Palmen im Flusstal.
var palm_percent: int
var rock_max_amount: int
var field_growth_min: int
var field_growth_max: int
var field_wither: int
var deposit_max: int
var fish_max: int
var fish_growth: int
## Ab diesen Mengen meldet der Geologe mittlere und reiche Vorkommen.
var deposit_medium: int
var deposit_rich: int
var nodes_per_animal: int
var animal_return: int
var animal_rest: int
var geologist_radius: int
var geologist_samples: int
var geologist_work: int
var sign_ticks: int
var default_share: int
var max_share: int
var max_tool_target: int
var road_walk_ticks: int
var road_uphill_ticks: int
var road_max_step: int
var road_max_edges: int
var flag_capacity: int
var lost_after_ticks: int
var source_interval: int
var source_max_waiting: int
var load_window: int
var pack_animal_load: int
var max_players: int
var ai: AiRules = AiRules.new()


static func load_default() -> GameData:
	return from_dictionaries(
		_read_json("res://data/terrain.json"),
		_read_json("res://data/rules.json"),
		_read_json("res://data/buildings.json"),
		_read_json("res://data/wares.json"),
		_read_json("res://data/ai.json"),
		_read_json("res://data/peoples.json"))


static func from_dictionaries(terrain: Dictionary, rules: Dictionary, building_data: Dictionary, ware_data: Dictionary, ai_data: Dictionary, people_data: Dictionary) -> GameData:
	var data: GameData = GameData.new()
	data._parse_terrains(terrain)
	data._parse_wares(ware_data)
	data._parse_rules(rules)
	data._parse_buildings(building_data)
	data._parse_peoples(people_data, building_data)
	data._parse_ai(ai_data)
	return data


func is_valid() -> bool:
	return errors.is_empty()


## Palmen folgen auf die gewöhnlichen Baumarten.
func palm_species() -> int:
	return tree_species


## Das Volk mit dieser Kennung; ohne Angabe das erste.
func people(id: StringName) -> PeopleDef:
	for entry: PeopleDef in peoples:
		if entry.id == id:
			return entry
	return peoples[0]


## Nummer einer Ware oder -1.
func ware_index(id: StringName) -> int:
	for i: int in wares.size():
		if wares[i].id == id:
			return i
	return -1


static func _read_json(path: String) -> Dictionary:
	var parser: JSON = JSON.new()
	var text: String = FileAccess.get_file_as_string(path)
	if text.is_empty() or parser.parse(text) != OK or not parser.data is Dictionary:
		return {"__error": "%s: Zeile %d: %s" % [path, parser.get_error_line(), parser.get_error_message()]}
	return parser.data


func _parse_terrains(source: Dictionary) -> void:
	_check_file(source)
	var list: Array = _array(source, "terrains", "terrain")
	if list.size() != TERRAIN_IDS.size():
		errors.append("terrain: Es müssen genau %d Untergründe definiert sein." % TERRAIN_IDS.size())
		return
	for i: int in list.size():
		var entry: Dictionary = _entry(list[i], "terrain[%d]" % i)
		var def: TerrainDef = TerrainDef.new()
		def.id = StringName(_text(entry, "id", "terrain"))
		def.name = _text(entry, "name", "terrain")
		def.use = _text(entry, "use", "terrain")
		if entry.get("walkable") is bool:
			def.walkable = entry["walkable"]
		else:
			errors.append("terrain.%s: 'walkable' muss true oder false sein." % def.id)
		if String(def.id) != TERRAIN_IDS[i]:
			errors.append("terrain[%d]: '%s' erwartet, '%s' gefunden." % [i, TERRAIN_IDS[i], def.id])
		if not USES.has(def.use):
			errors.append("terrain.%s: Unbekannte Nutzung '%s'." % [def.id, def.use])
		terrains.append(def)


func _parse_rules(source: Dictionary) -> void:
	_check_file(source)
	ticks_per_second = _integer(source, "ticks_per_second", "rules", 1, 120)
	max_height = _integer(source, "max_height", "rules", 10, 255)
	sea_level = _integer(source, "sea_level", "rules", 1, 254)
	if sea_level >= max_height:
		errors.append("rules: 'sea_level' muss unter 'max_height' liegen.")
	var slope_source: Dictionary = _entry(source.get("slope"), "rules.slope")
	for key: String in SLOPE_KEYS:
		var path: String = "rules.slope." + key
		var entry: Dictionary = _entry(slope_source.get(key), path)
		var rule: SlopeRule = SlopeRule.new()
		rule.direct = _integer(entry, "direct", path, 0, 255)
		rule.ring2 = _integer(entry, "ring2", path, 0, 255)
		rule.door_rise = _integer(entry, "door_rise", path, 0, 255)
		slopes[key] = rule
	# Größere Klassen dürfen nie lockerer sein als kleinere.
	for i: int in 2:
		var smaller: SlopeRule = slopes[SLOPE_KEYS[i]]
		var bigger: SlopeRule = slopes[SLOPE_KEYS[i + 1]]
		if bigger.direct > smaller.direct or bigger.ring2 > smaller.ring2 or bigger.door_rise > smaller.door_rise:
			errors.append("rules.slope.%s: lockerer als '%s'." % [SLOPE_KEYS[i + 1], SLOPE_KEYS[i]])
	var harbor: Dictionary = _entry(source.get("harbor"), "rules.harbor")
	harbor_coast_radius = _integer(harbor, "coast_radius", "rules.harbor", 1, 8)
	harbor_min_water = _integer(harbor, "min_water_triangles", "rules.harbor", 1, 100000)
	var start: Dictionary = _entry(source.get("start"), "rules.start")
	start_territory_radius = _integer(start, "territory_radius", "rules.start", 2, 30)
	start_settlers = _integer(start, "settlers", "rules.start", 1, 10000)
	start_pack_animals = _integer(start, "pack_animals", "rules.start", 0, 10000)
	var stock: Dictionary = _entry(start.get("wares"), "rules.start.wares")
	start_wares.resize(wares.size())
	for id: String in stock:
		var type: int = _ware(id, id, "rules.start.wares")
		if type >= 0:
			start_wares[type] = _integer(stock, id, "rules.start.wares", 0, 10000)
	start_soldiers = _integer(start, "soldiers", "rules.start", 1, 10000)
	_parse_military(_entry(source.get("military"), "rules.military"))
	_parse_shipping(_entry(source.get("shipping"), "rules.shipping"))
	var construction: Dictionary = _entry(source.get("construction"), "rules.construction")
	level_ticks = _integer(construction, "level_ticks", "rules.construction", 1, 100000)
	build_ticks = _integer(construction, "build_ticks", "rules.construction", 1, 100000)
	var population: Dictionary = _entry(source.get("population"), "rules.population")
	population_min_free = _integer(population, "min_free", "rules.population", 0, 10000)
	population_arrival = _integer(population, "arrival_ticks", "rules.population", 1, 1000000)
	scout_vision_radius = _integer(source, "scout_vision_radius", "rules", 1, 40)
	var tree: Dictionary = _entry(source.get("tree"), "rules.tree")
	tree_stages = _integer(tree, "stages", "rules.tree", 2, 8)
	tree_growth_min = _integer(tree, "growth_ticks_min", "rules.tree", 1, 1000000)
	tree_growth_max = _integer(tree, "growth_ticks_max", "rules.tree", 1, 1000000)
	tree_species = _integer(tree, "species", "rules.tree", 1, 15)
	palm_percent = _integer(tree, "palm_percent", "rules.tree", 0, 100)
	if tree_growth_max < tree_growth_min:
		errors.append("rules.tree: 'growth_ticks_max' ist kleiner als 'growth_ticks_min'.")
	var rock: Dictionary = _entry(source.get("rock"), "rules.rock")
	rock_max_amount = _integer(rock, "max_amount", "rules.rock", 1, 15)
	var field: Dictionary = _entry(source.get("field"), "rules.field")
	field_growth_min = _integer(field, "growth_ticks_min", "rules.field", 1, 1000000)
	field_growth_max = _integer(field, "growth_ticks_max", "rules.field", field_growth_min, 1000000)
	field_wither = _integer(field, "wither_ticks", "rules.field", 1, 1000000)
	var deposit: Dictionary = _entry(source.get("deposit"), "rules.deposit")
	deposit_max = _integer(deposit, "max_amount", "rules.deposit", 1, WorldMap.DEPOSIT_MASK)
	fish_max = _integer(deposit, "fish_amount", "rules.deposit", 1, WorldMap.DEPOSIT_MASK)
	fish_growth = _integer(deposit, "fish_growth_ticks", "rules.deposit", 1, 1000000)
	deposit_medium = _integer(deposit, "low_amount", "rules.deposit", 1, deposit_max)
	deposit_rich = _integer(deposit, "high_amount", "rules.deposit", deposit_medium, deposit_max)
	var wildlife: Dictionary = _entry(source.get("wildlife"), "rules.wildlife")
	nodes_per_animal = _integer(wildlife, "nodes_per_animal", "rules.wildlife", 10, 100000)
	animal_return = _integer(wildlife, "return_ticks", "rules.wildlife", 1, 1000000)
	animal_rest = _integer(wildlife, "rest_ticks", "rules.wildlife", 1, 100000)
	var geologist: Dictionary = _entry(source.get("geologist"), "rules.geologist")
	geologist_radius = _integer(geologist, "radius", "rules.geologist", 1, 20)
	geologist_samples = _integer(geologist, "samples", "rules.geologist", 1, 100)
	geologist_work = _integer(geologist, "work_ticks", "rules.geologist", 1, 100000)
	sign_ticks = _integer(geologist, "sign_ticks", "rules.geologist", 1, 1000000)
	var economy: Dictionary = _entry(source.get("economy"), "rules.economy")
	max_share = _integer(economy, "max_share", "rules.economy", 1, 60)
	default_share = _integer(economy, "default_share", "rules.economy", 1, max_share)
	max_tool_target = _integer(economy, "max_tool_target", "rules.economy", 0, 1000)
	var road: Dictionary = _entry(source.get("road"), "rules.road")
	road_walk_ticks = _integer(road, "walk_ticks", "rules.road", 1, 1000)
	road_uphill_ticks = _integer(road, "uphill_ticks", "rules.road", 0, 1000)
	road_max_step = _integer(road, "max_step", "rules.road", 0, 255)
	road_max_edges = _integer(road, "max_edges", "rules.road", 2, 250)
	var transport: Dictionary = _entry(source.get("transport"), "rules.transport")
	flag_capacity = _integer(transport, "flag_capacity", "rules.transport", 1, 8)
	lost_after_ticks = _integer(transport, "lost_after_ticks", "rules.transport", 1, 1000000)
	source_interval = _integer(transport, "source_interval_ticks", "rules.transport", 1, 1000000)
	source_max_waiting = _integer(transport, "source_max_waiting", "rules.transport", 1, 8)
	load_window = _integer(transport, "load_window_ticks", "rules.transport", 1, 1000000)
	pack_animal_load = _integer(transport, "pack_animal_load_percent", "rules.transport", 1, 100)
	max_players = _integer(source, "max_players", "rules", 1, 4)
	for item: Variant in _array(source, "map_sizes", "rules"):
		var entry: Dictionary = _entry(item, "rules.map_sizes")
		var map_size: MapSize = MapSize.new()
		map_size.id = _text(entry, "id", "rules.map_sizes")
		map_size.name = _text(entry, "name", "rules.map_sizes")
		map_size.size = _integer(entry, "size", "rules.map_sizes", 48, 256)
		map_sizes.append(map_size)
	for item: Variant in _array(source, "landscapes", "rules"):
		var entry: Dictionary = _entry(item, "rules.landscapes")
		var landscape: LandscapeDef = LandscapeDef.new()
		landscape.id = StringName(_text(entry, "id", "rules.landscapes"))
		landscape.name = _text(entry, "name", "rules.landscapes")
		landscape.description = _text(entry, "description", "rules.landscapes")
		if landscapes.size() >= LANDSCAPES.size() or landscape.id != LANDSCAPES[landscapes.size()]:
			errors.append("rules.landscapes: Erwartet werden der Reihe nach %s." % ", ".join(LANDSCAPES))
		landscapes.append(landscape)
	if landscapes.size() != LANDSCAPES.size():
		errors.append("rules.landscapes: Es müssen genau %d sein." % LANDSCAPES.size())
	if map_sizes.is_empty():
		errors.append("rules.map_sizes: Mindestens eine Kartengröße nötig.")


func _parse_shipping(source: Dictionary) -> void:
	var path: String = "rules.shipping"
	ship_step = _integer(source, "step_ticks", path, 1, 1000)
	ship_capacity = _integer(source, "capacity", path, 1, 1000)
	ship_load = _integer(source, "load_ticks", path, 1, 1000)
	ship_vision = _integer(source, "vision_radius", path, 1, 30)
	harbor_radius = _integer(source, "harbor_radius", path, 3, 30)
	max_ships = _integer(source, "max_ships", path, 1, 100)
	default_ships = _integer(source, "default_ships", path, 0, max_ships)
	spare_settlers = _integer(source, "spare_settlers", path, 0, 100)
	harbor_guard = _integer(source, "harbor_guard", path, 0, 100)
	var settle: Dictionary = _entry(source.get("settle"), path + ".settle")
	# Einer baut, einer wird Lagerarbeiter.
	settle_people = _integer(settle, "settlers", path + ".settle", 2, 100)
	settle_wares.resize(wares.size())
	var extra: Dictionary = _entry(settle.get("wares"), path + ".settle.wares")
	for id: String in extra:
		var type: int = _ware(id, id, path + ".settle.wares")
		if type >= 0:
			settle_wares[type] = _integer(extra, id, path + ".settle.wares", 0, ship_capacity)
	explore_legs = _integer(source, "explore_legs", path, 1, 1000)
	raid_max = _integer(source, "raid_max", path, 1, ship_capacity)
	raid_gather = _integer(source, "raid_gather_ticks", path, 1, 1000000)
	landing_radius = _integer(source, "landing_radius", path, 2, 40)


func _parse_military(source: Dictionary) -> void:
	var path: String = "rules.military"
	for item: Variant in _array(source, "ranks", path):
		var entry: Dictionary = _entry(item, path + ".ranks")
		var rank: RankDef = RankDef.new()
		rank.name = _text(entry, "name", path + ".ranks")
		rank.health = _integer(entry, "health", path + ".ranks", 1, 1000)
		rank.strength = _integer(entry, "strength", path + ".ranks", 1, 1000)
		if not ranks.is_empty() and (rank.health < ranks.back().health or rank.strength < ranks.back().strength):
			errors.append("%s.ranks: '%s' ist schwächer als der Rang davor." % [path, rank.name])
		ranks.append(rank)
	if ranks.is_empty():
		errors.append("%s: Mindestens ein Rang nötig." % path)
	recruit_ticks = _integer(source, "recruit_ticks", path, 10, 1000000)
	promote_ticks = _integer(source, "promote_ticks", path, 1, 1000000)
	heal_ticks = _integer(source, "heal_ticks", path, 1, 1000000)
	blow_ticks = _integer(source, "blow_ticks", path, 1, 10000)
	leave_ticks = _integer(source, "leave_ticks", path, 1, 10000)
	attack_radius = _integer(source, "attack_radius", path, 1, 60)
	military_spacing = _integer(source, "spacing", path, 4, 30)
	vision_margin = _integer(source, "vision_margin", path, 1, 20)
	soldier_vision = _integer(source, "soldier_vision", path, 1, 20)
	max_level = _integer(source, "max_level", path, 1, 100)
	border_level = _integer(source, "border_level", path, 0, max_level)
	interior_level = _integer(source, "interior_level", path, 0, max_level)
	max_reserve = _integer(source, "max_reserve", path, 0, 10000)
	reserve = _integer(source, "reserve", path, 0, max_reserve)


func _parse_buildings(source: Dictionary) -> void:
	_check_file(source)
	for item: Variant in _array(source, "buildings", "buildings"):
		var def: BuildingDef = _parse_building(_entry(item, "buildings"), "buildings.")
		if def.headquarters:
			if not headquarters.is_empty() or not def.storage or def.size != BuildRules.BuildClass.LARGE:
				errors.append("buildings.%s: Es muss genau ein großes Hauptquartier mit Lager geben." % def.id)
			headquarters = def.id
		if buildings.has(def.id):
			errors.append("buildings.%s: Kennung doppelt vergeben." % def.id)
			continue
		buildings[def.id] = def
		if not def.headquarters:
			building_order.append(def.id)
	if buildings.size() > 64:
		errors.append("buildings: Der Nebel merkt sich höchstens 64 Gebäudearten.")
	if headquarters.is_empty():
		errors.append("buildings: Das Hauptquartier fehlt.")
	for size_index: int in SIZES.size():
		var found: bool = false
		for def: BuildingDef in buildings.values():
			found = found or def.size == size_index + BuildRules.BuildClass.SMALL
		if not found:
			errors.append("buildings: Kein Gebäude der Größe '%s'." % SIZES[size_index])


func _parse_building(entry: Dictionary, prefix: String) -> BuildingDef:
	var def: BuildingDef = BuildingDef.new()
	def.id = StringName(_text(entry, "id", prefix))
	var path: String = prefix + def.id
	def.name = _text(entry, "name", path)
	def.description = _text(entry, "description", path)
	var size_index: int = SIZES.find(_text(entry, "size", path))
	if size_index < 0:
		errors.append("%s: Unbekannte Größe." % path)
		size_index = 0
	def.size = [BuildRules.BuildClass.SMALL, BuildRules.BuildClass.MEDIUM, BuildRules.BuildClass.LARGE,
		BuildRules.BuildClass.MINE, BuildRules.BuildClass.HARBOR][size_index]
	var cost: Dictionary = _entry(entry.get("cost"), path + ".cost")
	for ware: String in cost:
		_ware(ware, ware, path + ".cost")
		var amount: int = _integer(cost, ware, path + ".cost", 0, 50)
		if amount > 0:
			def.cost[StringName(ware)] = amount
	def.storage = _flag(entry, "storage", path)
	def.headquarters = _flag(entry, "headquarters", path)
	def.coast = _flag(entry, "coast", path) or def.size == BuildRules.BuildClass.HARBOR
	if def.size == BuildRules.BuildClass.HARBOR and not def.storage:
		errors.append("%s: Ein Hafen muss zugleich Lager sein." % path)
	if entry.has("peoples"):
		for people_id: Variant in _array(entry, "peoples", path):
			def.peoples.append(StringName(str(people_id)))
	if entry.has("work"):
		def.work = _parse_work(_entry(entry["work"], path + ".work"), path + ".work")
	if entry.has("military"):
		var military: Dictionary = _entry(entry["military"], path + ".military")
		def.military = MilitaryDef.new()
		def.military.soldiers = _integer(military, "soldiers", path + ".military", 1, 100)
		def.military.coins = _integer(military, "coins", path + ".military", 1, 100)
		def.military.radius = _integer(military, "radius", path + ".military", 2, 30)
		if def.work != null or def.storage:
			errors.append("%s: Ein Militärgebäude kann nicht zugleich Betrieb oder Lager sein." % path)
	if def.cost.is_empty() and not def.headquarters:
		errors.append("%s: Baukosten dürfen nicht leer sein." % path)
	return def


## Jedes Volk bekommt eine eigene Gebäudeliste: die gemeinsamen Angaben mit
## seinen Änderungen darüber.
func _parse_peoples(source: Dictionary, building_source: Dictionary) -> void:
	_check_file(source)
	for item: Variant in _array(source, "peoples", "peoples"):
		var entry: Dictionary = _entry(item, "peoples")
		var def: PeopleDef = PeopleDef.new()
		def.id = StringName(_text(entry, "id", "peoples"))
		var path: String = "peoples.%s" % def.id
		def.name = _text(entry, "name", path)
		def.description = _text(entry, "description", path)
		if peoples.any(func(other: PeopleDef) -> bool: return other.id == def.id):
			errors.append("%s: Kennung doppelt vergeben." % path)
		def.recruits = _ware_list(entry, "recruits", path)
		for type: int in def.recruits:
			if not wares[type].is_recruiting:
				errors.append("%s: '%s' dient nicht der Ausbildung." % [path, wares[type].name])
		def.start_wares = start_wares.duplicate()
		var stock: Dictionary = _entry(entry.get("start_wares"), path + ".start_wares")
		for id: String in stock:
			var type: int = _ware(id, id, path + ".start_wares")
			if type >= 0:
				def.start_wares[type] = _integer(stock, id, path + ".start_wares", 0, 10000)
		var changes: Dictionary = _entry(entry.get("changes"), path + ".changes")
		for id: String in changes:
			var changed: BuildingDef = buildings.get(StringName(id))
			if changed == null or changed.headquarters or not _builds(changed, def.id):
				errors.append("%s.changes: '%s' baut dieses Volk nicht." % [path, id])
			for key: String in _entry(changes[id], path + ".changes"):
				if key not in ["name", "description", "cost", "work"]:
					errors.append("%s.changes.%s: '%s' lässt sich nicht ändern." % [path, id, key])
		for raw: Variant in _array(building_source, "buildings", "buildings"):
			var base: Dictionary = _entry(raw, "buildings")
			var building: BuildingDef = buildings.get(StringName(str(base.get("id"))))
			if building == null or not _builds(building, def.id):
				continue
			if changes.has(String(building.id)):
				building = _parse_building(_changed(base, changes[String(building.id)]), path + ".changes.")
			def.buildings[building.id] = building
		_note_uses(def)
		peoples.append(def)
	if peoples.is_empty():
		errors.append("peoples: Mindestens ein Volk nötig.")
		peoples.append(PeopleDef.new())
	for def: BuildingDef in buildings.values():
		for id: StringName in def.peoples:
			if not peoples.any(func(other: PeopleDef) -> bool: return other.id == id):
				errors.append("buildings.%s: Unbekanntes Volk '%s'." % [def.id, id])
		if def.military != null and not def.peoples.is_empty():
			errors.append("buildings.%s: Militärgebäude wechseln den Besitzer und müssen allen Völkern offenstehen." % def.id)


static func _builds(def: BuildingDef, people_id: StringName) -> bool:
	return def.peoples.is_empty() or def.peoples.has(people_id)


## Angaben zur Tätigkeit werden einzeln überschrieben, alles andere ganz.
static func _changed(base: Dictionary, changes: Dictionary) -> Dictionary:
	var result: Dictionary = base.duplicate(true)
	for key: String in changes:
		if key == "work" and changes[key] is Dictionary and base.get("work") is Dictionary:
			result["work"].merge(changes[key], true)
		else:
			result[key] = changes[key]
	return result


func _note_uses(def: PeopleDef) -> void:
	def.uses.resize(wares.size())
	for type: int in wares.size():
		if wares[type].is_tool or type == coin or def.start_wares[type] > 0 or def.recruits.has(type):
			def.uses[type] = 1
	for building: BuildingDef in def.buildings.values():
		for id: StringName in building.cost:
			if ware_index(id) >= 0:
				def.uses[ware_index(id)] = 1
		if building.work == null:
			continue
		for type: int in building.work.outputs:
			def.uses[type] = 1
		for input: InputDef in building.work.inputs:
			for type: int in input.types:
				def.uses[type] = 1


func _parse_work(source: Dictionary, path: String) -> WorkDef:
	var work: WorkDef = WorkDef.new()
	work.action = _text(source, "action", path)
	work.worker = _text(source, "worker", path)
	work.work_ticks = _integer(source, "work_ticks", path, 1, 100000)
	if not ACTIONS.has(work.action):
		errors.append("%s: Unbekannte Tätigkeit '%s'." % [path, work.action])
	if source.has("tool"):
		work.tool = _ware("tool", _text(source, "tool", path), path)
		if work.tool >= 0 and not wares[work.tool].is_tool:
			errors.append("%s: '%s' ist kein Werkzeug." % [path, wares[work.tool].name])
	work.makes_tools = _flag(source, "output_tools", path)
	work.makes_animals = _flag(source, "output_animal", path)
	if source.has("output_ship"):
		work.ship_parts = _integer(source, "output_ship", path, 1, 1000)
	if source.has("outputs"):
		work.outputs = _ware_list(source, "outputs", path)
	var kinds: int = (0 if work.outputs.is_empty() else 1) + (1 if work.makes_tools else 0) + (1 if work.makes_animals else 0) \
			+ (1 if work.ship_parts > 0 else 0)
	if kinds != (0 if work.action == "plant" else 1):
		errors.append("%s: Genau eine Art von Erzeugnis nötig, beim Pflanzen keine." % path)
	if work.is_indoor():
		for item: Variant in _array(source, "inputs", path):
			var entry: Dictionary = _entry(item, path + ".inputs")
			var input: InputDef = InputDef.new()
			input.types = _ware_list(entry, "wares", path + ".inputs")
			input.stock = _integer(entry, "stock", path + ".inputs", 1, 100)
			for type: int in input.types:
				if work.input_for(type) != null:
					errors.append("%s: '%s' kommt in zwei Zutaten vor." % [path, wares[type].name])
			work.inputs.append(input)
	else:
		work.rest_ticks = _integer(source, "rest_ticks", path, 1, 100000)
	if work.action != "craft":
		work.radius = _integer(source, "radius", path, 1, 20)
	if work.action == "farm":
		work.fields = _integer(source, "fields", path, 1, 100)
	if work.action == "mine":
		work.deposit = DEPOSITS.find(_text(source, "deposit", path)) + 1
		if work.deposit == 0:
			errors.append("%s: Unbekanntes Vorkommen." % path)
	return work


func _ware_list(source: Dictionary, key: String, path: String) -> PackedInt32Array:
	var result: PackedInt32Array = PackedInt32Array()
	for id: Variant in _array(source, key, path):
		var type: int = _ware(key, str(id), path)
		if type >= 0:
			result.append(type)
	if result.is_empty():
		errors.append("%s: '%s' ist leer." % [path, key])
	return result


func _ware(key: String, id: String, path: String) -> int:
	var type: int = ware_index(StringName(id))
	if type < 0:
		errors.append("%s.%s: Unbekannte Ware '%s'." % [path, key, id])
	return type


func _flag(source: Dictionary, key: String, path: String) -> bool:
	var value: Variant = source.get(key, false)
	if value is bool:
		return value
	errors.append("%s: '%s' muss true oder false sein." % [path, key])
	return false


func _parse_wares(source: Dictionary) -> void:
	_check_file(source)
	for item: Variant in _array(source, "wares", "wares"):
		var entry: Dictionary = _entry(item, "wares")
		var def: WareDef = WareDef.new()
		def.id = StringName(_text(entry, "id", "wares"))
		def.name = _text(entry, "name", "wares.%s" % def.id)
		if ware_index(def.id) >= 0:
			errors.append("wares.%s: Kennung doppelt vergeben." % def.id)
			continue
		def.is_tool = entry.get("use") == "tool"
		def.is_food = entry.get("use") == "food"
		def.is_recruiting = entry.get("use") == "recruit"
		var is_coin: bool = entry.get("use") == "promotion"
		if is_coin:
			if coin >= 0:
				errors.append("wares: Nur eine Ware kann der Beförderung dienen.")
			coin = wares.size()
		if entry.has("use") and not def.is_tool and not def.is_food and not def.is_recruiting and not is_coin:
			errors.append("wares.%s: Unbekannte Verwendung '%s'." % [def.id, entry["use"]])
		wares.append(def)
	if coin < 0:
		errors.append("wares: Eine Ware zur Beförderung fehlt.")
	if wares.is_empty():
		errors.append("wares: Mindestens eine Ware nötig.")


func _parse_ai(source: Dictionary) -> void:
	_check_file(source)
	for item: Variant in _array(source, "levels", "ai"):
		var entry: Dictionary = _entry(item, "ai.levels")
		var level: AiRules.Level = AiRules.Level.new()
		level.id = StringName(_text(entry, "id", "ai.levels"))
		var path: String = "ai.levels.%s" % level.id
		level.name = _text(entry, "name", path)
		level.think_ticks = _integer(entry, "think_ticks", path, 10, 100000)
		level.max_sites = _integer(entry, "max_sites", path, 1, 100)
		level.peace_ticks = _integer(entry, "peace_ticks", path, 0, 10000000)
		level.attack_percent = _integer(entry, "attack_percent", path, 50, 1000)
		level.patience_ticks = _integer(entry, "patience_ticks", path, 1, 1000000)
		if String(level.id) == str(source.get("default_level")):
			ai.default_level = ai.levels.size()
		ai.levels.append(level)
	if not ai.levels.any(func(level: AiRules.Level) -> bool: return String(level.id) == str(source.get("default_level"))):
		errors.append("ai: 'default_level' nennt keinen vorhandenen Schwierigkeitsgrad.")
	ai.board_reserve = _integer(source, "board_reserve", "ai", 0, 1000)
	ai.stone_low = _integer(source, "stone_low", "ai", 0, 1000)
	ai.min_settlers = _integer(source, "min_settlers", "ai", 1, 1000)
	ai.reserve = _integer(source, "reserve", "ai", 0, max_reserve)
	ai.plenty = _integer(source, "plenty", "ai", 1, 100000)
	ai.max_rounds = _integer(source, "max_rounds", "ai", 0, 100)
	ai.samples = _integer(source, "samples", "ai", 1, 1000)
	ai.finalists = _integer(source, "finalists", "ai", 1, ai.samples)
	ai.retry_ticks = _integer(source, "retry_ticks", "ai", 1, 1000000)
	ai.military_base = _integer(source, "military_base", "ai", 0, 100)
	ai.houses_per_post = _integer(source, "houses_per_post", "ai", 1, 100)
	ai.idle_soldiers = _integer(source, "idle_soldiers", "ai", 0, 10000)
	ai.island_ships = _integer(source, "island_ships", "ai", 1, max_ships)
	ai.max_colonies = _integer(source, "max_colonies", "ai", 0, 100)
	ai.colony_houses = _integer(source, "colony_houses", "ai", 0, 1000)
	ai.island_border = _integer(source, "island_border", "ai", 0, max_level)
	ai.cut_off_ticks = _integer(source, "cut_off_ticks", "ai", 1, 1000000)
	ai.gather_loss = _integer(source, "gather_loss", "ai", 0, 1000)
	ai.gather_ticks = _integer(source, "gather_ticks", "ai", 1, 1000000)
	ai.island_posts = _integer(source, "island_posts", "ai", 1, 1000)
	ai.min_colony_land = _integer(source, "min_colony_land", "ai", 1, 1000)
	var special: Dictionary = _entry(source.get("peoples"), "ai.peoples")
	for people_def: PeopleDef in peoples:
		_parse_ai_plan(people_def, source, special.get(String(people_def.id), {}))
	for id: String in special:
		if not peoples.any(func(people_def: PeopleDef) -> bool: return String(people_def.id) == id):
			errors.append("ai.peoples: Unbekanntes Volk '%s'." % id)


## Vorgaben für ein Volk: Listen ersetzen die gemeinsamen, Zahlen kommen hinzu.
func _parse_ai_plan(people_def: PeopleDef, common: Dictionary, special: Dictionary) -> void:
	var path: String = "ai.%s" % people_def.id
	var merged: Dictionary = common.duplicate(true)
	for key: String in special:
		if key not in ["plan", "repeat", "core_steps", "limits", "shares", "tool_targets"]:
			errors.append("%s: Unbekannte Angabe '%s'." % [path, key])
		elif special[key] is Dictionary and merged.get(key) is Dictionary:
			merged[key].merge(special[key], true)
		else:
			merged[key] = special[key]
	var plan: AiRules.Plan = AiRules.Plan.new()
	plan.steps = _building_list(people_def, merged, "plan", path)
	plan.repeat = _building_list(people_def, merged, "repeat", path)
	plan.core_steps = _integer(merged, "core_steps", path, 0, maxi(0, plan.steps.size()))
	var after: int = _integer(merged, "island_after", path, plan.core_steps, maxi(plan.core_steps, plan.steps.size()))
	plan.island_steps = plan.steps.slice(0, after) + _building_list(people_def, merged, "island_extra", path) + plan.steps.slice(after)
	var shares: Dictionary = _entry(merged.get("shares"), path + ".shares")
	for key: String in shares:
		var parts: PackedStringArray = key.split(":")
		var type: int = _ware(parts[0], parts[0], path + ".shares")
		var user: BuildingDef = people_def.buildings.get(StringName(parts[1])) if parts.size() == 2 else null
		if type >= 0 and (user == null or user.work == null or user.work.input_for(type) == null):
			errors.append("%s.shares: '%s' passt nicht zusammen." % [path, key])
		plan.shares[StringName(key)] = _integer(shares, key, path + ".shares", 0, max_share)
	for key: String in ["limits", "tool_targets"]:
		var amounts: Dictionary = _entry(merged.get(key), "%s.%s" % [path, key])
		for id: String in amounts:
			var type: int = _ware(id, id, "%s.%s" % [path, key])
			if key == "limits":
				plan.limits[StringName(id)] = _integer(amounts, id, path + ".limits", 0, 100000)
			else:
				plan.tool_targets[StringName(id)] = _integer(amounts, id, path + ".tool_targets", 0, max_tool_target)
				if type >= 0 and not wares[type].is_tool:
					errors.append("%s.tool_targets: '%s' ist kein Werkzeug." % [path, id])
	ai.plans[people_def.id] = plan


func _building_list(people_def: PeopleDef, source: Dictionary, key: String, path: String) -> Array[StringName]:
	var result: Array[StringName] = []
	for id: Variant in _array(source, key, path):
		var def: BuildingDef = people_def.buildings.get(StringName(str(id)))
		if def == null or def.headquarters or def.military != null or (def.work == null and not def.storage):
			errors.append("%s.%s: '%s' ist für dieses Volk kein Betrieb und kein Lager." % [path, key, id])
		else:
			result.append(def.id)
	return result


func _check_file(source: Dictionary) -> void:
	if source.has("__error"):
		errors.append(str(source["__error"]))


func _entry(value: Variant, path: String) -> Dictionary:
	if value is Dictionary:
		return value
	errors.append("%s: Eintrag fehlt oder ist kein Objekt." % path)
	return {}


func _array(source: Dictionary, key: String, path: String) -> Array:
	if source.get(key) is Array:
		return source[key]
	errors.append("%s: Liste '%s' fehlt." % [path, key])
	return []


func _text(source: Dictionary, key: String, path: String) -> String:
	if source.get(key) is String and not str(source[key]).is_empty():
		return source[key]
	errors.append("%s: Text '%s' fehlt." % [path, key])
	return ""


func _integer(source: Dictionary, key: String, path: String, low: int, high: int) -> int:
	var value: Variant = source.get(key)
	if not (value is float or value is int):
		errors.append("%s: Zahl '%s' fehlt." % [path, key])
		return low
	var number: float = value
	if number != floorf(number) or number < low or number > high:
		errors.append("%s: '%s' = %s liegt nicht als Ganzzahl in %d bis %d." % [path, key, number, low, high])
		return low
	return int(number)
