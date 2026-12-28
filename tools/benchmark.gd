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
	quit()
