class_name TestCase
extends RefCounted
## Kleine Testbasis ohne Fremd-Addon. Methoden mit Präfix "test_" werden
## vom Testläufer automatisch gefunden.

var failures: PackedStringArray = PackedStringArray()
var checks: int = 0


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)


func check_eq(actual: Variant, expected: Variant, message: String) -> void:
	checks += 1
	if actual != expected:
		failures.append("%s: erwartet %s, erhalten %s" % [message, expected, actual])


## Ebene Wiesenkarte im Besitz von Spieler 0, für gezielte Regelprüfungen.
static func flat_sim(size: int = 24) -> GameSim:
	var game_data: GameData = GameData.load_default()
	var sim: GameSim = GameSim.new()
	sim.data = game_data
	sim.map_seed = 1
	sim.map = WorldMap.new(size, size)
	sim.map.heights.fill(game_data.sea_level + 2)
	sim.map.owner.fill(0)
	sim.map.starts.append(size * size / 2 + size / 2)
	sim.vision.append(Vision.new(sim.map.grid))
	sim.rules = BuildRules.new(sim.map, game_data)
	sim.transport = Transport.new(RoadRules.new(sim.rules), 1)
	return sim


static func order(sim: GameSim, kind: int, node: int, type: StringName = &"") -> void:
	sim.queue(SimCommand.create(kind, 0, node, type))
	sim.step()
