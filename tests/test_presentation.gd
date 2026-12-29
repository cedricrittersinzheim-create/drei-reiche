extends TestCase
## Ton, Einstellungen und Einführung im echten Spiel.

var _tree: SceneTree
var _main: Main


func _open() -> void:
	SaveGame.directory = "user://test_presentation"
	UserSettings.path = "user://test_einstellungen.cfg"
	if FileAccess.file_exists(UserSettings.path):
		DirAccess.remove_absolute(UserSettings.path)
	_tree = Engine.get_main_loop()
	_main = (load("res://src/app/main.tscn") as PackedScene).instantiate()
	_tree.root.size = Vector2i(1600, 900)
	_tree.root.add_child(_main)
	await _frames(2)


func _close() -> void:
	_main.free()
	await _frames(1)


func _frames(count: int) -> void:
	for i: int in count:
		await _tree.process_frame


func _press(caption: String) -> void:
	for button: Button in _main.find_children("*", "Button", true, false):
		if button.text == caption and button.is_visible_in_tree():
			button.pressed.emit()
			await _frames(2)
			return
	check(false, "Knopf „%s“ ist zu sehen" % caption)


func test_every_sound_exists_and_is_used() -> void:
	var used: Dictionary[String, bool] = {}
	for sound: String in SoundBoard.PLAYLIST:
		used[sound] = true
	for entry: Array in WorldSound.WORK_SOUNDS.values():
		for sound: String in entry[0]:
			used[sound] = true
	for sound: String in WorldSound.HOUSE_SOUNDS.values():
		used[sound] = true
	for sound: String in ["klick", "setzen", "verboten", "meldung", "warnung", "alarm", "sieg", "niederlage", "wiese", "brandung",
			"baum_faellt", "haemmern_1", "haemmern_2", "schwerter_1", "schwerter_2"]:
		used[sound] = true
	for sound: String in used:
		var stream: AudioStream = load(SoundBoard.FOLDER % sound)
		check(stream != null and stream.get_length() > 0.05, "Klang %s ist vorhanden" % sound)
	for file: String in DirAccess.get_files_at("res://assets/sounds"):
		if file.ends_with(".ogg"):
			check(used.has(file.trim_suffix(".ogg")), "%s wird verwendet" % file)
	for sound: String in ["wiese", "brandung"]:
		check((load(SoundBoard.FOLDER % sound) as AudioStreamOggVorbis).loop, "%s läuft in Schleife" % sound)


func test_house_sounds_name_real_buildings() -> void:
	var data: GameData = GameData.load_default()
	for id: StringName in WorldSound.HOUSE_SOUNDS:
		check(data.buildings.has(id) and data.buildings[id].work.is_indoor(), "%s arbeitet im Haus" % id)
	for action: String in WorldSound.WORK_SOUNDS:
		check(data.buildings.values().any(func(def: GameData.BuildingDef) -> bool: return def.work != null and def.work.action == action),
			"Tätigkeit %s gibt es" % action)


func test_strikes_once_per_swing_at_any_speed() -> void:
	for steps: int in [1, 2, 4]:
		var heard: int = 0
		for timer: int in range(240, 0, -steps):
			heard += 1 if WorldSound._strikes(timer, steps) else 0
		check(heard in [19, 20], "%d Takte je Bild: %d Schläge" % [steps, heard])


func test_working_houses_smoke() -> void:
	await _open()
	_main.start_new_game(2024, 64, 1)
	var sim: GameSim = _main.view.sim
	var houses: Array[Building] = [SettlementBuilder.add(sim, 0, &"baeckerei", true), SettlementBuilder.add(sim, 0, &"saegewerk", true)]
	await _frames(2)
	check_eq(_main.view._traffic.drawn("smoke"), 0, "Ruhende Betriebe rauchen nicht")
	for house: Building in houses:
		house.product = sim.data.ware_index(&"brot")
	await _frames(2)
	check_eq(_main.view._traffic.drawn("smoke"), TrafficView.SMOKE_PUFFS, "Nur der Backofen raucht")
	for people: GameData.PeopleDef in sim.data.peoples:
		for id: StringName in people.buildings:
			if AssetLibrary.smoke_spot(id, people.id) != Vector3.INF:
				check(people.buildings[id].work != null and people.buildings[id].work.is_indoor(), "%s arbeitet im Haus" % id)
	await _close()


func test_volume_is_applied_and_kept() -> void:
	await _open()
	var sliders: SoundSettings = _main.find_children("*", "SoundSettings", true, false)[0]
	sliders.effects.value = 30.0
	sliders.music.value = 0.0
	var effects: int = AudioServer.get_bus_index(SoundBoard.EFFECTS)
	check(absf(db_to_linear(AudioServer.get_bus_volume_db(effects)) - 0.09) < 0.001, "Lautstärke der Geräusche")
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index(SoundBoard.MUSIC)), "Musik ist aus")
	await _close()
	var again: UserSettings = UserSettings.load_or_default()
	check_eq([again.effects, again.music], [30, 0], "Bleibt gespeichert")
	var file: FileAccess = FileAccess.open(UserSettings.path, FileAccess.WRITE)
	file.store_string("[ton]\neffekte=\"laut\"\nmusik=900\n")
	file.close()
	again = UserSettings.load_or_default()
	check_eq([again.effects, again.music], [80, 100], "Unsinnige Werte schaden nicht")


func test_music_plays_one_piece_after_another() -> void:
	await _open()
	var first: String = _main.sounds.current_piece()
	check_eq(first, SoundBoard.PLAYLIST[0], "Beginnt mit dem ersten Stück")
	for i: int in SoundBoard.PLAYLIST.size():
		_main.sounds._play_next_piece()
	check_eq(_main.sounds.current_piece(), first, "Fängt danach von vorn an")
	await _close()


## Spielt die Einführung vom Hauptmenü bis zum Ende.
func test_tutorial_from_start_to_end() -> void:
	await _open()
	await _press("Einführung")
	var view: GameView = _main.view
	var sim: GameSim = view.sim
	view.camera_rig.edge_scrolling = false
	check_eq(sim.map.starts.size(), 1, "Ohne Gegner")
	var tutorial: Tutorial = _main.find_children("*", "Tutorial", true, false)[0]
	# Bis hierher kann der Bildrand die Karte schon verschoben haben.
	tutorial._start_target = view.camera_rig.target
	check_eq(tutorial.current, 0, "Beginnt vorn")
	check(tutorial.get_viewport_rect().encloses(tutorial.get_global_rect()), "Liegt im Bild")
	var sound: WorldSound = view.find_children("*", "WorldSound", true, false)[0]
	# Je Schritt, was ein Spieler dafür täte.
	var actions: Array[Callable] = [
		func() -> void: view.camera_rig.target += Vector3(16.0, 0.0, 0.0),
		func() -> void: view.set_build_mode(true),
		func() -> void: _place_only(&"holzfaeller"),
		func() -> void: _connect_all(),
		func() -> void: _split_roads(),
		func() -> void: pass,
		func() -> void:
			_add(&"saegewerk")
			_add(&"foerster"),
		func() -> void: _add(&"steinmetz"),
		func() -> void: _main.hud._toggle_economy(),
		func() -> void: _add(&"militaer_1", _mountain()),
		func() -> void: _send_geologist(),
		func() -> void: _add(&"fischer"),
		func() -> void: _add(&"kohlemine"),
	]
	check_eq(actions.size(), tutorial.steps.size(), "Jeder Schritt wird gespielt")
	for i: int in actions.size():
		check_eq(tutorial.current, i, "Schritt „%s“ ist an der Reihe" % tutorial.steps[mini(i, tutorial.steps.size() - 1)].title)
		check(not tutorial.steps[i].is_done.call(), "„%s“ ist noch nicht getan" % tutorial.steps[i].title)
		actions[i].call()
		for wait: int in 400:
			if tutorial.steps[i].is_done.call():
				break
			for k: int in 20:
				sim.step()
			await _frames(1)
		check(tutorial.steps[i].is_done.call(), "„%s“ ist zu schaffen" % tutorial.steps[i].title)
		tutorial._since_check = 1.0
		await _frames(2)
	check_eq(tutorial._title.text, "Geschafft!", "Schlusswort")
	check(sound.played("faellen_1") + sound.played("faellen_2") > 0, "Axthiebe sind zu hören")
	check(sound.played("haemmern_1") + sound.played("haemmern_2") > 0, "Hammerschläge sind zu hören")
	# Die Simulation lief schneller als der Ton; der Geologe klopft noch weiter.
	_main.runner.speed = 4
	for i: int in 2000:
		if sound.played("picken_1") + sound.played("picken_2") > 0:
			break
		await _frames(1)
		OS.delay_msec(2)
	check(sound.played("picken_1") + sound.played("picken_2") > 0, "Der Geologe klopft")
	check(_main.sounds.last_played("meldung") >= 0, "Schritte werden quittiert")
	await _press("Einführung beenden")
	check(_main.find_children("*", "Tutorial", true, false).is_empty(), "Geschlossen")
	# In einer gewachsenen Siedlung bleibt nur das Umsehen.
	_main.hud.start_tutorial()
	tutorial = _main.find_children("*", "Tutorial", true, false)[0]
	view.camera_rig.target += Vector3(-16.0, 0.0, 0.0)
	tutorial._since_check = 1.0
	await _frames(2)
	check_eq(tutorial.current, tutorial.steps.size(), "Erledigtes wird übersprungen")
	await _close()


func _add(id: StringName, toward: int = HexGrid.NONE) -> void:
	check(SettlementBuilder.add(_main.view.sim, 0, id, false, toward) != null, "%s findet Platz" % id)


func _place_only(id: StringName) -> void:
	var sim: GameSim = _main.view.sim
	for node: int in sim.map.grid.nodes_in_radius(sim.map.starts[0], 7):
		if sim.map.grid.distance(node, sim.map.starts[0]) >= 5 and sim.check_placement(node, 0, id) == BuildRules.Reason.OK \
				and not sim.transport.rules.find_path(sim.map.grid.neighbor(node, HexGrid.Dir.SE), _hub(), 0).is_empty():
			_main.view.give_order(SimCommand.Kind.PLACE_BUILDING, node, id)
			return


func _hub() -> int:
	var sim: GameSim = _main.view.sim
	return sim.map.grid.neighbor(sim.map.starts[0], HexGrid.Dir.SE)


func _connect_all() -> void:
	var sim: GameSim = _main.view.sim
	for building: Building in sim.buildings.values():
		if building.node != sim.map.starts[0]:
			sim.queue(SimCommand.road(0, sim.transport.rules.find_path(sim.transport.houses.flag_of(building), _hub(), 0), false))


func _split_roads() -> void:
	var sim: GameSim = _main.view.sim
	for round: int in 3:
		for segment: RoadSegment in sim.transport.network.segments.values():
			for node: int in segment.path:
				if sim.rules.check_flag(node, 0) == BuildRules.Reason.OK:
					_main.view.give_order(SimCommand.Kind.PLACE_FLAG, node)
					sim.step()
					break


func _mountain() -> int:
	var sim: GameSim = _main.view.sim
	var best: Vector2i = Vector2i(sim.map.grid.count, HexGrid.NONE)
	for node: int in sim.map.grid.nodes_in_radius(sim.map.starts[0], 25):
		if sim.map.deposit_kind(node) == WorldMap.Deposit.COAL:
			best = mini_pair(best, Vector2i(sim.map.grid.distance(node, sim.map.starts[0]), node))
	return best.y


static func mini_pair(a: Vector2i, b: Vector2i) -> Vector2i:
	return a if a < b else b


## Zur Flagge, die der Kohle am nächsten liegt.
func _send_geologist() -> void:
	var sim: GameSim = _main.view.sim
	var goal: int = _mountain()
	var best: int = HexGrid.NONE
	for node: int in sim.transport.network.flags:
		if best == HexGrid.NONE or sim.map.grid.distance(node, goal) < sim.map.grid.distance(best, goal):
			best = node
	_main.view.give_order(SimCommand.Kind.SEND_GEOLOGIST, best)
