extends SceneTree
## Startet das echte Spiel, bedient es über Eingabeereignisse und legt Bilder ab.
## Aufruf: godot --path . -s tools/shots.gd -- Zielordner [Szene ...]
## Szenen: menue uebersicht baumodus vorschau strasse waren bauen siedlung industrie berg felder wirtschaft nebel nah gegner
##         militaer kampf sieg hafen see expedition inseln nebelfjord sonnenau einfuehrung spielmenue menuebild

const STARTERS: Array[StringName] = [&"holzfaeller", &"foerster", &"saegewerk", &"steinmetz", &"lagerhaus"]
const INDUSTRY: Array[StringName] = [
	&"bauernhof", &"kohlemine", &"eisenmine", &"muehle", &"baeckerei", &"brunnen", &"schweinezucht", &"metzgerei", &"brauerei",
	&"eisenschmelze", &"schlosserei", &"waffenschmiede", &"muenzpraegerei", &"jaeger", &"fischer", &"lasttierzucht",
]

var _main: Main
var _folder: String


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	_folder = arguments[0]
	var scenes: PackedStringArray = arguments.slice(1)
	if scenes.is_empty():
		scenes = ["menue", "uebersicht", "baumodus", "vorschau", "strasse", "waren", "bauen", "siedlung", "industrie", "berg", "felder", "wirtschaft", "nebel", "nah", "militaer", "kampf", "sieg", "gegner", "hafen", "see", "expedition", "inseln", "nebelfjord", "sonnenau", "einfuehrung", "spielmenue"]
	_main = (load("res://src/app/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	await _frames(3)
	for scene: String in scenes:
		await _scene(scene)
		await _frames(4)
		await RenderingServer.frame_post_draw
		var image: Image = root.get_texture().get_image()
		image.save_jpg("%s/%s.jpg" % [_folder, scene], 0.9)
		print("%s.jpg %s, %d Zeichenaufrufe, %d Tsd. Dreiecke" % [scene, image.get_size(),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
	quit()


func _scene(scene: String) -> void:
	if scene == "menue":
		_main.show_menu()
		return
	if scene == "einfuehrung":
		_main.start_tutorial()
		_main.view.camera_rig.edge_scrolling = false
		_main.view.set_build_mode(true)
		_main.view.camera_rig.yaw = 0.3
		await _frames(40)
		return
	_main.start_new_game(2024, 96, 2)
	_main.view.camera_rig.edge_scrolling = false
	var rig: CameraRig = _main.view.camera_rig
	match scene:
		"uebersicht":
			_main.view.set_reveal_all(true)
			rig.distance = 80.0
			rig.target += Vector3(14.0, 0.0, 8.0)
		"menuebild":
			# Hintergrund des Hauptmenüs: assets/images/menue.jpg
			_fill_store()
			_settlement(11000, INDUSTRY)
			_main.hud.visible = false
			rig.distance = 27.0
			rig.yaw = -0.5
			rig.target += Vector3(-2.0, 0.0, -7.0)
			await _frames(30)
		"spielmenue":
			_press(KEY_ESCAPE)
		"baumodus":
			_press(KEY_SPACE)
			rig.distance = 34.0
		"vorschau":
			_press(KEY_SPACE)
			rig.distance = 24.0
			_build(&"bauernhof", 3)
			_build(&"holzfaeller", 6)
			_build(&"saegewerk", 9)
			await _frames(6)
			_main.view.select_tool(GameView.Tool.BUILDING, &"militaer_4")
			rig.snap()
			var spot: int = _find(BuildRules.BuildClass.LARGE, 0)
			_move_mouse(rig.camera.unproject_position(_main.view.space.node_position(spot)))
		"strasse":
			_press(KEY_R)
			rig.distance = 24.0
			rig.snap()
			var start: int = _hq_flag()
			_main.view.road_start = start
			_move_mouse(rig.camera.unproject_position(_main.view.space.node_position(start + 6)))
		"waren":
			await _trade_network()
			rig.distance = 15.0
			_press(KEY_T)
		"bauen":
			_settlement(1500)
			rig.distance = 19.0
			_main.view.select_house(4)
		"siedlung":
			_settlement(12000)
			rig.distance = 24.0
			_main.view.select_house(1)
		"industrie", "berg":
			_fill_store()
			_settlement(9000, INDUSTRY)
			_main.view.sim.queue(SimCommand.create(SimCommand.Kind.SEND_GEOLOGIST, 0, _flag_near_mine()))
			for i: int in 2600:
				_main.view.sim.step()
			rig.distance = 30.0
			rig.target += Vector3(0.0, 0.0, -9.0)
			if scene == "berg":
				rig.distance = 15.0
				rig.target = _main.view.space.node_position(_flag_near_mine())
		"felder":
			_fill_store()
			_settlement(9000, [&"bauernhof", &"jaeger"])
			rig.distance = 15.0
			rig.target = _main.view.space.node_position(_main.view.sim.buildings.values()[2].node)
			for animal: Wildlife.Animal in _main.view.sim.economy.wildlife.animals.values().slice(0, 1):
				animal.node = _main.view.sim.buildings.values()[2].node + 3
				animal.next = animal.node
		"wirtschaft":
			_settlement(1500)
			_press(KEY_T)
			var window: EconomyPanel = _main.find_children("*", "EconomyPanel", true, false)[0]
			window._show(1)
		"nebel":
			var start: int = _main.view.sim.map.starts[0]
			_main.view.give_order(SimCommand.Kind.DEV_ADD_SCOUT, start + 14)
			await _frames(8)
			_main.view.give_order(SimCommand.Kind.DEV_REMOVE_SCOUTS, 0)
			rig.distance = 60.0
		"militaer", "kampf", "sieg":
			_war(scene)
			rig.distance = 30.0 if scene == "militaer" else 14.0
		"gegner":
			_main.view.sim.add_ai(1, 2)
			for i: int in 14000:
				_main.view.sim.step()
			_main.view.set_reveal_all(true)
			rig.target = _main.view.space.node_position(_main.view.sim.map.starts[1])
			rig.distance = 34.0
		"hafen", "see", "expedition", "inseln":
			_port(scene)
		"nebelfjord", "sonnenau":
			var guests: Array[StringName] = [StringName(scene), &"eichmark"]
			_main.start_new_game(2024, 96, 2, -1, guests)
			_main.view.camera_rig.edge_scrolling = false
			_fill_store()
			_settlement(9000, [&"holzfaeller", &"saegewerk", &"militaer_2", &"imkerei" if scene == "nebelfjord" else &"dattelhain",
				&"brauerei", &"militaer_1", &"baeckerei", &"foerster"])
			_main.view.camera_rig.distance = 24.0
			rig = _main.view.camera_rig
		"nah":
			rig.distance = 13.0
			rig.target += Vector3(9.0, 0.0, -4.0)
			rig.yaw = 0.5
	# Manche Szenen beginnen eine eigene Partie.
	_main.view.camera_rig.snap()
	await _frames(5)
	for i: int in 30:
		_main.view.textures.animate(0.1)


func _hq_flag() -> int:
	return _main.view.sim.map.grid.neighbor(_main.view.sim.map.starts[0], HexGrid.Dir.SE)


## Inselkarte mit Hafen, Werft und zwei Schiffen.
func _port(scene: String) -> void:
	var folks: Array[StringName] = [&"nebelfjord" if scene == "see" else &"sonnenau" if scene == "expedition" else &"eichmark", &"eichmark"]
	_main.start_new_game(7, 96, 2, -1, folks, WorldMap.Landscape.ISLANDS)
	var sim: GameSim = _main.view.sim
	var rig: CameraRig = _main.view.camera_rig
	rig.edge_scrolling = false
	if scene == "inseln":
		_main.view.set_reveal_all(true)
		rig.distance = 80.0
		return
	_fill_store()
	var harbor: Building = SettlementBuilder.add(sim, 0, &"hafen")
	SettlementBuilder.add(sim, 0, &"werft")
	SettlementBuilder.add(sim, 0, &"holzfaeller")
	for i: int in 5200:
		sim.step()
	_main.view.give_order(SimCommand.Kind.EXPLORE_SEA, harbor.node)
	sim.shipping.add_ship(0, sim.shipping.routes.anchor_of(harbor.node))
	for i: int in 4000:
		sim.step()
	rig.target = _main.view.space.node_position(harbor.node)
	rig.distance = 20.0
	var sites: PackedInt32Array = sim.shipping.landing_sites(0)
	if scene == "expedition":
		_main.view.select_tool(GameView.Tool.EXPEDITION)
		rig.distance = 60.0
		return
	_main.view.give_order(SimCommand.Kind.SETTLE, sites[0])
	_main.view.select_house(harbor.id)
	for i: int in 6000:
		sim.step()
		for ship: Ship in sim.shipping.ships.values():
			if scene == "hafen" and ship.moving.size() >= 2 and ship.cargo.size() >= 4:
				return
			if scene == "see" and ship.is_sailing() and ship.at >= 6 and not ship.is_empty():
				rig.target = _main.view.space.node_position(ship.node())
				rig.distance = 14.0
				return


## Die ersten Betriebe, mit Straßen am Hauptquartier, einige Zeit alt.
func _settlement(ticks: int, houses: Array[StringName] = STARTERS) -> void:
	var sim: GameSim = _main.view.sim
	for id: StringName in houses:
		SettlementBuilder.add(sim, 0, id)
	for i: int in ticks:
		sim.step()


## Reichlich Waren und Siedler, damit ohne lange Vorarbeit alles gebaut wird.
func _fill_store() -> void:
	var sim: GameSim = _main.view.sim
	sim.buildings.values()[0].settlers += 60
	for type: int in sim.data.wares.size():
		sim.buildings.values()[0].stock[type] += 60
		sim.transport.created[0][type] += 60


## Alle vier Militärgebäude, gegenüber ein gegnerischer Turm; bei "kampf"
## mitten im Zweikampf, bei "sieg" nach dem Fall des letzten Postens.
func _war(scene: String) -> void:
	var sim: GameSim = _main.view.sim
	var rig: CameraRig = _main.view.camera_rig
	_fill_store()
	for rank: int in 4:
		sim.buildings.values()[0].soldiers[rank] += 6
	var goal: int = sim.map.starts[1]
	for id: StringName in [&"militaer_2", &"militaer_1", &"militaer_4", &"militaer_3"] as Array[StringName]:
		var post: Building = SettlementBuilder.add(sim, 0, id, true, goal)
		for i: int in 900:
			sim.step()
			if post == null or post.holds_land:
				break
	# Flaggen verworfener Bauplätze stören das Bild.
	for flag: RoadFlag in sim.transport.network.flags.values():
		if flag.segments.is_empty() and flag.player == 0 and flag.node != _hq_flag():
			sim.transport.remove_flag(flag.node)
	var front: Building = null
	for building: Building in sim.buildings.values():
		if building.player == 0 and building.holds_land and (front == null or sim.map.grid.distance(building.node, goal) < sim.map.grid.distance(front.node, goal)):
			front = building
	var enemy: Building = null
	for node: int in sim.map.grid.nodes_in_radius(front.node, 12):
		if sim.check_placement(node, 0, &"militaer_3") == BuildRules.Reason.OK and sim.map.grid.distance(node, goal) < sim.map.grid.distance(front.node, goal):
			for near: int in sim.map.grid.nodes_in_radius(node, 3):
				sim.map.set_owner(near, 1)
			enemy = sim.economy.place(&"militaer_3", node, 1)
			break
	enemy.phase = Building.Phase.DONE
	enemy.garrison = [Vector2i(3, 7), Vector2i(2, 6), Vector2i(1, 5)] as Array[Vector2i]
	if scene == "sieg":
		enemy.garrison = [Vector2i(0, 1)] as Array[Vector2i]
	sim.territory.claim(enemy)
	rig.target = _main.view.space.node_position(front.node if scene == "militaer" else enemy.node)
	_main.view.select_house(enemy.id if scene != "militaer" else front.id)
	if scene == "militaer":
		return
	if scene == "sieg":
		sim.territory.raze(sim.map.object_ref[goal])
	for i: int in 1000:
		sim.step()
	sim.queue(SimCommand.at_house(SimCommand.Kind.ATTACK, 0, enemy.node, 9))
	for i: int in 6000:
		sim.step()
		if sim.military.winner == 0 or (scene == "kampf" and enemy.guard != 0 and sim.military.fallen[1] > 0 and sim.transport.houses.soldier_count(enemy) > 0 and sim.economy.settlers[enemy.guard].task == Settler.Task.DEFEND):
			break


func _flag_near_mine() -> int:
	for building: Building in _main.view.sim.buildings.values():
		if building.type == &"kohlemine":
			return _main.view.sim.transport.houses.flag_of(building)
	return _hq_flag()


## Kleines Netz mit drei Quellen und einem Abnehmer, zwei Spielminuten alt.
func _trade_network() -> void:
	var sim: GameSim = _main.view.sim
	var center: int = _hq_flag()
	var ends: Array[int] = []
	for radius: int in [6, 5]:
		for node: int in sim.map.grid.ring(center, radius):
			var apart: bool = ends.all(func(other: int) -> bool: return sim.map.grid.distance(node, other) >= 5)
			var path: PackedInt32Array = sim.transport.rules.find_path(center, node, 0)
			if ends.size() < 4 and apart and sim.transport.rules.check_path(path, 0) == BuildRules.Reason.OK:
				ends.append(node)
				sim.queue(SimCommand.road(0, path, true))
				sim.step()
	var wares: Array[StringName] = [&"staemme", &"steine", &"kohle", &"bretter"]
	for i: int in ends.size():
		if i == 0:
			_main.view.give_order(SimCommand.Kind.DEV_SET_SINK, ends[i])
		else:
			_main.view.give_order(SimCommand.Kind.DEV_SET_SOURCE, ends[i], wares[i])
	for i: int in 2400:
		sim.step()


func _build(id: StringName, skip: int) -> void:
	var spot: int = _find(_main.data.buildings[id].size, skip)
	_main.view.give_order(SimCommand.Kind.PLACE_BUILDING, spot, id)
	_main.view.sim.step()


## Bauplatz nahe dem Start; skip überspringt die ersten Treffer.
func _find(size: int, skip: int) -> int:
	var sim: GameSim = _main.view.sim
	for radius: int in 8:
		for node: int in sim.map.grid.ring(sim.map.starts[0], radius):
			if BuildRules.class_allows(sim.rules.classes[node], size):
				if skip == 0:
					return node
				skip -= 1
	return sim.map.starts[0]


func _press(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.physical_keycode = key
		event.pressed = pressed
		root.push_input(event)


func _move_mouse(point: Vector2) -> void:
	Input.warp_mouse(root.get_screen_transform() * point)
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.position = root.get_screen_transform() * point
	event.global_position = event.position
	root.push_input(event)


func _frames(count: int) -> void:
	for i: int in count:
		await process_frame
