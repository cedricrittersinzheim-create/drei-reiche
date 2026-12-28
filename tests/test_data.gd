extends TestCase


func _load(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _parse(terrain: Dictionary, rules: Dictionary, buildings: Dictionary) -> GameData:
	return GameData.from_dictionaries(terrain, rules, buildings, _load("res://data/wares.json"), _load("res://data/ai.json"))


func test_shipped_data_is_valid() -> void:
	var data: GameData = GameData.load_default()
	check_eq(data.errors, PackedStringArray(), "Fehlerliste")
	check_eq(data.building_order.size(), 29, "Anzahl baubarer Gebäude")
	check_eq(data.buildings.size(), 30, "Dazu das Hauptquartier")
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
	check(not GameData.from_dictionaries(terrain, rules, buildings, wares, _load("res://data/ai.json")).is_valid(), "Ware doppelt")

	var homeless: Dictionary = buildings.duplicate(true)
	homeless["buildings"].pop_back()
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
	for change: Array in [["plan", ["hauptquartier"]], ["plan", ["militaer_1"]], ["repeat", ["schloss"]], ["default_level", "unschlagbar"],
			["limits", {"silber": 3}], ["tool_targets", {"bretter": 1}], ["shares", {"kohle:foerster": 2}], ["samples", 0], ["reserve", 99], ["houses_per_post", 0]]:
		var broken: Dictionary = good.duplicate(true)
		broken[change[0]] = change[1]
		var data: GameData = GameData.from_dictionaries(_load("res://data/terrain.json"), _load("res://data/rules.json"),
			_load("res://data/buildings.json"), _load("res://data/wares.json"), broken)
		check(not data.is_valid(), "%s = %s" % change)
