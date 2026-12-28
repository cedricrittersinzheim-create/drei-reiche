extends MilitaryCase
## Eine ganze Partie von der Startkarte aus: Der Spieler rückt mit
## Militärgebäuden vor und erobert das gegnerische Hauptquartier.


func test_real_map_can_be_won() -> void:
	var sim: GameSim = GameSim.new_game(GameData.load_default(), 101, 64, 2)
	var goal: int = sim.map.starts[1]
	for id: StringName in [&"holzfaeller", &"saegewerk", &"steinmetz"] as Array[StringName]:
		check(SettlementBuilder.add(sim, 0, id) != null, "Platz für %s" % id)
	# Die Kampfkraft einer ausgebauten Wirtschaft, ohne sie hier aufzubauen.
	var main: Building = sim.transport.houses.main_storage(0)
	main.soldiers[2] += 14
	for id: StringName in [&"bretter", &"steine"] as Array[StringName]:
		_give(sim, id, 60)
	var post: Building = null
	for i: int in 160:
		_run(sim, 250)
		_check_all(sim, "Takt %d" % sim.tick)
		_check_land(sim, "Takt %d" % sim.tick)
		if sim.military.winner >= 0:
			break
		if post == null or not sim.buildings.has(post.id) or post.holds_land:
			var target: Building = _reachable_target(sim)
			if target != null:
				_attack(sim, 0, target, sim.military.available(0, target))
			else:
				post = SettlementBuilder.add(sim, 0, &"militaer_2", false, goal)
				check(post != null, "Platz für das nächste Militärgebäude")
	check_eq(sim.military.winner, 0, "Sieg nach %d Takten" % sim.tick)


func _reachable_target(sim: GameSim) -> Building:
	for building: Building in sim.buildings.values():
		if building.player == 1 and building.holds_land and sim.military.available(0, building) > 4 \
				and sim.vision[0].state_of(building.node) != Vision.State.UNKNOWN:
			return building
	return null
