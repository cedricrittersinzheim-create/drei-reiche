extends TestCase

const K: Dictionary = SimCommand.Kind


func _play(sim: GameSim, ticks: int, seed_value: int) -> void:
	var rng: SimRng = SimRng.new(seed_value)
	for i: int in ticks:
		if rng.percent(40):
			var player: int = rng.below(sim.player_count())
			var near: PackedInt32Array = sim.map.grid.nodes_in_radius(sim.map.starts[player], 10)
			var kind: int = rng.below(K.size())
			sim.queue(SimCommand.create(kind, player, near[rng.below(near.size())],
				sim.data.building_order[rng.below(sim.data.building_order.size())]))
		sim.step()


func test_same_seed_and_commands_give_same_state() -> void:
	var data: GameData = GameData.load_default()
	var a: GameSim = GameSim.new_game(data, 1234, 64, 3)
	var b: GameSim = GameSim.new_game(data, 1234, 64, 3)
	check_eq(a.checksum(), b.checksum(), "Startzustand")
	_play(a, 2500, 7)
	_play(b, 2500, 7)
	check_eq(a.checksum(), b.checksum(), "Nach 2500 Takten")
	check(a.buildings.size() > 3, "Es wurde gebaut")
	var c: GameSim = GameSim.new_game(data, 1235, 64, 3)
	check(c.map.heights != b.map.heights, "Anderer Startwert, andere Karte")


## Feste Prüfsumme: schlägt an, wenn sich die Kartenerzeugung unbemerkt ändert
## oder eine Plattform anders rechnet.
func test_rng_reference_values() -> void:
	var rng: SimRng = SimRng.new(1)
	var values: Array[int] = [rng.next(), rng.next(), rng.next()]
	check_eq(values, [2693262067, 11749833, 2265367787], "Mulberry32 mit Startwert 1")


func test_building_occupies_footprint_and_demolition_frees_it() -> void:
	var sim: GameSim = flat_sim()
	var node: int = sim.map.grid.index(12, 12)
	var before: PackedByteArray = sim.rules.classes.duplicate()
	order(sim, K.PLACE_BUILDING, node, &"bauernhof")
	check_eq(sim.buildings.size(), 1, "Baustelle angelegt")
	check_eq(sim.map.object_kind.count(WorldMap.Obj.BUILDING_PART), 3, "Nebenflächen")
	var door: int = sim.map.grid.neighbor(node, HexGrid.Dir.SE)
	check_eq(sim.map.object_kind[door], WorldMap.Obj.FLAG, "Flagge am Eingang")
	order(sim, K.PLACE_BUILDING, node, &"brunnen")
	check_eq(sim.buildings.size(), 1, "Belegter Platz wird abgelehnt")
	order(sim, K.DEMOLISH, door)
	check_eq(sim.buildings.size(), 0, "Flagge weg, Baustelle weg")
	check_eq(sim.map.object_kind.count(WorldMap.Obj.NONE), sim.map.grid.count, "Karte wieder leer")
	check(before == sim.rules.classes, "Bauklassen wie zuvor")


func test_invalid_commands_change_nothing() -> void:
	var sim: GameSim = GameSim.new_game(GameData.load_default(), 3, 64, 2)
	var enemy: int = sim.map.starts[1]
	sim.step()
	var kinds: PackedByteArray = sim.map.object_kind.duplicate()
	order(sim, K.PLACE_FLAG, enemy)
	order(sim, K.PLACE_BUILDING, enemy, &"brunnen")
	order(sim, K.PLACE_BUILDING, sim.map.starts[0], &"gibtsnicht")
	order(sim, K.DEMOLISH, enemy)
	order(sim, K.PLACE_FLAG, -5)
	order(sim, K.PLACE_FLAG, 9999999)
	sim.queue(SimCommand.create(K.PLACE_FLAG, 9, enemy))
	sim.step()
	check(kinds == sim.map.object_kind, "Karte unverändert")
	check_eq(sim.buildings.size(), 2, "Nur die beiden Hauptquartiere")
	check(not sim.take_events().is_empty(), "Ablehnung wird gemeldet")


func test_trees_grow_to_full_size() -> void:
	var sim: GameSim = GameSim.new_game(GameData.load_default(), 21, 64, 1)
	var young: int = 0
	var trees: int = sim.map.object_kind.count(WorldMap.Obj.TREE)
	for node: int in sim.map.grid.count:
		if sim.map.object_kind[node] == WorldMap.Obj.TREE and sim.map.tree_stage(node) < 3:
			young += 1
	check(young > 0, "Es gibt junge Bäume")
	for i: int in sim.data.tree_growth_max * 3 + 1:
		sim.step()
	for node: int in sim.map.grid.count:
		if sim.map.object_kind[node] == WorldMap.Obj.TREE:
			check_eq(sim.map.tree_stage(node), 3, "Baum %d ausgewachsen" % node)
	check_eq(sim.map.object_kind.count(WorldMap.Obj.TREE), trees, "Kein Baum verschwunden oder entstanden")


func test_fog_states_and_overlapping_sources() -> void:
	var vision: Vision = Vision.new(HexGrid.new(30, 30))
	var node: int = vision.grid.index(15, 15)
	check_eq(vision.state_of(node), Vision.State.UNKNOWN, "Anfangs unentdeckt")
	vision.add_source(1, node, 4)
	vision.add_source(2, vision.grid.index(17, 15), 4)
	check_eq(vision.state_of(node), Vision.State.VISIBLE, "Sichtbar")
	vision.remove_source(1)
	check_eq(vision.state_of(node), Vision.State.VISIBLE, "Zweite Quelle hält die Sicht")
	check_eq(vision.state_of(vision.grid.index(11, 15)), Vision.State.EXPLORED, "Nur noch erkundet")
	vision.remove_source(2)
	check_eq(vision.state_of(node), Vision.State.EXPLORED, "Erkundet bleibt erkundet")
	check_eq(vision.state_of(0), Vision.State.UNKNOWN, "Ferne bleibt unentdeckt")


func test_save_and_load_restore_exact_state() -> void:
	var data: GameData = GameData.load_default()
	var original: GameSim = GameSim.new_game(data, 77, 64, 2)
	_play(original, 1500, 3)
	# Ein noch nicht ausgeführter Befehl muss ebenfalls überleben.
	original.queue(SimCommand.create(K.DEV_ADD_SCOUT, 0, original.map.starts[1]))
	var result: SaveGame.LoadResult = SaveGame.decode(data, SaveGame.encode(original))
	check_eq(result.error, "", "Laden ohne Fehler")
	check_eq(result.sim.checksum(), original.checksum(), "Zustand direkt nach dem Laden")
	_play(original, 2500, 4)
	_play(result.sim, 2500, 4)
	check_eq(result.sim.checksum(), original.checksum(), "Gleicher Verlauf nach dem Laden")


func test_save_file_roundtrip_and_damage() -> void:
	var data: GameData = GameData.load_default()
	var sim: GameSim = GameSim.new_game(data, 8, 48, 1)
	SaveGame.directory = "user://test_simulation"
	check_eq(SaveGame.save(sim, "test_automatisch"), "", "Speichern")
	var path: String = SaveGame.path_for("test_automatisch")
	var loaded: SaveGame.LoadResult = SaveGame.load_slot(data, "test_automatisch")
	check_eq(loaded.sim.checksum(), sim.checksum(), "Datei geladen")
	DirAccess.remove_absolute(path)
	check(SaveGame.load_slot(data, "test_automatisch").sim == null, "Fehlende Datei")

	check(SaveGame.decode(data, PackedByteArray()).sim == null, "Leere Datei")
	check(SaveGame.decode(data, "kein Spielstand".to_utf8_buffer()).sim == null, "Fremde Datei")
	var header: Dictionary = bytes_to_var(SaveGame.encode(sim))
	header["version"] = 999
	check(SaveGame.decode(data, var_to_bytes(header)).error.contains("999"), "Unbekannte Version")
	header["version"] = SaveGame.VERSION
	header["sha256"] = PackedByteArray([1, 2, 3])
	check(SaveGame.decode(data, var_to_bytes(header)).error.contains("beschädigt"), "Falsche Prüfsumme")
