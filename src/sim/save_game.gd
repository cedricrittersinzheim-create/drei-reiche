class_name SaveGame
extends RefCounted
## Versionierte Spielstände: Kennung, Version, Prüfsumme, komprimierte Daten.

const MAGIC: String = "DREIREICHE"
const VERSION: int = 8
const QUICK_SLOT: String = "schnell"
const AUTO_SLOT: String = "auto"

## Tests lenken den Ordner um, damit sie nie echte Spielstände anfassen.
static var directory: String = "user://spielstaende"


class LoadResult:
	extends RefCounted
	var sim: GameSim = null
	var error: String = ""


static func path_for(slot: String) -> String:
	return "%s/%s.sav" % [directory, slot]


static func exists(slot: String) -> bool:
	return FileAccess.file_exists(path_for(slot))


static func encode(sim: GameSim) -> PackedByteArray:
	var raw: PackedByteArray = var_to_bytes(sim.to_dict())
	return var_to_bytes({
		"magic": MAGIC,
		"version": VERSION,
		"size": raw.size(),
		"sha256": _sha256(raw),
		"payload": raw.compress(FileAccess.COMPRESSION_ZSTD),
	})


static func decode(game_data: GameData, bytes: PackedByteArray) -> LoadResult:
	var result: LoadResult = LoadResult.new()
	# Mindestens Typkennung und Länge; verhindert Fehler bei leeren Dateien.
	if bytes.size() < 8 or bytes.decode_u32(0) != TYPE_DICTIONARY:
		result.error = "Die Datei ist kein Spielstand."
		return result
	var header: Variant = bytes_to_var(bytes)
	if not header is Dictionary or header.get("magic") != MAGIC:
		result.error = "Die Datei ist kein Spielstand."
		return result
	var version: int = header["version"]
	if version < 1 or version > VERSION:
		result.error = "Spielstand-Version %s wird nicht unterstützt (höchstens %d)." % [version, VERSION]
		return result
	var payload: PackedByteArray = header["payload"]
	var raw: PackedByteArray = payload.decompress(header["size"], FileAccess.COMPRESSION_ZSTD)
	if _sha256(raw) != header["sha256"]:
		result.error = "Der Spielstand ist beschädigt."
		return result
	var state: Dictionary = bytes_to_var(raw)
	if version < 2:
		_upgrade_to_2(game_data, state)
	if version < 3:
		_upgrade_to_3(game_data, state)
	if version < 4:
		_upgrade_to_4(game_data, state)
	if version < 5:
		_upgrade_to_5(game_data, state)
	if version < 6:
		_upgrade_to_6(game_data, state)
	if version < 7:
		_upgrade_to_7(game_data, state)
	if version < 8:
		# Seit Version 8 stechen auch auf anderen Karten abgeschnittene Gegner in See.
		for brain: Array in state["ai"]:
			brain.append(false)
	result.sim = GameSim.from_dict(game_data, state)
	if version < 4:
		result.sim.claim_start_territory()
		result.sim.rules.update()
		DepositPlacer.place(result.sim.rules, result.sim.map_seed)
		# Fischgründe und Wild hängen an den neuen Vorkommen.
		result.sim.economy.wildlife = Wildlife.new(result.sim.transport.rules, result.sim.map_seed)
		result.sim.economy.wildlife.populate()
	if version < 3:
		result.sim.add_missing_headquarters()
	if version < 5:
		# Bisher sah der Spieler auch im Nebel den wahren Stand.
		for sight: Vision in result.sim.vision:
			for node: int in result.sim.map.grid.count:
				if sight.state_of(node) == Vision.State.EXPLORED:
					result.sim.remember(sight, [node])
			sight.forgotten.clear()
	return result


## Version 7 brachte drei Völker und vier Waren. Alle alten Reiche gehören zum
## ersten Volk, dessen Gebäude unverändert sind.
static func _upgrade_to_7(game_data: GameData, state: Dictionary) -> void:
	var count: int = game_data.wares.size()
	var transport: Dictionary = state["transport"]
	var peoples: Array[String] = []
	for player: Dictionary in state["vision"]:
		peoples.append(String(game_data.peoples[0].id))
	transport["peoples"] = peoples
	state["landscape"] = WorldMap.Landscape.MIXED
	for key: String in ["created", "delivered", "used", "lost"]:
		transport[key] = _widened(transport[key], count)
	transport["ranks"] = _more_ranks(transport["ranks"], count)
	for settings: Array in transport["settings"]:
		var limits: PackedInt32Array = settings[0]
		while limits.size() < count:
			limits.append(PlayerSettings.NO_LIMIT)
		settings[0] = limits
		settings[1] = _widened([settings[1]], count)[0]
		settings.append(game_data.default_ships)
	for house: Array in transport["houses"]:
		var amounts: Array = _widened([house[5], house[6]], count)
		house[5] = amounts[0]
		house[6] = amounts[1]
		house.append([])
	for settler: Array in state["economy"]["settlers"]:
		settler.append(0)
	for brain: Array in state["ai"]:
		brain.append(HexGrid.NONE)
		brain.append(0)
	state["shipping"] = {"ships": [], "voyages": [], "next_ship_id": 1, "next_voyage_id": 1}


## Neue Waren reihen sich hinten in die Transportreihenfolge ein.
static func _more_ranks(lists: Array, count: int) -> Array[PackedInt32Array]:
	var result: Array[PackedInt32Array] = []
	for old: PackedInt32Array in lists:
		var wide: PackedInt32Array = old.duplicate()
		while wide.size() < count:
			wide.append(wide.size())
		result.append(wide)
	return result


## Version 6 brachte Computergegner. In alten Partien erwachen die bisher
## untätigen Reiche auf mittlerer Stufe; der Friede beginnt dann erst.
static func _upgrade_to_6(game_data: GameData, state: Dictionary) -> void:
	var brains: Array[Array] = []
	for player: int in range(1, (state["vision"] as Array).size()):
		if state["transport"]["realms"][player] != Houses.Realm.DEFEATED:
			brains.append(AiPlayer.fresh_state(player, game_data.ai.default_level, state["seed"], state["tick"]))
	state["ai"] = brains


## Version 5 brachte Militär und Gebiet. Sicht und Startgebiet hängen nun am
## Hauptquartier, das eine Anfangsbesatzung bekommt.
static func _upgrade_to_5(game_data: GameData, state: Dictionary) -> void:
	var players: Array = state["vision"]
	var realms: PackedByteArray = PackedByteArray()
	realms.resize(players.size())
	var main_house: PackedInt32Array = PackedInt32Array()
	main_house.resize(players.size())
	for house: Array in state["transport"]["houses"]:
		var troops: PackedInt32Array = PackedInt32Array()
		var is_main: bool = game_data.buildings[StringName(str(house[1]))].headquarters
		if is_main:
			troops.resize(game_data.ranks.size())
			troops[0] = game_data.start_soldiers
			realms[house[3]] = Houses.Realm.ALIVE
			main_house[house[3]] = house[0]
		house.append_array([[], troops, is_main, true, 0, 0, 0])
	state["transport"]["realms"] = realms
	for settings: Array in state["transport"]["settings"]:
		settings.append_array([game_data.border_level, game_data.interior_level, game_data.reserve])
	for settler: Array in state["economy"]["settlers"]:
		settler.append_array([0, 0, 0, 0, 0])
	for player: int in players.size():
		var old: PackedInt32Array = players[player]["sources"]
		var sources: PackedInt32Array = PackedInt32Array()
		for i: int in range(0, old.size(), 3):
			if old[i] != 0:
				sources.append_array(old.slice(i, i + 3))
			elif main_house[player] != 0:
				sources.append_array([main_house[player], old[i + 1], game_data.start_territory_radius + game_data.vision_margin])
		players[player]["sources"] = sources
		var count: int = (state["heights"] as PackedByteArray).size()
		for key: String in ["known_owner", "known_kind", "known_look", "known_road"]:
			var empty: PackedByteArray = PackedByteArray()
			empty.resize(count)
			if key == "known_owner":
				empty.fill(WorldMap.NO_OWNER)
			players[player][key] = empty
	var fallen: PackedInt32Array = PackedInt32Array()
	fallen.resize(players.size())
	state["military"] = {"fallen": fallen, "winner": -1}


## Version 4 brachte Nahrung, Bergbau, Metall und Werkzeuge. Das Hauptquartier
## bekommt die neuen Anfangswaren, wer schon arbeitet, sein Werkzeug.
static func _upgrade_to_4(game_data: GameData, state: Dictionary) -> void:
	var count: int = game_data.wares.size()
	var transport: Dictionary = state["transport"]
	var players: Array = state["vision"]
	var settings: Array[Array] = []
	for player: int in players.size():
		settings.append(PlayerSettings.new(game_data).to_array())
	transport["settings"] = settings
	for key: String in ["created", "delivered", "used", "lost"]:
		transport[key] = _widened(transport[key], count)
	transport["ranks"] = _more_ranks(transport["ranks"], count)
	var crafting: Dictionary[int, Array] = {}
	for house: Array in transport["houses"]:
		var old_count: int = (house[5] as PackedInt32Array).size()
		var amounts: Array = _widened([house[5], house[6]], count)
		house[5] = amounts[0]
		house[6] = amounts[1]
		if house.size() < 15:
			house.append_array([Building.NOTHING, 0])
		if game_data.buildings[StringName(str(house[1]))].headquarters:
			for type: int in range(old_count, count):
				house[5][type] = game_data.start_wares[type]
				transport["created"][house[3]][type] += game_data.start_wares[type]
		crafting[house[0]] = house
	for settler: Array in state["economy"]["settlers"]:
		settler.append_array([Settler.NOTHING, HexGrid.NONE, 0, 0])
		var house: Array = crafting.get(settler[4], [])
		if house.is_empty() or settler[2] != Settler.Job.WORKER:
			continue
		var work: GameData.WorkDef = game_data.buildings[StringName(str(house[1]))].work
		settler[13] = work.tool
		transport["created"][house[3]][work.tool] += 1
		if work.is_indoor() and settler[3] == Settler.Task.INSIDE and settler[9] > 0:
			house[14] = work.outputs[0]
	var empty: PackedByteArray = PackedByteArray()
	empty.resize((state["heights"] as PackedByteArray).size())
	state["deposit"] = empty
	state["economy"]["wildlife"] = {"animals": [], "next_id": 1}
	state["economy"]["signs"] = []


static func _widened(lists: Array, count: int) -> Array[PackedInt32Array]:
	var result: Array[PackedInt32Array] = []
	for old: PackedInt32Array in lists:
		var wide: PackedInt32Array = old.duplicate()
		wide.resize(count)
		result.append(wide)
	return result


## Version 3 brachte Hauptquartier, Siedler und Betriebe. Baustellen beginnen
## von vorn, Straßen, Träger und Waren bleiben.
static func _upgrade_to_3(game_data: GameData, state: Dictionary) -> void:
	var transport: Dictionary = state["transport"]
	var houses: Array[Array] = []
	for old: Array in state["buildings"]:
		var building: Building = Building.create(old[0], StringName(str(old[1])), old[2], old[3], game_data.wares.size())
		if game_data.buildings[building.type].size in [BuildRules.BuildClass.MEDIUM, BuildRules.BuildClass.LARGE, BuildRules.BuildClass.HARBOR]:
			building.phase = Building.Phase.LEVELING
		houses.append(building.to_array())
	transport["houses"] = houses
	transport["routes_changed"] = false
	transport["used"] = transport["delivered"].duplicate(true)
	for segment: Array in transport["network"]["segments"]:
		segment.append_array([0, 0, false])
	for carrier: Array in transport["carriers"]:
		carrier.append(0)
	for ware: Array in transport["wares"]:
		ware.append(0)
	state["economy"] = {"settlers": [], "next_settler_id": 1, "next_building_id": state["next_building_id"]}


## Version 2 brachte Straßen und Waren. Vorhandene Flaggen werden übernommen.
static func _upgrade_to_2(game_data: GameData, state: Dictionary) -> void:
	for command: Array in state["commands"]:
		command.append_array([PackedInt32Array(), 0])
	var kinds: PackedByteArray = state["object_kind"]
	var owners: PackedByteArray = state["object_data"]
	var flags: Array[Array] = []
	for node: int in kinds.size():
		if kinds[node] == WorldMap.Obj.FLAG:
			flags.append(RoadFlag.create(node, owners[node]).to_array())
	var order: PackedInt32Array = PackedInt32Array()
	for type: int in game_data.wares.size():
		order.append(type)
	var zeros: PackedInt32Array = PackedInt32Array()
	zeros.resize(order.size())
	var ranks: Array[PackedInt32Array] = []
	var counts: Array[Array] = [[], [], []]
	var players: Array = state["vision"]
	for player: int in players.size():
		ranks.append(order.duplicate())
		for list: Array in counts:
			list.append(zeros.duplicate())
	state["transport"] = {
		"network": {"flags": flags, "segments": [], "next_segment_id": 1},
		"wares": [], "carriers": [], "next_ware_id": 1, "next_carrier_id": 1,
		"ranks": ranks, "created": counts[0], "delivered": counts[1], "lost": counts[2],
	}


## Schreibt erst eine Zwischendatei, damit ein Abbruch den alten Stand nicht zerstört.
static func save(sim: GameSim, slot: String) -> String:
	DirAccess.make_dir_recursive_absolute(directory)
	var target: String = path_for(slot)
	var file: FileAccess = FileAccess.open(target + ".neu", FileAccess.WRITE)
	if file == null:
		return "Speichern fehlgeschlagen: %s" % error_string(FileAccess.get_open_error())
	file.store_buffer(encode(sim))
	var write_error: int = file.get_error()
	file.close()
	if write_error == OK:
		write_error = DirAccess.rename_absolute(target + ".neu", target)
	return "" if write_error == OK else "Speichern fehlgeschlagen: %s" % error_string(write_error)


static func load_slot(game_data: GameData, slot: String) -> LoadResult:
	if not exists(slot):
		var missing: LoadResult = LoadResult.new()
		missing.error = "Kein Spielstand vorhanden."
		return missing
	return decode(game_data, FileAccess.get_file_as_bytes(path_for(slot)))


static func _sha256(bytes: PackedByteArray) -> PackedByteArray:
	var hashing: HashingContext = HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	if not bytes.is_empty():
		hashing.update(bytes)
	return hashing.finish()
