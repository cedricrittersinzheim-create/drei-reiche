class_name WorldSound
extends Node3D
## Macht hörbar, was in der Nähe der Kamera geschieht: Arbeit, Kampf, Wald und Meer.
## Liest die Simulation nur. Was der Nebel verdeckt, bleibt still.

## Klänge je Tätigkeit im Freien und jeder wievielte Schlag zu hören ist.
const WORK_SOUNDS: Dictionary[String, Array] = {
	"fell": [["faellen_1", "faellen_2"], 1],
	"quarry": [["picken_1", "picken_2"], 1],
	"plant": [["graben"], 1],
	"farm": [["ernten"], 2],
	"fish": [["angeln"], 5],
	"hunt": [["jagen"], 9],
}
## Klänge der Betriebe, die im Haus arbeiten. Alle anderen sind leise.
const HOUSE_SOUNDS: Dictionary[StringName, String] = {
	&"saegewerk": "saegen",
	&"schlosserei": "schmieden",
	&"waffenschmiede": "schmieden",
	&"muenzpraegerei": "schmieden",
	&"eisenschmelze": "feuer",
	&"ziegelei": "feuer",
	&"werft": "haemmern_1",
	&"kohlemine": "picken_1",
	&"eisenmine": "picken_2",
	&"goldmine": "picken_1",
	&"granitmine": "picken_2",
}
## Zwischen zwei Klängen desselben Betriebs liegen so viele Takte.
const HOUSE_PAUSE: int = 70
## Ein Schlag der Figur in Takten; passt zu TrafficView._busy_pose.
const SWING: float = TAU / 0.5
const TREE_FALL: int = 6
const VOICES: int = 14
const HEARING: float = 46.0
const REFERENCE_DISTANCE: float = 15.0
const AMBIENCE_SECONDS: float = 0.4
const AMBIENCE_RADIUS: int = 7
const ALARM_MS: int = 40000

var _view: GameView
var _board: SoundBoard
var _voices: Array[AudioStreamPlayer3D] = []
var _next_voice: int = 0
var _meadow: AudioStreamPlayer
var _surf: AudioStreamPlayer
var _tick: int
var _since_ambience: float = AMBIENCE_SECONDS
var _last_alarm: int = -ALARM_MS
var _played: Dictionary[String, int] = {}


func setup(view: GameView, runner: SimRunner, board: SoundBoard) -> void:
	_view = view
	_board = board
	_tick = view.sim.tick
	for i: int in VOICES:
		var voice: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
		voice.bus = SoundBoard.EFFECTS
		voice.unit_size = REFERENCE_DISTANCE
		voice.max_distance = CameraRig.MAX_DISTANCE
		voice.attenuation_filter_cutoff_hz = 20500.0
		add_child(voice)
		_voices.append(voice)
	_meadow = _ambience("wiese")
	_surf = _ambience("brandung")
	runner.stepped.connect(_on_stepped)


## Wie oft ein Klang in der Landschaft zu hören war; für Tests.
func played(sound: String) -> int:
	return _played.get(sound, 0)


func _ambience(sound: String) -> AudioStreamPlayer:
	var player: AudioStreamPlayer = AudioStreamPlayer.new()
	player.bus = SoundBoard.EFFECTS
	player.stream = _board.stream(sound)
	player.volume_db = -60.0
	add_child(player)
	player.play()
	return player


func _process(delta: float) -> void:
	_since_ambience += delta
	if _since_ambience < AMBIENCE_SECONDS:
		return
	_since_ambience = 0.0
	var wet: float = water_share()
	# Von weit oben klingt alles leiser.
	var near: float = 1.0 - 0.6 * inverse_lerp(CameraRig.MIN_DISTANCE, CameraRig.MAX_DISTANCE, _view.camera_rig.distance)
	_fade(_meadow, near * sqrt(1.0 - wet) * 0.7)
	_fade(_surf, near * sqrt(minf(wet * 1.6, 1.0)) * 0.7)


func _fade(player: AudioStreamPlayer, loudness: float) -> void:
	var tween: Tween = create_tween()
	tween.tween_property(player, "volume_db", linear_to_db(maxf(loudness, 0.001)), AMBIENCE_SECONDS)


## Anteil des Wassers um die Bildmitte, 0 bis 1.
func water_share() -> float:
	var map: WorldMap = _view.sim.map
	var target: Vector3 = _view.camera_rig.target
	var wet: int = 0
	var nodes: PackedInt32Array = map.grid.nodes_in_radius(_view.space.nearest_node(target.x, target.z), AMBIENCE_RADIUS)
	for node: int in nodes:
		wet += 1 if map.heights[node] <= _view.sim.data.sea_level else 0
	return float(wet) / nodes.size()


func _on_stepped() -> void:
	var sim: GameSim = _view.sim
	var steps: int = sim.tick - _tick
	_tick = sim.tick
	var besieged: bool = false
	for settler: Settler in sim.economy.settlers.values():
		if settler.task == Settler.Task.SIEGE:
			var target: Building = sim.buildings.get(settler.target)
			besieged = besieged or (target != null and target.player == GameView.PLAYER)
			if settler.foe != 0 and _strikes(sim.tick, steps):
				_play_at(["schwerter_1", "schwerter_2"], settler.node())
		elif settler.timer > 0:
			_hear_settler(settler, steps)
	if besieged and Time.get_ticks_msec() - _last_alarm >= ALARM_MS:
		_last_alarm = Time.get_ticks_msec()
		_board.play("alarm")


func _hear_settler(settler: Settler, steps: int) -> void:
	var house: Building = _view.sim.buildings.get(settler.house)
	if settler.task == Settler.Task.INSIDE and house != null:
		if house.phase == Building.Phase.CONSTRUCTION:
			if _strikes(settler.timer, steps):
				_play_at(["haemmern_1", "haemmern_2"], house.node)
		elif house.product != Building.NOTHING and HOUSE_SOUNDS.has(house.type) and _passes(settler.timer, steps, HOUSE_PAUSE):
			_play_at([HOUSE_SOUNDS[house.type]], house.node)
	elif settler.task == Settler.Task.WORK:
		match settler.job:
			Settler.Job.LEVELER:
				if _strikes(settler.timer, steps):
					_play_at(["graben"], settler.node())
			Settler.Job.GEOLOGIST:
				if _strikes(settler.timer, steps):
					_play_at(["picken_1", "picken_2"], settler.node())
			Settler.Job.WORKER:
				if house != null:
					_hear_worker(settler, _view.sim.transport.houses.def_of(house).work.action, steps)


func _hear_worker(settler: Settler, action: String, steps: int) -> void:
	if action == "fell" and settler.timer <= TREE_FALL and settler.timer + steps > TREE_FALL:
		_play_at(["baum_faellt"], settler.node())
	elif WORK_SOUNDS.has(action):
		var gap: int = WORK_SOUNDS[action][1]
		if _strikes(settler.timer, steps, gap):
			_play_at(WORK_SOUNDS[action][0], settler.node())


## Schlug die Figur in den letzten Takten zu? timer läuft rückwärts.
static func _strikes(timer: int, steps: int, gap: int = 1) -> bool:
	return floori((timer + steps - PI) / (SWING * gap)) != floori((timer - PI) / (SWING * gap))


static func _passes(timer: int, steps: int, gap: int) -> bool:
	return (timer + steps) / gap != timer / gap


func _play_at(sounds: Array, node: int) -> void:
	var place: Vector3 = _view.space.node_position(node)
	if place.distance_to(_view.camera_rig.target) > HEARING or not _view.sees(node):
		return
	var voice: AudioStreamPlayer3D = _voices[_next_voice]
	# Sind alle Stimmen belegt, geht der neue Klang unter statt einen anderen abzuschneiden.
	if voice.playing:
		return
	_next_voice = (_next_voice + 1) % VOICES
	var sound: String = sounds[randi() % sounds.size()]
	_played[sound] = _played.get(sound, 0) + 1
	voice.position = place
	voice.stream = _board.stream(sound)
	voice.pitch_scale = randf_range(0.93, 1.08)
	voice.play()
