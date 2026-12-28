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


func test_menu_starts_and_game_opens() -> void:
	await _open()
	check(_main.view != null and _main.hud != null, "Spiel und Oberfläche vorhanden")
	_main.show_menu()
	await _frames(3)
	check(_main.view == null and _main.hud == null, "Hauptmenü beendet die Partie")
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
	var node: int = sim.map.starts[0]
	await _key(KEY_SPACE)
	check(view.build_mode, "Leertaste öffnet den Baumodus")
	view.select_tool(GameView.Tool.BUILDING, &"saegewerk")
	await _click(node, MOUSE_BUTTON_LEFT)
	check_eq(sim.buildings.size(), 1, "Linksklick steckt ein Gebäude ab")
	check_eq(sim.map.object_kind[node], WorldMap.Obj.BUILDING, "Gebäude steht am gezeigten Knoten")
	await _click(node, MOUSE_BUTTON_RIGHT)
	check_eq(view.tool, GameView.Tool.NONE, "Rechtsklick legt das Werkzeug weg")
	var far: int = node + 5
	await _key(KEY_F)
	await _click(far, MOUSE_BUTTON_LEFT)
	check_eq(sim.map.object_kind[far], WorldMap.Obj.FLAG, "Flagge gesetzt")
	await _key(KEY_X)
	await _click(far, MOUSE_BUTTON_LEFT)
	await _click(node, MOUSE_BUTTON_LEFT)
	check_eq(sim.map.object_kind[far], WorldMap.Obj.NONE, "Flagge abgerissen")
	check_eq(sim.buildings.size(), 0, "Baustelle abgerissen")
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE)
	check(not view.build_mode, "Escape verlässt Werkzeug und Baumodus")
	await _close()


func test_build_road_and_run_goods_with_mouse_and_keys() -> void:
	await _open()
	var view: GameView = _main.view
	var sim: GameSim = view.sim
	var network: RoadNetwork = sim.transport.network
	var start: int = sim.map.starts[0]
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
	view.select_tool(GameView.Tool.DEV_SINK)
	await _click(start - 4, MOUSE_BUTTON_LEFT)
	view.select_tool(GameView.Tool.DEV_SOURCE)
	await _click(start + 4, MOUSE_BUTTON_LEFT)
	await _key(KEY_T)
	for i: int in 900:
		sim.step()
	await _frames(2)
	check(sim.transport.delivered[0][0] > 0, "Waren kommen an")
	var visible_wares: int = view._traffic.drawn("ware_staemme")
	check_eq(visible_wares, sim.transport.wares.size(), "Jede Ware ist zu sehen")
	check_eq(view._traffic.drawn("carrier"), network.segments.size(), "Je Abschnitt ein Träger")
	await _key(KEY_X)
	await _click(start + 2, MOUSE_BUTTON_LEFT)
	check(not network.flags[start + 4].segments.size() > 1, "Straße mit der Maus abgerissen")
	await _close()


func test_transport_panel_changes_the_order() -> void:
	await _open()
	var panel: TransportPanel = _main.find_children("*", "TransportPanel", true, false)[0]
	check(not panel.visible, "Anfangs geschlossen")
	await _key(KEY_T)
	check(panel.visible, "T öffnet die Warenliste")
	var before: PackedInt32Array = _main.view.sim.transport.transport_order(0)
	for button: Button in panel.find_children("*", "Button", true, false):
		if button.text == "Später" and not button.disabled:
			button.pressed.emit()
			break
	await _ticks(2)
	var after: PackedInt32Array = _main.view.sim.transport.transport_order(0)
	check_eq([after[0], after[1]], [before[1], before[0]], "Die ersten beiden Waren tauschen den Rang")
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
	_main.view.give_order(SimCommand.Kind.PLACE_FLAG, _main.view.sim.map.starts[0])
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
