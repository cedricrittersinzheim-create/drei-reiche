class_name SimRunner
extends Node
## Treibt die Simulation im festen Takt an, unabhängig von der Bildrate.

const MAX_STEPS_PER_FRAME: int = 16
## Zeitgrenze je Bild, damit langsame Rechner nicht einfrieren.
const FRAME_BUDGET_USEC: int = 12000

signal stepped

var sim: GameSim
## 0 = Pause, sonst 1, 2 oder 4.
var speed: int = 1
var last_step_usec: int = 0

var _accumulator: float = 0.0


## Anteil des angefangenen Takts, für weiche Bewegungen zwischen zwei Takten.
func fraction() -> float:
	return clampf(_accumulator * sim.data.ticks_per_second, 0.0, 1.0)


func _process(delta: float) -> void:
	if sim == null:
		return
	if speed == 0:
		# In der Pause bleiben Bauaufträge möglich: Sie wirken im nächsten Takt.
		return
	var tick_length: float = 1.0 / sim.data.ticks_per_second
	_accumulator = minf(_accumulator + delta * speed, tick_length * MAX_STEPS_PER_FRAME)
	var begin: int = Time.get_ticks_usec()
	var advanced: bool = false
	while _accumulator >= tick_length:
		_accumulator -= tick_length
		var before: int = Time.get_ticks_usec()
		sim.step()
		advanced = true
		last_step_usec = Time.get_ticks_usec() - before
		if Time.get_ticks_usec() - begin > FRAME_BUDGET_USEC:
			break
	if advanced:
		stepped.emit()
