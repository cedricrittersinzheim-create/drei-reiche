class_name MainMenu
extends CanvasLayer
## Hauptmenü: neue Partie einstellen, Spielstand laden, beenden.

signal new_game_requested(seed_value: int, size: int, players: int, level: int, peoples: Array[StringName], landscape: int)
signal load_requested(slot: String)
signal tutorial_requested

var _seed: LineEdit
var _size: OptionButton
var _landscape: OptionButton
var _people: OptionButton
var _rivals: OptionButton
var _opponents: OptionButton
var _level: OptionButton
var _status: Label
var _about: Label
var _data: GameData


func setup(data: GameData, settings: UserSettings) -> void:
	_data = data
	var background: ColorRect = ColorRect.new()
	background.color = Color("1d1712")
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.theme = UiTheme.create()
	add_child(background)
	var picture: TextureRect = TextureRect.new()
	picture.texture = preload("res://assets/images/menue.jpg")
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	picture.modulate = Color(0.62, 0.60, 0.58)
	background.add_child(picture)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.add_child(center)
	var panel: PanelContainer = PanelContainer.new()
	center.add_child(panel)
	var column: VBoxContainer = VBoxContainer.new()
	column.custom_minimum_size.x = 440.0
	column.add_theme_constant_override("separation", 9)
	panel.add_child(column)
	var icon: TextureRect = TextureRect.new()
	icon.texture = preload("res://assets/icons/app_icon.svg")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size.y = 80.0
	column.add_child(icon)
	var title: Label = UiTheme.label("Drei Reiche", 44, UiTheme.OCHRE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	_people = _people_choice()
	_people.item_selected.connect(func(_index: int) -> void: _explain())
	column.add_child(_row("Dein Volk", _people))
	_landscape = OptionButton.new()
	for entry: GameData.LandscapeDef in data.landscapes:
		_landscape.add_item(entry.name)
	_landscape.item_selected.connect(func(_index: int) -> void: _explain())
	column.add_child(_row("Landschaft", _landscape))
	_size = OptionButton.new()
	for entry: GameData.MapSize in data.map_sizes:
		_size.add_item(entry.name)
	_size.select(mini(1, data.map_sizes.size() - 1))
	column.add_child(_row("Kartengröße", _size))
	_opponents = OptionButton.new()
	for count: int in data.max_players:
		_opponents.add_item("keine" if count == 0 else "%d" % count)
	_opponents.select(mini(1, data.max_players - 1))
	_opponents.tooltip_text = "Vom Computer gesteuerte Reiche. Jedes kämpft gegen jedes."
	column.add_child(_row("Gegner", _opponents))
	_rivals = _people_choice()
	_rivals.add_item("gemischt")
	_rivals.select(data.peoples.size())
	_rivals.tooltip_text = "Gemischt: Jeder Gegner spielt ein anderes Volk als du, solange die Auswahl reicht."
	column.add_child(_row("Völker der Gegner", _rivals))
	_level = OptionButton.new()
	for level: AiRules.Level in data.ai.levels:
		_level.add_item("%s (Friede %d Minuten)" % [level.name, level.peace_ticks / data.ticks_per_second / 60])
	_level.select(data.ai.default_level)
	_level.tooltip_text = "Stärkere Gegner bauen schneller und greifen früher und mutiger an.\nWaren oder Wissen bekommen sie nicht geschenkt."
	column.add_child(_row("Stärke", _level))
	_opponents.item_selected.connect(func(index: int) -> void:
		_level.disabled = index == 0
		_rivals.disabled = index == 0)
	_seed = LineEdit.new()
	_seed.placeholder_text = "leer = zufällig"
	_seed.tooltip_text = "Zahl oder Wort. Gleicher Startwert ergibt dieselbe Karte."
	column.add_child(_row("Startwert", _seed))
	_about = UiTheme.label("", 14)
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_about.custom_minimum_size.y = 84.0
	column.add_child(_about)
	_explain()
	column.add_child(UiTheme.button("Neues Spiel", _start))
	var tutorial: Button = UiTheme.button("Einführung", func() -> void: tutorial_requested.emit())
	tutorial.tooltip_text = "Eine ruhige Partie ohne Gegner, in der dir jeder Schritt erklärt wird."
	column.add_child(tutorial)
	column.add_child(_load_button("Spielstand laden", SaveGame.QUICK_SLOT))
	column.add_child(_load_button("Automatische Sicherung laden", SaveGame.AUTO_SLOT))
	var sound: SoundSettings = SoundSettings.new()
	column.add_child(sound)
	sound.setup(settings)
	# Im Browser schließt man den Tab.
	if not OS.has_feature("web"):
		column.add_child(UiTheme.button("Beenden", func() -> void: get_tree().quit()))
	_status = UiTheme.label("", 15, UiTheme.RED)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status)


func _load_button(text: String, slot: String) -> Button:
	var button: Button = UiTheme.button(text, func() -> void: load_requested.emit(slot))
	button.disabled = not SaveGame.exists(slot)
	return button


func show_status(text: String) -> void:
	_status.text = text


func _row(caption: String, control: Control) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	var label: Label = UiTheme.label(caption)
	label.custom_minimum_size.x = 150.0
	row.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	return row


func _people_choice() -> OptionButton:
	var choice: OptionButton = OptionButton.new()
	for people: GameData.PeopleDef in _data.peoples:
		choice.add_item(people.name)
	return choice


func _explain() -> void:
	_about.text = "%s\n%s" % [_data.peoples[_people.selected].description, _data.landscapes[_landscape.selected].description]


## Volk je Spieler, der Mensch zuerst.
func _chosen_peoples() -> Array[StringName]:
	var result: Array[StringName] = [_data.peoples[_people.selected].id]
	for rival: int in _opponents.selected:
		var choice: int = _rivals.selected
		if choice == _data.peoples.size():
			choice = (_people.selected + 1 + rival) % _data.peoples.size()
		result.append(_data.peoples[choice].id)
	return result


func _start() -> void:
	var text: String = _seed.text.strip_edges()
	# Der Zufall wählt nur den Startwert; ab dann ist alles festgelegt.
	var value: int = randi() % 1000000
	if text.is_valid_int():
		value = absi(text.to_int()) & SimRng.MASK
	elif not text.is_empty():
		value = text.hash() & SimRng.MASK
	new_game_requested.emit(value, _data.map_sizes[_size.selected].size, _opponents.selected + 1, _level.selected,
		_chosen_peoples(), _landscape.selected)
