class_name SoundBoard
extends Node
## Spielt Musik, Meldungen und Klänge der Oberfläche und verwaltet die Lautstärken.
## Bleibt über Menü und Partie hinweg bestehen.

const EFFECTS: StringName = &"Klang"
const MUSIC: StringName = &"Musik"
const FOLDER: String = "res://assets/sounds/%s.ogg"
const PLAYLIST: PackedStringArray = ["musik_morgen", "musik_handwerk", "musik_nebel"]
## Pause zwischen zwei Stücken in Sekunden.
const MUSIC_REST: float = 25.0
## So viele Klänge der Oberfläche dürfen sich überlagern.
const VOICES: int = 6
## Derselbe Klang ertönt frühestens nach so vielen Millisekunden wieder.
const REPEAT_MS: int = 350

var settings: UserSettings

var _streams: Dictionary[String, AudioStream] = {}
var _voices: Array[AudioStreamPlayer] = []
var _next_voice: int = 0
var _last_played: Dictionary[String, int] = {}
var _music: AudioStreamPlayer
var _rest: Timer
var _piece: int = 0


func setup(user_settings: UserSettings) -> void:
	settings = user_settings
	for bus: StringName in [EFFECTS, MUSIC]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
	settings.changed.connect(_apply_volume)
	_apply_volume()
	for i: int in VOICES:
		var voice: AudioStreamPlayer = AudioStreamPlayer.new()
		voice.bus = EFFECTS
		add_child(voice)
		_voices.append(voice)
	_music = AudioStreamPlayer.new()
	_music.bus = MUSIC
	add_child(_music)
	_rest = Timer.new()
	_rest.one_shot = true
	_rest.timeout.connect(_play_next_piece)
	add_child(_rest)
	_music.finished.connect(func() -> void: _rest.start(MUSIC_REST))
	get_tree().node_added.connect(_on_node_added)
	_play_next_piece()


## Klang aus assets/sounds, beim ersten Mal geladen.
func stream(sound: String) -> AudioStream:
	if not _streams.has(sound):
		_streams[sound] = load(FOLDER % sound)
	return _streams[sound]


func play(sound: String) -> void:
	var now: int = Time.get_ticks_msec()
	if _last_played.has(sound) and now - _last_played[sound] < REPEAT_MS:
		return
	_last_played[sound] = now
	var voice: AudioStreamPlayer = _voices[_next_voice]
	_next_voice = (_next_voice + 1) % VOICES
	voice.stream = stream(sound)
	voice.play()


## Wann der Klang zuletzt zu hören war, in Millisekunden seit Programmstart; -1 = nie.
func last_played(sound: String) -> int:
	return _last_played.get(sound, -1)


func current_piece() -> String:
	return PLAYLIST[(_piece + PLAYLIST.size() - 1) % PLAYLIST.size()]


func _play_next_piece() -> void:
	_music.stream = stream(PLAYLIST[_piece])
	_piece = (_piece + 1) % PLAYLIST.size()
	_music.play()


func _apply_volume() -> void:
	for entry: Array in [[EFFECTS, settings.effects], [MUSIC, settings.music]]:
		var bus: int = AudioServer.get_bus_index(entry[0])
		var percent: int = entry[1]
		AudioServer.set_bus_mute(bus, percent == 0)
		# Das Quadrat entspricht eher dem Empfinden als die lineare Stärke.
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(percent * percent / 10000.0, 0.0001)))


## Jeder Knopf klickt, ohne dass die Oberfläche etwas davon wissen muss.
func _on_node_added(node: Node) -> void:
	var button: BaseButton = node as BaseButton
	if button != null and not button.pressed.is_connected(_click):
		button.pressed.connect(_click)


func _click() -> void:
	play("klick")
