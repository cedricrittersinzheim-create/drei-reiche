extends TestCase
## Bedient das echte Spiel (Hauptszene) über Maus- und Tastenereignisse.

var _tree: SceneTree
var _main: Main


func _open(size: int = 64) -> void:
	SaveGame.directory = "user://test_app"
	_tree = Engine.get_main_loop()
	_main = (load("res://src/app/main.tscn") as PackedScene).instantiate()
	_tree.root.size = Vector2i(1600, 900)
	_tree.root.add_child(_main)
	await _frames(2)
	_main.start_new_game(2024, size, 2)
	_main.view.camera_rig.edge_scrolling = false
	await _frames(2)


func _close() -> void:
	_main.free()
	await _frames(1)


func _frames(count: int) -> void:
	for i: int in count:
		await _tree.process_frame


func _ticks(count: int) -> void:
	var goal: int = _main.view.sim.tick + count
	while _main.view.sim.tick < goal:
		await _tree.process_frame


func _key(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.physical_keycode = key
		event.pressed = pressed
		_tree.root.push_input(event)
	await _frames(2)


func _screen_of(node: int) -> Vector2:
	return _main.view.camera_rig.camera.unproject_position(_main.view.space.node_position(node))


func _point_at(node: int) -> void:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.position = _screen_of(node)
	event.global_position = event.position
	_tree.root.push_input(event)
	await _frames(2)


func _click(node: int, button: MouseButton, shift: bool = false) -> void:
	await _point_at(node)
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.position = _screen_of(node)
		event.global_position = event.position
		event.button_index = button
		event.shift_pressed = shift
		event.pressed = pressed
		_tree.root.push_input(event)
	await _ticks(2)


## Freier Bauplatz abseits der Mitte.
func _free_site(size: int) -> int:
	var sim: GameSim = _main.view.sim
	for radius: int in range(4, 8):
		for node: int in sim.map.grid.ring(sim.map.starts[0], radius):
			if sim.rules.check_building(node, 0, size) == BuildRules.Reason.OK:
				return node
	return HexGrid.NONE


func test_menu_starts_and_game_opens() -> void:
	await _open()
	check(_main.view != null and _main.hud != null, "Spiel und Oberfläche vorhanden")
	_main.show_menu()
	await _frames(3)
	check(_main.view == null and _main.hud == null, "Hauptmenü beendet die Partie")
	await _close()


func test_menu_chooses_opponents_and_level() -> void:
	SaveGame.directory = "user://test_app"
	_tree = Engine.get_main_loop()
	_main = (load("res://src/app/main.tscn") as PackedScene).instantiate()
	_tree.root.add_child(_main)
	await _frames(2)
	var menu: MainMenu = _main._menu
	menu._opponents.select(2)
	menu._level.select(2)
	menu._people.select(1)
	menu._landscape.select(WorldMap.Landscape.ISLANDS)
	menu._explain()
	check(menu._about.text.contains("Küstenvolk") and menu._about.text.contains("Insel"), "Das Menü erklärt die Auswahl")
	menu._seed.text = "2024"
	menu._start()
	await _frames(2)
	var sim: GameSim = _main.view.sim
	check_eq(sim.ai.size(), 2, "Zwei Computergegner")
	check_eq(sim.transport.houses.peoples, [&"nebelfjord", &"sonnenau", &"eichmark"] as Array[StringName], "Jedes Volk einmal")
	check_eq(sim.map.landscape, WorldMap.Landscape.ISLANDS, "Gewählte Landschaft")
	for brain: AiPlayer in sim.ai:
		check(brain.player != 0, "Den Spieler steuert niemand sonst")
		check_eq(brain.level, 2, "Gewählte Stufe")
	for i: int in 900:
		sim.step()
	check_eq(sim.buildings.values().filter(func(b: Building) -> bool: return b.player == 0).size(), 1, "Der Spieler hat nur sein Hauptquartier")
	check(sim.buildings.size() > 5, "Die Gegner bauen")
	await _frames(3)
	await _close()


func test_game_without_opponents_goes_on() -> void:
	await _open()
	_main.start_new_game(2024, 64, 1)
	await _frames(2)
	for i: int in 200:
		_main.view.sim.step()
	check_eq(_main.view.sim.military.winner, -1, "Ohne Gegner gibt es keinen Sieger")
	await _frames(3)
	await _close()


func test_mouse_picks_the_node_under_the_cursor() -> void:
	await _open()
	var view: GameView = _main.view
	for yaw: float in [0.0, 0.8, 2.6]:
		for distance: float in [12.0, 35.0, 70.0]:
			view.camera_rig.yaw = yaw
			view.camera_rig.distance = distance
			view.camera_rig.snap()
			for node: int in view.sim.map.grid.nodes_in_radius(view.sim.map.starts[0], 3):
				check_eq(view.pick(_screen_of(node)), node, "Drehung %.1f, Abstand %d" % [yaw, distance])
	await _close()


func test_build_and_demolish_with_mouse_and_keys() -> void:
	await _open()
	var view: GameView = _main.view
	var sim: GameSim = view.sim
	var node: int = _free_site(BuildRules.BuildClass.MEDIUM)
	await _key(KEY_SPACE)
	check(view.build_mode, "Leertaste öffnet den Baumodus")
	view.select_tool(GameView.Tool.BUILDING, &"saegewerk")
	await _click(node, MOUSE_BUTTON_LEFT)
	check_eq(sim.buildings.size(), 3, "Linksklick steckt ein Gebäude ab")
	check_eq(sim.map.object_kind[node], WorldMap.Obj.BUILDING, "Gebäude steht am gezeigten Knoten")
	await _click(node, MOUSE_BUTTON_RIGHT)
	check_eq(view.tool, GameView.Tool.NONE, "Rechtsklick legt das Werkzeug weg")
	var far: int = HexGrid.NONE
	for near: int in sim.map.grid.nodes_in_radius(sim.map.starts[0], 6):
		if sim.map.grid.distance(near, node) > 4 and sim.rules.check_flag(near, 0) == BuildRules.Reason.OK:
			far = near
	await _key(KEY_F)
	await _click(far, MOUSE_BUTTON_LEFT)
	check_eq(sim.map.object_kind[far], WorldMap.Obj.FLAG, "Flagge gesetzt")
	await _key(KEY_X)
	await _click(far, MOUSE_BUTTON_LEFT)
	await _click(node, MOUSE_BUTTON_LEFT)
	check_eq(sim.map.object_kind[far], WorldMap.Obj.NONE, "Flagge abgerissen")
	check_eq(sim.buildings.size(), 2, "Baustelle abgerissen")
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE)
	check(not view.build_mode, "Escape verlässt Werkzeug und Baumodus")
	await _close()


func test_build_road_and_run_goods_with_mouse_and_keys() -> void:
	await _open()
	var view: GameView = _main.view
	var sim: GameSim = view.sim
	var network: RoadNetwork = sim.transport.network
	var start: int = sim.map.grid.neighbor(sim.map.starts[0], HexGrid.Dir.SE)
	await _key(KEY_R)
	check(view.build_mode and view.tool == GameView.Tool.ROAD, "R wählt das Straßenwerkzeug")
	await _click(start, MOUSE_BUTTON_LEFT)
	check_eq(view.road_start, start, "Erster Klick setzt den Anfang")
	await _click(start, MOUSE_BUTTON_RIGHT)
	check_eq(view.road_start, HexGrid.NONE, "Rechtsklick nimmt den Anfang zurück")
	check_eq(view.tool, GameView.Tool.ROAD, "Das Werkzeug bleibt gewählt")
	await _click(start, MOUSE_BUTTON_LEFT)
	await _point_at(start + 4)
	check_eq(view.road_path.size(), 5, "Vorschau zeigt den Weg")
	await _click(start + 4, MOUSE_BUTTON_LEFT)
	check_eq(network.segments.size(), 1, "Zweiter Klick baut die Straße")
	check_eq(view.road_start, start + 4, "Die nächste Straße schließt an")
	await _click(start - 1, MOUSE_BUTTON_LEFT)
	check(network.flags.has(start) and not network.flags.has(start - 1), "Knapp daneben rastet auf die Flagge ein")
	await _key(KEY_ESCAPE)
	var before: int = network.segments.size()
	await _click(start, MOUSE_BUTTON_LEFT)
	await _click(start - 4, MOUSE_BUTTON_LEFT, true)
	check_eq(network.segments.size(), before + 2, "Umschalt setzt Flaggen entlang der Straße")
	view.give_order(SimCommand.Kind.DEV_SET_SINK, start - 4)
	view.give_order(SimCommand.Kind.DEV_SET_SOURCE, start + 4, &"staemme")
	await _key(KEY_T)
	for i: int in 1800:
		sim.step()
	_main.runner.speed = 0
	await _frames(2)
	check(sim.transport.delivered[0][0] > 0, "Waren kommen an")
	var visible_wares: int = view._traffic.drawn("ware_staemme")
	var in_hand: int = 0
	var walking: int = 0
	for settler: Settler in sim.economy.settlers.values():
		if settler.player == 0 and settler.task != Settler.Task.INSIDE:
			walking += 1
			in_hand += 1 if settler.load != Settler.NOTHING else 0
	check_eq(visible_wares, sim.transport.wares.size() + in_hand, "Jede Ware ist zu sehen")
	check_eq(view._traffic.drawn("carrier"), network.segments.size() + walking, "Je Abschnitt ein Träger, dazu wer unterwegs ist")
	_main.runner.speed = 1
	await _key(KEY_X)
	await _click(start + 2, MOUSE_BUTTON_LEFT)
	check(not network.flags[start + 4].segments.size() > 1, "Straße mit der Maus abgerissen")
	await _close()


## Der ganze Ablauf eines Spielers: abstecken, anschließen, zusehen, nachsehen.
func test_construct_a_woodcutter_and_inspect_it() -> void:
	await _open()
	var view: GameView = _main.view
	var sim: GameSim = view.sim
	var panel: HousePanel = _main.find_children("*", "HousePanel", true, false)[0]
	check(not panel.visible, "Anfangs kein Gebäudefenster")
	await _click(sim.map.starts[0], MOUSE_BUTTON_LEFT)
	check(panel.visible and panel._title.text == "Hauptquartier", "Klick zeigt das Hauptquartier")
	check(panel._wares.text.contains("Bretter: 24") and not panel._demolish.visible, "Bestand, aber kein Abriss")
	await _frames(2)
	check(panel.get_viewport_rect().encloses(panel.get_global_rect()), "Fenster liegt ganz im Bild")
	await _key(KEY_ESCAPE)
	check(not panel.visible, "Escape schließt das Fenster")
	var node: int = _free_site(BuildRules.BuildClass.SMALL)
	view.select_tool(GameView.Tool.BUILDING, &"holzfaeller")
	await _click(node, MOUSE_BUTTON_LEFT)
	var site: Building = sim.buildings[sim.map.object_ref[node]]
	check(HousePanel.status_text(sim, site).contains("Keine Straße"), "Hinweis auf fehlende Straße")
	await _key(KEY_R)
	await _click(sim.transport.houses.flag_of(sim.buildings.values()[0]), MOUSE_BUTTON_LEFT)
	await _click(sim.transport.houses.flag_of(site), MOUSE_BUTTON_LEFT, true)
	await _key(KEY_SPACE)
	var seen_builder: bool = false
	var seen_text: Dictionary[String, bool] = {}
	for i: int in 300:
		if site.phase == Building.Phase.DONE:
			break
		for k: int in 20:
			sim.step()
		await _frames(1)
		seen_builder = seen_builder or view._traffic.drawn("person_build") > 0
		seen_text[HousePanel.status_text(sim, site).get_slice(" ", 0)] = true
	check_eq(site.phase, Building.Phase.DONE, "Fertig gebaut")
	check(seen_builder, "Bauarbeiter war zu sehen")
	check(seen_text.has("Bauarbeiter") and seen_text.has("Im"), "Zustandstexte %s" % [seen_text.keys()])
	await _click(node, MOUSE_BUTTON_LEFT)
	check(panel.visible and panel._title.text == "Holzfäller", "Fenster des Holzfällers")
	panel._demolish.pressed.emit()
	await _ticks(2)
	await _frames(20)
	check(not sim.buildings.has(site.id), "Abriss aus dem Fenster")
	check(not panel.visible, "Fenster schließt mit dem Gebäude")
	await _close()


## Jedes Gebäude hat in jeder Bauphase ein Modell.
func test_every_building_has_models() -> void:
	var library: AssetLibrary = AssetLibrary.new()
	var data: GameData = GameData.load_default()
	for people: GameData.PeopleDef in data.peoples:
		for def: GameData.BuildingDef in people.buildings.values():
			var label: String = "%s in %s" % [def.id, people.name]
			check(library.mesh(AssetLibrary.house_key(def, people.id)).get_surface_count() > 0, "Modell %s" % label)
			for stage: int in [1, 2, 3]:
				check(library.mesh(AssetLibrary.styled("frame_%d_%d" % [def.size, stage], people.id)).get_surface_count() > 0, "Rohbau %s" % label)
			if def.military != null:
				check(library.mesh("banner_%s" % def.id).get_surface_count() > 0, "Banner %s" % label)
			if def.work != null:
				check(library.mesh(AssetLibrary.styled("person_%s" % def.work.action, people.id)).get_surface_count() > 0, "Figur %s" % def.work.worker)
	for ware: GameData.WareDef in data.wares:
		check(library.mesh("ware_%s" % ware.id).get_surface_count() > 0, "Ware %s" % ware.name)
	for rank: int in data.ranks.size():
		check(library.mesh("person_soldier_%d" % rank).get_surface_count() > 0, "Soldat %d" % rank)
	check(library.mesh("pip").get_surface_count() > 0, "Gesundheitspunkt")
	for stage: int in Forest.RIPE + 1:
		check(library.mesh("field_%d" % stage).get_surface_count() > 0, "Feld %d" % stage)
	for kind: int in 5:
		for level: int in 4:
			check(library.mesh("sign_%d_%d" % [kind, level]).get_surface_count() > 0, "Schild %d %d" % [kind, level])
	check(library.mesh("deer").get_surface_count() > 0 and library.mesh("person_geologist").get_surface_count() > 0, "Wild und Geologe")


func test_transport_panel_changes_the_order() -> void:
	await _open()
	var panel: TransportPanel = _main.find_children("*", "TransportPanel", true, false)[0]
	check(not panel.is_visible_in_tree(), "Anfangs geschlossen")
	await _key(KEY_T)
	check(panel.is_visible_in_tree(), "T öffnet die Warenliste")
	var before: PackedInt32Array = _main.view.sim.transport.transport_order(0)
	for button: Button in panel.find_children("*", "Button", true, false):
		if button.text == "Später" and not button.disabled:
			button.pressed.emit()
			break
	await _ticks(2)
	var after: PackedInt32Array = _main.view.sim.transport.transport_order(0)
	check_eq([after[0], after[1]], [before[1], before[0]], "Die ersten beiden Waren tauschen den Rang")
	await _close()


func test_economy_window_changes_settings() -> void:
	await _open()
	await _key(KEY_T)
	var window: EconomyPanel = _main.find_children("*", "EconomyPanel", true, false)[0]
	check(window.get_viewport_rect().encloses(window.get_global_rect()), "Fenster liegt ganz im Bild")
	var settings: PlayerSettings = _main.view.sim.transport.houses.settings[0]
	for step: Array in [[1, "kohle:eisenschmelze", "−"], [2, "axt", "+"], [3, "wasser", "−"], [4, "border", "−"]]:
		(window._tabs.get_child(step[0] as int) as Button).pressed.emit()
		check(window._pages[step[0] as int].is_visible_in_tree(), "Seite %s offen" % step[0])
		for button: Button in window._pages[step[0] as int].find_children("*", "Button", true, false):
			if button.get_meta("id") == StringName(str(step[1])) and button.text == step[2]:
				button.pressed.emit()
	await _ticks(2)
	check_eq(settings.share(4, &"eisenschmelze"), 2, "Weniger Kohle für die Schmelze")
	check_eq(settings.tool_targets[_main.data.ware_index(&"axt")], 1, "Eine Axt auf Vorrat")
	check_eq(settings.limits[_main.data.ware_index(&"wasser")], EconomyPanel.HIGHEST_LIMIT, "Grenze für Wasser")
	check_eq(settings.border_level, _main.data.border_level - 1, "Kleinere Besatzung an der Grenze")
	await _close()


func test_send_a_geologist_with_the_mouse() -> void:
	await _open()
	var view: GameView = _main.view
	var flag: int = view.sim.transport.houses.flag_of(view.sim.buildings.values()[0])
	await _key(KEY_G)
	check_eq(view.tool, GameView.Tool.GEOLOGIST, "G wählt den Geologen")
	await _click(flag - 1, MOUSE_BUTTON_LEFT)
	check_eq(view.target_node, flag, "Rastet auf die Flagge ein")
	view.sim.economy.geology.examine(flag + 4, 0, view.sim.tick)
	await _frames(2)
	await _ticks(2)
	await _point_at(flag + 4)
	var hud: Hud = _main.find_children("*", "Hud", true, false)[0]
	view.select_tool(GameView.Tool.NONE)
	await _frames(2)
	check(hud._tooltip_text.text.contains("Geologe: nichts gefunden"), "Schild wird erklärt")
	await _close()


## Mehr Waren als eine Zuwachsstufe der Darstellung.
func test_traffic_view_grows_with_the_traffic() -> void:
	await _open()
	_main.runner.speed = 0
	var view: TrafficView = _main.view._traffic
	view._layers.clear()
	for i: int in TrafficView.GROWTH + 5:
		view._draw("carrier", Transform3D(Basis.IDENTITY, Vector3(i, 0.0, 0.0)), Color.RED)
	TrafficView._write(view._layers["carrier"])
	var multi: MultiMesh = view._layers["carrier"].multi
	check_eq(view.drawn("carrier"), TrafficView.GROWTH + 5, "Anzahl")
	check_eq(multi.instance_count, TrafficView.GROWTH * 2, "Eine Stufe gewachsen")
	await _close()


func test_pause_speed_and_quicksave() -> void:
	await _open()
	await _key(KEY_P)
	var frozen: int = _main.view.sim.tick
	await _frames(10)
	check_eq(_main.view.sim.tick, frozen, "Pause hält die Simulation an")
	_main.view.give_order(SimCommand.Kind.PLACE_FLAG, _main.view.sim.map.starts[0] + 3)
	await _key(KEY_F5)
	var saved: String = _main.view.sim.checksum()
	await _key(KEY_3)
	check_eq(_main.runner.speed, 4, "Vierfaches Tempo")
	await _ticks(20)
	check(_main.view.sim.checksum() != saved, "Spiel läuft weiter")
	_main.runner.speed = 0
	await _key(KEY_F9)
	_main.runner.speed = 0
	check_eq(_main.view.sim.map.starts.size(), 2, "Karte geladen")
	check(_main.view.sim.tick <= frozen + 4, "Zurück am gespeicherten Zeitpunkt")
	check_eq(SaveGame.load_slot(_main.data, SaveGame.QUICK_SLOT).sim.checksum(), saved, "Datei enthält exakt den Zustand")
	DirAccess.remove_absolute(SaveGame.path_for(SaveGame.QUICK_SLOT))
	await _close()


func test_autosave_is_written_and_can_be_loaded_from_menu() -> void:
	await _open()
	_main._since_autosave = Main.AUTOSAVE_SECONDS
	await _frames(3)
	check(SaveGame.exists(SaveGame.AUTO_SLOT), "Automatische Sicherung geschrieben")
	_main.show_menu()
	await _frames(2)
	var pressed: bool = false
	for button: Button in _main.find_children("*", "Button", true, false):
		if button.text == "Automatische Sicherung laden" and not button.disabled:
			button.pressed.emit()
			pressed = true
			break
	await _frames(2)
	check(pressed and _main.view != null, "Sicherung aus dem Menü geöffnet")
	DirAccess.remove_absolute(SaveGame.path_for(SaveGame.AUTO_SLOT))
	await _close()


## Darstellung muss jede Kartenänderung zur Laufzeit übernehmen.
func test_view_follows_simulation_changes() -> void:
	await _open()
	var view: GameView = _main.view
	var node: int = view.sim.map.starts[0]
	view.sim.map.set_height(node, view.sim.map.heights[node] + 3)
	view.sim.map.set_terrain(node * 2, WorldMap.Terrain.SWAMP)
	view.give_order(SimCommand.Kind.DEV_ADD_SCOUT, view.sim.map.starts[1])
	await _ticks(2)
	await _frames(3)
	check(view.sim.map.changed_ground.is_empty(), "Geländeänderung übernommen")
	check(view.sim.vision[0].changed.is_empty(), "Nebeländerung übernommen")
	check_eq(view.sim.vision[0].state_of(view.sim.map.starts[1]), Vision.State.VISIBLE, "Späher deckt auf")
	check(is_equal_approx(view.space.height_at(view.space.node_position(node).x, view.space.node_position(node).z),
		view.sim.map.heights[node] * MapSpace.HEIGHT_STEP), "Höhe stimmt mit der Karte überein")
	await _close()


## Gegnerisches Gebäude anklicken, Soldaten wählen, angreifen, gewinnen.
func test_attack_with_the_mouse_until_victory() -> void:
	await _open()
	var view: GameView = _main.view
	var sim: GameSim = view.sim
	var home: int = sim.map.starts[0]
	var post: Building = null
	for node: int in sim.map.grid.nodes_in_radius(home, 11):
		if sim.map.grid.distance(node, home) >= 7 and sim.check_placement(node, 0, &"militaer_1") == BuildRules.Reason.OK \
				and not sim.transport.rules.find_walk(sim.map.grid.neighbor(home, HexGrid.Dir.SE), sim.map.grid.neighbor(node, HexGrid.Dir.SE)).is_empty():
			# Der letzte Posten des Gegners, mitten im eigenen Vorfeld.
			for near: int in sim.map.grid.nodes_in_radius(node, 2):
				sim.map.set_owner(near, 1)
			post = sim.economy.place(&"militaer_1", node, 1)
			break
	post.phase = Building.Phase.DONE
	post.garrison = [Vector2i(0, 1)] as Array[Vector2i]
	sim.territory.claim(post)
	sim.territory.raze(sim.map.object_ref[sim.map.starts[1]])
	await _frames(3)
	view.camera_rig.look_at_point(view.space.node_position(post.node))
	view.camera_rig.snap()
	var panel: HousePanel = _main.find_children("*", "HousePanel", true, false)[0]
	await _click(post.node, MOUSE_BUTTON_LEFT)
	check(panel.visible and panel._attack.visible and not panel._demolish.visible, "Fenster bietet den Angriff an")
	check_eq(panel._attack_count.text, "1 von %d" % (sim.data.start_soldiers - 1), "Verfügbare Soldaten")
	for button: Button in panel.find_children("*", "Button", true, false):
		if button.text in ["Alle", "Angreifen"]:
			button.pressed.emit()
	await _ticks(2)
	var hud: Hud = _main.hud
	var seen: Dictionary[String, bool] = {}
	for i: int in 3000:
		if sim.military.winner >= 0:
			break
		sim.step()
		if i % 10 == 0:
			await _frames(1)
			for key: String in ["person_soldier_0", "pip"] as Array[String]:
				seen[key] = seen.get(key, false) or view._traffic.drawn(key) > 0
	check_eq(sim.military.winner, 0, "Gewonnen")
	check(seen["person_soldier_0"] and seen["pip"], "Soldaten und Zweikampf waren zu sehen")
	await _frames(3)
	check(hud._result.visible and hud._result_title.text == "Sieg!", "Siegesmeldung")
	check(hud._result.get_viewport_rect().encloses(hud._result.get_global_rect()), "Meldung liegt im Bild")
	await _close()


## Hafen anklicken, Expedition mit Platzwahl auf der Karte, Absage und Erkundung.
func test_harbor_panel_and_expedition() -> void:
	await _open()
	_main.start_new_game(7, 96, 2, -1, [&"nebelfjord", &"eichmark"] as Array[StringName], WorldMap.Landscape.ISLANDS)
	await _frames(3)
	var view: GameView = _main.view
	var sim: GameSim = view.sim
	var harbor: Building = SettlementBuilder.add(sim, 0, &"hafen", true)
	var ship: Ship = sim.shipping.add_ship(0, sim.shipping.routes.anchor_of(harbor.node))
	sim.vision[0].explored.fill(1)
	sim.vision[0].changed.assign({0: true})
	view.camera_rig.look_at_point(view.space.node_position(harbor.node))
	view.camera_rig.snap()
	await _frames(3)
	check(view._traffic.drawn("ship_rest") == 1 and view._traffic.drawn("pier") > 0, "Schiff und Steg sind zu sehen")
	await _click(harbor.node, MOUSE_BUTTON_LEFT)
	var panel: HousePanel = _main.find_children("*", "HousePanel", true, false)[0]
	check(panel._settle.visible and panel._explore.visible and not panel._cancel.visible, "Fahrten stehen zur Wahl")
	panel._settle.pressed.emit()
	await _frames(2)
	check_eq(view.tool, GameView.Tool.EXPEDITION, "Platzwahl auf der Karte")
	var sites: PackedInt32Array = sim.shipping.landing_sites(0)
	check_eq(view._preview._sites.multimesh.instance_count, sites.size(), "Alle freien Hafenplätze sind markiert")
	view.camera_rig.look_at_point(view.space.node_position(sites[0]))
	view.camera_rig.snap()
	await _click(sites[0], MOUSE_BUTTON_LEFT)
	await _ticks(2)
	check_eq(sim.shipping.voyages.size(), 1, "Die Expedition wird vorbereitet")
	check_eq(view.tool, GameView.Tool.NONE, "Werkzeug abgelegt")
	check_eq(view._preview._sites.multimesh.instance_count, 0, "Markierungen weg")
	view.select_house(harbor.id)
	panel.refresh()
	check(panel._cancel.visible and panel._status.text.contains("Expedition"), "Das Fenster zeigt die Vorbereitung")
	panel._cancel.pressed.emit()
	await _ticks(2)
	check(sim.shipping.voyages.is_empty(), "Abgesagt")
	for node: int in sim.map.grid.count:
		sim.vision[0].explored[node] = 1 if sim.vision[0].sees(node) else 0
	panel.refresh()
	panel._explore.pressed.emit()
	await _ticks(2)
	for i: int in 200:
		sim.step()
		if ship.is_sailing():
			break
	check(ship.is_sailing(), "Das Schiff läuft aus")
	view.camera_rig.look_at_point(view.space.node_position(ship.node()))
	view.camera_rig.snap()
	await _frames(3)
	check_eq(view._traffic.drawn("ship_sail"), 1, "Unter Segeln")
	await _close()


## Was außer Sicht gerät, bleibt so stehen, wie es zuletzt zu sehen war.
func test_fog_shows_remembered_buildings() -> void:
	await _open()
	var view: GameView = _main.view
	var sim: GameSim = view.sim
	var node: int = sim.map.starts[1]
	view.give_order(SimCommand.Kind.DEV_ADD_SCOUT, node)
	await _ticks(2)
	view.give_order(SimCommand.Kind.DEV_REMOVE_SCOUTS, 0)
	await _ticks(2)
	sim.territory.raze(sim.map.object_ref[node])
	await _frames(3)
	check_eq(view._objects._kind_of(node), WorldMap.Obj.BUILDING, "Noch im Nebel zu sehen")
	check(_main.hud._describe_node(node).contains("Hauptquartier"), "Hinweis nennt das Gebäude")
	view.give_order(SimCommand.Kind.DEV_ADD_SCOUT, node)
	await _ticks(2)
	await _frames(2)
	check(view._objects._kind_of(node) != WorldMap.Obj.BUILDING, "Beim Hinsehen verschwunden")
	await _close()
