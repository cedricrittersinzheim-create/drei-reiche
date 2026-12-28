extends SceneTree
## Messwerte ohne Grafik: godot --headless --path . -s tools/benchmark.gd [-- Teil ...]
## Teile: karten verkehr siedlungen krieg gegner seefahrt


func _initialize() -> void:
	var data: GameData = GameData.load_default()
	var parts: PackedStringArray = OS.get_cmdline_user_args()
	if parts.is_empty():
		parts = ["karten", "verkehr", "siedlungen", "krieg", "gegner", "seefahrt"]
	if parts.has("karten"):
		_maps(data)
	if parts.has("verkehr"):
		_traffic(data)
	if parts.has("siedlungen"):
		_settlements(data)
	if parts.has("krieg"):
		_war(data)
	if parts.has("gegner"):
		_opponents(data, "Gegner", 12000, WorldMap.Landscape.MIXED)
	if parts.has("seefahrt"):
		_opponents(data, "Seefahrt", 24000, WorldMap.Landscape.ISLANDS)
	quit()


func _maps(data: GameData) -> void:
	for size: int in [64, 96, 128]:
		var begin: int = Time.get_ticks_usec()
		var sim: GameSim = GameSim.new_game(data, 1, size, 4)
		var created: int = Time.get_ticks_usec()
		sim.rules.recompute_all()
		var classes: int = Time.get_ticks_usec()
		for i: int in 5000:
			sim.step()
		var stepped: int = Time.get_ticks_usec()
		for i: int in 500:
			var kind: int = SimCommand.Kind.PLACE_BUILDING if i % 2 == 0 else SimCommand.Kind.DEMOLISH
			sim.queue(SimCommand.create(kind, 0, sim.map.starts[0] + 5, &"bauernhof"))
			sim.step()
		var ordered: int = Time.get_ticks_usec()
		var bytes: PackedByteArray = SaveGame.encode(sim)
		var saved: int = Time.get_ticks_usec()
		SaveGame.decode(data, bytes)
		var loaded: int = Time.get_ticks_usec()
		print("%3d x %3d: Karte %d ms | alle Bauklassen %.1f ms | Takt %.4f ms | Takt mit Bauauftrag %.2f ms | Speichern %.1f ms (%d KB) | Laden %d ms" % [
			size, size, (created - begin) / 1000, (classes - created) / 1000.0, (stepped - classes) / 5000000.0,
			(ordered - stepped) / 500000.0, (saved - ordered) / 1000.0, bytes.size() / 1024, (loaded - saved) / 1000])


## Vier Reiche mit vielen Posten; alle greifen ständig an.
func _war(data: GameData) -> void:
	var sim: GameSim = GameSim.new_game(data, 1, 96, 4)
	var center: int = sim.map.grid.index(48, 48)
	for player: int in 4:
		sim.buildings.values()[player].soldiers[1] = 400
		for i: int in 6:
			var post: Building = SettlementBuilder.add(sim, player, &"militaer_3", true, center)
			for t: int in 900:
				if post == null or post.holds_land:
					break
				sim.step()
	var orders: int = 0
	var slowest: int = 0
	var most: int = 0
	var begin: int = Time.get_ticks_usec()
	for i: int in 4000:
		if i % 100 == 0:
			var player: int = i / 100 % 4
			for target: Building in sim.buildings.values():
				if target.player != player and target.holds_land and sim.military.available(player, target) > 8:
					sim.queue(SimCommand.create(SimCommand.Kind.DEV_ADD_SCOUT, player, target.node))
					sim.queue(SimCommand.at_house(SimCommand.Kind.ATTACK, player, target.node, 20))
					orders += 1
					break
		var before: int = Time.get_ticks_usec()
		sim.step()
		slowest = maxi(slowest, Time.get_ticks_usec() - before)
		var outside: int = 0
		for settler: Settler in sim.economy.settlers.values():
			outside += 1 if settler.job == Settler.Job.SOLDIER else 0
		most = maxi(most, outside)
	var fallen: int = 0
	for count: int in sim.military.fallen:
		fallen += count
	print("Krieg: %d Gebäude, %d Angriffe, höchstens %d Soldaten draußen, %d Gefallene | Takt %.3f ms, langsamster %.2f ms" % [
		sim.buildings.size(), orders, most, fallen, (Time.get_ticks_usec() - begin) / 4000000.0, slowest / 1000.0])


## Drei starke Computergegner von Beginn an.
func _opponents(data: GameData, title: String, ticks: int, landscape: int) -> void:
	var folks: Array[StringName] = [&"eichmark", &"nebelfjord", &"sonnenau", &"eichmark"]
	var sim: GameSim = GameSim.new_game(data, 1, 96, 4, folks, landscape)
	for player: int in range(1, 4):
		sim.add_ai(player, data.ai.levels.size() - 1)
	var begin: int = Time.get_ticks_usec()
	var slowest: int = 0
	var late: int = 0
	for i: int in ticks:
		var before: int = Time.get_ticks_usec()
		sim.step()
		var spent: int = Time.get_ticks_usec() - before
		slowest = maxi(slowest, spent)
		late += 1 if spent > 1000000 / data.ticks_per_second else 0
	print("%s: %d Gebäude, %d Abschnitte, %d Schiffe | Takt %.3f ms, langsamster %.2f ms, %d Takte zu lang" % [
		title, sim.buildings.size(), sim.transport.network.segments.size(), sim.shipping.ships.size(), (Time.get_ticks_usec() - begin) / 1000.0 / ticks, slowest / 1000.0, late])


## Vier Siedlungen mit vielen Betrieben, die bauen und arbeiten.
func _settlements(data: GameData) -> void:
	var sim: GameSim = GameSim.new_game(data, 1, 128, 4)
	var types: Array[StringName] = data.building_order.filter(func(id: StringName) -> bool:
		return data.peoples[0].buildings.has(id) and data.buildings[id].work != null)
	for player: int in 4:
		sim.buildings.values()[player].stock.fill(300)
		for type: int in data.wares.size():
			sim.transport.created[player][type] = 300
		sim.buildings.values()[player].settlers = 200
		for i: int in types.size() * 2:
			SettlementBuilder.add(sim, player, types[i % types.size()])
	for i: int in 6000:
		sim.step()
	var begin: int = Time.get_ticks_usec()
	var slowest: int = 0
	for i: int in 3000:
		var before: int = Time.get_ticks_usec()
		sim.step()
		slowest = maxi(slowest, Time.get_ticks_usec() - before)
	var done: int = 0
	for building: Building in sim.buildings.values():
		done += 1 if building.phase == Building.Phase.DONE else 0
	print("Siedlungen: %d Gebäude (%d fertig), %d Abschnitte, %d Siedler unterwegs oder im Betrieb, %d Waren | Takt %.3f ms, langsamster %.2f ms" % [
		sim.buildings.size(), done, sim.transport.network.segments.size(), sim.economy.settlers.size(), sim.transport.wares.size(),
		(Time.get_ticks_usec() - begin) / 3000000.0, slowest / 1000.0])


## Dichtes Straßennetz für vier Spieler unter Dauerlast.
func _traffic(data: GameData) -> void:
	var sim: GameSim = GameSim.new_game(data, 1, 128, 4)
	var rng: SimRng = SimRng.new(3)
	for player: int in 4:
		var near: PackedInt32Array = sim.map.grid.nodes_in_radius(sim.map.starts[player], 8)
		# Genug Siedler, damit jeder Abschnitt besetzt wird.
		sim.buildings.values()[player].settlers = 200
		var hub: int = sim.map.grid.neighbor(sim.map.starts[player], HexGrid.Dir.SE)
		for i: int in 60:
			var path: PackedInt32Array = sim.transport.rules.find_path(hub if i % 3 == 0 else near[rng.below(near.size())], near[rng.below(near.size())], player)
			sim.queue(SimCommand.road(player, path, true))
			sim.step()
	var flags: Array[int] = sim.transport.network.flags.keys()
	for i: int in flags.size():
		var kind: int = SimCommand.Kind.DEV_SET_SINK if i % 5 == 0 else SimCommand.Kind.DEV_SET_SOURCE
		sim.queue(SimCommand.create(kind, sim.transport.network.flags[flags[i]].player, flags[i], data.wares[i % data.wares.size()].id))
	for i: int in 2000:
		sim.step()
	var begin: int = Time.get_ticks_usec()
	var slowest: int = 0
	for i: int in 2000:
		var before: int = Time.get_ticks_usec()
		sim.step()
		slowest = maxi(slowest, Time.get_ticks_usec() - before)
	print("Verkehr: %d Flaggen, %d Abschnitte, %d Träger, %d Waren | Takt %.3f ms, langsamster %.2f ms" % [
		flags.size(), sim.transport.network.segments.size(), sim.transport.carriers.size(), sim.transport.wares.size(),
		(Time.get_ticks_usec() - begin) / 2000000.0, slowest / 1000.0])
