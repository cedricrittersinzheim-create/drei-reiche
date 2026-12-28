class_name AiCase
extends TransportCase
## Gemeinsame Hilfen für Tests mit Computergegnern.


func _ai_game(seed_value: int, size: int, levels: PackedInt32Array) -> GameSim:
	var sim: GameSim = GameSim.new_game(GameData.load_default(), seed_value, size, levels.size())
	for player: int in levels.size():
		if levels[player] >= 0:
			sim.add_ai(player, levels[player])
	return sim


func _finished(sim: GameSim, player: int, type: StringName) -> int:
	var total: int = 0
	for building: Building in sim.buildings.values():
		if building.player == player and building.type == type and building.phase == Building.Phase.DONE:
			total += 1
	return total
