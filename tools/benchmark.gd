extends SceneTree
## Messwerte ohne Grafik: godot --headless --path . -s tools/benchmark.gd


func _initialize() -> void:
	var data: GameData = GameData.load_default()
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
			sim.queue(SimCommand.create(kind, 0, sim.map.starts[0], &"bauernhof"))
			sim.step()
		var ordered: int = Time.get_ticks_usec()
		var bytes: PackedByteArray = SaveGame.encode(sim)
		var saved: int = Time.get_ticks_usec()
		SaveGame.decode(data, bytes)
		var loaded: int = Time.get_ticks_usec()
		print("%3d x %3d: Karte %d ms | alle Bauklassen %.1f ms | Takt %.4f ms | Takt mit Bauauftrag %.2f ms | Speichern %.1f ms (%d KB) | Laden %d ms" % [
			size, size, (created - begin) / 1000, (classes - created) / 1000.0, (stepped - classes) / 5000000.0,
			(ordered - stepped) / 500000.0, (saved - ordered) / 1000.0, bytes.size() / 1024, (loaded - saved) / 1000])
	_traffic(data)
	quit()


## Dichtes Straßennetz für vier Spieler unter Dauerlast.
func _traffic(data: GameData) -> void:
	var sim: GameSim = GameSim.new_game(data, 1, 128, 4)
	var rng: SimRng = SimRng.new(3)
	for player: int in 4:
		var near: PackedInt32Array = sim.map.grid.nodes_in_radius(sim.map.starts[player], 8)
		for i: int in 60:
			var path: PackedInt32Array = sim.transport.rules.find_path(near[rng.below(near.size())], near[rng.below(near.size())], player)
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
