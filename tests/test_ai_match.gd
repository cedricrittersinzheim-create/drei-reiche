extends AiCase
## Eine vollständige Partie: Der Computer beginnt mit nichts als dem
## Hauptquartier und besiegt ein untätiges Reich.


func test_wins_a_whole_match() -> void:
	var sim: GameSim = _ai_game(101, 64, [2, -1])
	for i: int in 200:
		_run(sim, 600)
		if i % 10 == 0:
			_check_all(sim, "Takt %d" % sim.tick)
		if sim.military.winner >= 0:
			break
	_check_all(sim, "Ende")
	check_eq(sim.military.winner, 0, "Sieg nach %d Takten" % sim.tick)
	check(sim.tick > sim.data.ai.levels[2].peace_ticks, "Nicht vor dem Ende des Friedens")
