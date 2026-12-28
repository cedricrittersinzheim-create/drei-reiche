extends TestCase


func _load(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _parse(terrain: Dictionary, rules: Dictionary, buildings: Dictionary) -> GameData:
	return GameData.from_dictionaries(terrain, rules, buildings, _load("res://data/wares.json"), _load("res://data/ai.json"), _load("res://data/peoples.json"))


func test_shipped_data_is_valid() -> void:
	var data: GameData = GameData.load_default()
	check_eq(data.errors, PackedStringArray(), "Fehlerliste")
	check_eq(data.building_order.size(), 33, "Anzahl baubarer Gebäude")
	check_eq(data.buildings.size(), 34, "Dazu das Hauptquartier")
	check_eq(data.terrains.size(), WorldMap.TERRAIN_COUNT, "Anzahl Untergründe")


func test_broken_data_is_rejected_with_reason() -> void:
	var terrain: Dictionary = _load("res://data/terrain.json")
	var rules: Dictionary = _load("res://data/rules.json")
	var buildings: Dictionary = _load("res://data/buildings.json")

	var bad_size: Dictionary = buildings.duplicate(true)
	bad_size["buildings"][0]["size"] = "riesig"
	check(not _parse(terrain, rules, bad_size).is_valid(), "Unbekannte Größe")

	var twice: Dictionary = buildings.duplicate(true)
	twice["buildings"].append(twice["buildings"][0])
	check(not _parse(terrain, rules, twice).is_valid(), "Doppelte Kennung")

	var free: Dictionary = buildings.duplicate(true)
	free["buildings"][0]["cost"] = {"bretter": 0, "steine": 0}
	check(not _parse(terrain, rules, free).is_valid(), "Leere Baukosten")

	var fraction: Dictionary = rules.duplicate(true)
	fraction["ticks_per_second"] = 20.5
	check(not _parse(terrain, fraction, buildings).is_valid(), "Kommazahl als Takt")

	var loose: Dictionary = rules.duplicate(true)
	loose["slope"]["large"]["direct"] = 9
	check(not _parse(terrain, loose, buildings).is_valid(), "Groß lockerer als mittel")

	var crowded: Dictionary = rules.duplicate(true)
	crowded["transport"]["flag_capacity"] = 9
	check(not _parse(terrain, crowded, buildings).is_valid(), "Mehr Waren je Flagge als erlaubt")

	var wares: Dictionary = _load("res://data/wares.json")
	wares["wares"].append(wares["wares"][0])
	check(not GameData.from_dictionaries(terrain, rules, buildings, wares, _load("res://data/ai.json"), _load("res://data/peoples.json")).is_valid(), "Ware doppelt")

	var homeless: Dictionary = buildings.duplicate(true)
	homeless["buildings"] = homeless["buildings"].filter(func(entry: Dictionary) -> bool: return not entry.has("headquarters"))
	check(not _parse(terrain, rules, homeless).is_valid(), "Kein Hauptquartier")
	for change: Array in [["action", "zaubern"], ["outputs", ["silber"]], ["outputs", []], ["tool", "bretter"], ["output_tools", true], ["work_ticks", 0], ["radius", 99]]:
		var idle: Dictionary = buildings.duplicate(true)
		for entry: Dictionary in idle["buildings"]:
			if entry["id"] == "holzfaeller":
				entry["work"][change[0]] = change[1]
		check(not _parse(terrain, rules, idle).is_valid(), "Holzfäller mit %s = %s" % change)
	var odd_stock: Dictionary = rules.duplicate(true)
	odd_stock["start"]["wares"]["silber"] = 3
	check(not _parse(terrain, odd_stock, buildings).is_valid(), "Unbekannte Ware im Anfangsbestand")

	var missing: Dictionary = rules.duplicate(true)
	missing.erase("harbor")
	var result: GameData = _parse(terrain, missing, buildings)
	check(not result.is_valid(), "Fehlender Abschnitt")
	check("\n".join(result.errors).contains("rules.harbor"), "Fehlertext nennt die Stelle")

	var swapped: Dictionary = terrain.duplicate(true)
	swapped["terrains"].reverse()
	check(not _parse(swapped, rules, buildings).is_valid(), "Falsche Reihenfolge der Untergründe")


func test_broken_ai_rules_are_rejected() -> void:
	var good: Dictionary = _load("res://data/ai.json")
	for change: Array in [["plan", ["hauptquartier"]], ["plan", ["militaer_1"]], ["plan", ["ziegelei"]], ["peoples", {"sonnenau": {"plan": ["imkerei"]}}], ["peoples", {"zwerge": {}}], ["peoples", {"sonnenau": {"laune": 3}}], ["repeat", ["schloss"]], ["default_level", "unschlagbar"],
			["limits", {"silber": 3}], ["tool_targets", {"bretter": 1}], ["shares", {"kohle:foerster": 2}], ["samples", 0], ["reserve", 99], ["houses_per_post", 0]]:
		var broken: Dictionary = good.duplicate(true)
		broken[change[0]] = change[1]
		var data: GameData = GameData.from_dictionaries(_load("res://data/terrain.json"), _load("res://data/rules.json"),
			_load("res://data/buildings.json"), _load("res://data/wares.json"), broken, _load("res://data/peoples.json"))
		check(not data.is_valid(), "%s = %s" % change)


func test_peoples_differ_where_the_data_says_so() -> void:
	var data: GameData = GameData.load_default()
	check_eq(data.peoples.size(), 3, "Drei Völker")
	var home: GameData.PeopleDef = data.people(&"eichmark")
	var coast: GameData.PeopleDef = data.people(&"nebelfjord")
	var desert: GameData.PeopleDef = data.people(&"sonnenau")
	check_eq(data.people(&"").id, home.id, "Ohne Angabe das erste Volk")
	check(home.buildings.has(&"koehlerei") and not coast.buildings.has(&"koehlerei"), "Köhler gibt es nur in Eichmark")
	check(not coast.buildings.has(&"schweinezucht") and desert.buildings.has(&"schweinezucht"), "Nebelfjord hält keine Schweine")
	check_eq(coast.buildings[&"brauerei"].name, "Metsiederei", "Eigener Name")
	check_eq(coast.buildings[&"brauerei"].work.work_ticks, home.buildings[&"brauerei"].work.work_ticks, "Nicht genannte Angaben bleiben")
	check_eq(coast.buildings[&"brauerei"].work.outputs, PackedInt32Array([data.ware_index(&"met")]), "Met statt Bier")
	check(home.buildings[&"brauerei"].work.outputs != coast.buildings[&"brauerei"].work.outputs, "Eichmark braut weiter Bier")
	check(desert.buildings[&"kohlemine"].work.input_for(data.ware_index(&"datteln")) != null, "Bergleute in Sonnenau essen Datteln")
	check_eq(home.uses[data.ware_index(&"ziegel")], 0, "Eichmark kennt keine Ziegel")
	for people: GameData.PeopleDef in data.peoples:
		check(people.buildings.has(data.headquarters), people.name + ": Hauptquartier")
		for type: int in people.recruits:
			check(_can_make(people, type), "%s stellt %s selbst her" % [people.name, data.wares[type].name])
		for def: GameData.BuildingDef in people.buildings.values():
			for id: StringName in def.cost:
				check(_can_make(people, data.ware_index(id)), "%s stellt %s selbst her" % [people.name, id])
			if def.work == null:
				continue
			for input: GameData.InputDef in def.work.inputs:
				for type: int in input.types:
					check(_can_make(people, type), "%s: Zutat %s ist herstellbar" % [people.name, data.wares[type].name])


static func _can_make(people: GameData.PeopleDef, type: int) -> bool:
	for def: GameData.BuildingDef in people.buildings.values():
		if def.work != null and def.work.outputs.has(type):
			return true
	return false


func test_broken_peoples_are_rejected() -> void:
	for change: Array in [["recruits", ["kohle"]], ["recruits", []], ["start_wares", {"silber": 1}], ["id", "nebelfjord"], ["name", ""],
			["changes", {"schloss": {"name": "Schloss"}}], ["changes", {"imkerei": {"name": "Fremd"}}], ["changes", {"muehle": {"size": "small"}}],
			["changes", {"muehle": {"cost": {}}}], ["changes", {"muehle": {"work": {"outputs": ["silber"]}}}], ["changes", {"hauptquartier": {"name": "Zelt"}}]]:
		var broken: Dictionary = _load("res://data/peoples.json")
		broken["peoples"][0][change[0]] = change[1]
		var data: GameData = GameData.from_dictionaries(_load("res://data/terrain.json"), _load("res://data/rules.json"),
			_load("res://data/buildings.json"), _load("res://data/wares.json"), _load("res://data/ai.json"), broken)
		check(not data.is_valid(), "%s = %s" % change)
	var closed: Dictionary = _load("res://data/buildings.json")
	for entry: Dictionary in closed["buildings"]:
		if entry["id"] == "militaer_1":
			entry["peoples"] = ["eichmark"]
	check(not _parse(_load("res://data/terrain.json"), _load("res://data/rules.json"), closed).is_valid(), "Militärgebäude nur für ein Volk")
