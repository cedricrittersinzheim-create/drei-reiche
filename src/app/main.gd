class_name Main
extends Node
## Einstieg: prüft die Daten, zeigt das Hauptmenü und verwaltet die Partie.

const AUTOSAVE_SECONDS: float = 300.0

var data: GameData
var visuals: VisualConfig
var library: AssetLibrary = AssetLibrary.new()
var view: GameView = null
var hud: Hud = null
var runner: SimRunner = null
var settings: UserSettings
var sounds: SoundBoard = null

var _menu: MainMenu = null
var _since_autosave: float = 0.0


func _ready() -> void:
	InputSetup.register()
	data = GameData.load_default()
	visuals = VisualConfig.load_default()
	var errors: PackedStringArray = data.errors.duplicate()
	errors.append_array(visuals.errors)
	if not errors.is_empty():
		_show_data_errors(errors)
		return
	settings = UserSettings.load_or_default()
	sounds = SoundBoard.new()
	add_child(sounds)
	sounds.setup(settings)
	show_menu()


func show_menu(status: String = "") -> void:
	_close_game()
	_close_menu()
	_menu = MainMenu.new()
	add_child(_menu)
	_menu.setup(data, settings)
	_menu.show_status(status)
	_menu.new_game_requested.connect(start_new_game)
	_menu.load_requested.connect(load_game)
	_menu.tutorial_requested.connect(start_tutorial)


## level: Schwierigkeitsgrad aller Gegner; -1 = sie bleiben untätig, für Tests und Bilder.
func start_new_game(seed_value: int, size: int, players: int, level: int = -1, peoples: Array[StringName] = [],
		landscape: int = WorldMap.Landscape.MIXED) -> void:
	var sim: GameSim = GameSim.new_game(data, seed_value, size, players, peoples, landscape)
	if level >= 0:
		for player: int in range(1, players):
			sim.add_ai(player, level)
	open_game(sim)
	hud.show_message("Karte mit Startwert %d" % seed_value)


## Ruhige Partie ohne Gegner, in der die Einführung läuft.
func start_tutorial() -> void:
	open_game(GameSim.new_game(data, Tutorial.MAP_SEED, Tutorial.MAP_SIZE, 1))
	hud.start_tutorial()


func load_game(slot: String) -> void:
	var result: SaveGame.LoadResult = SaveGame.load_slot(data, slot)
	if result.sim != null:
		open_game(result.sim)
		hud.show_message("Spielstand geladen")
	elif hud != null:
		hud.show_message(result.error, true)
	else:
		_menu.show_status(result.error)


func save_game(slot: String) -> void:
	var error: String = SaveGame.save(view.sim, slot)
	if not error.is_empty():
		hud.show_message(error, true)
	elif slot == SaveGame.QUICK_SLOT:
		hud.show_message("Spiel gespeichert")


func open_game(sim: GameSim) -> void:
	_close_game()
	_close_menu()
	runner = SimRunner.new()
	runner.sim = sim
	add_child(runner)
	view = GameView.new()
	add_child(view)
	view.setup(sim, visuals, library)
	view.runner = runner
	hud = Hud.new()
	add_child(hud)
	hud.setup(view, runner, visuals, settings)
	var world_sound: WorldSound = WorldSound.new()
	view.add_child(world_sound)
	world_sound.setup(view, runner, sounds)
	view.tool_used.connect(func(accepted: bool) -> void: sounds.play("setzen" if accepted else "verboten"))
	hud.message_shown.connect(func(is_error: bool) -> void: sounds.play("warnung" if is_error else "meldung"))
	hud.decided.connect(func(outcome: int) -> void: sounds.play("sieg" if outcome > 0 else "niederlage"))
	hud.save_requested.connect(save_game.bind(SaveGame.QUICK_SLOT))
	hud.load_requested.connect(func() -> void: load_game.call_deferred(SaveGame.QUICK_SLOT))
	hud.menu_requested.connect(func() -> void: show_menu.call_deferred())
	_since_autosave = 0.0


func _process(delta: float) -> void:
	if view == null or runner.speed == 0:
		return
	_since_autosave += delta
	if _since_autosave >= AUTOSAVE_SECONDS:
		_since_autosave = 0.0
		save_game(SaveGame.AUTO_SLOT)


func _close_game() -> void:
	for node: Node in [hud, view, runner]:
		if node != null:
			node.free()
	hud = null
	view = null
	runner = null


func _close_menu() -> void:
	if _menu != null:
		_menu.queue_free()
		_menu = null


func _show_data_errors(errors: PackedStringArray) -> void:
	for error: String in errors:
		push_error("Spieldaten: " + error)
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	var label: Label = UiTheme.label("Die Spieldaten sind fehlerhaft:\n\n" + "\n".join(errors), 18, UiTheme.RED)
	label.position = Vector2(40.0, 40.0)
	layer.add_child(label)
