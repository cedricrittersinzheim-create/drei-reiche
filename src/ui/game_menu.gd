class_name GameMenu
extends PanelContainer
## Menü während der Partie: speichern, laden, Lautstärke, Hilfe zu den Tasten.

signal save_requested
signal load_requested
signal menu_requested
signal tutorial_requested

const KEY_HELP: Array[Array] = [
	["W A S D, Pfeile", "Karte verschieben (auch rechte Maustaste ziehen)"],
	["Mausrad", "Zoomen"],
	["Q E", "Drehen (auch mittlere Maustaste ziehen)"],
	["H", "Zum Hauptquartier"],
	["Leertaste, B", "Baumodus"],
	["R  F  G  X", "Straße, Flagge, Geologe, Abriss"],
	["T", "Wirtschaft"],
	["P  1  2  3", "Pause und Tempo"],
	["F5  F9", "Speichern und laden"],
	["Esc", "Abbrechen, schließen, dieses Menü"],
	["F3", "Leistungsanzeige"],
]


func setup(settings: UserSettings) -> void:
	var column: VBoxContainer = VBoxContainer.new()
	column.custom_minimum_size.x = 470.0
	column.add_theme_constant_override("separation", 9)
	add_child(column)
	column.add_child(UiTheme.label("Menü", 22, UiTheme.OCHRE))
	column.add_child(UiTheme.button("Weiterspielen", func() -> void: visible = false))
	var files: HBoxContainer = HBoxContainer.new()
	files.add_theme_constant_override("separation", 9)
	column.add_child(files)
	for entry: Array in [["Speichern (F5)", save_requested], ["Laden (F9)", load_requested]]:
		var order: Signal = entry[1]
		var button: Button = UiTheme.button(str(entry[0]), func() -> void: _choose(order))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		files.add_child(button)
	column.add_child(UiTheme.button("Einführung zeigen", func() -> void: _choose(tutorial_requested)))
	column.add_child(UiTheme.button("Partie verlassen", func() -> void: _choose(menu_requested)))
	column.add_child(HSeparator.new())
	var sound: SoundSettings = SoundSettings.new()
	column.add_child(sound)
	sound.setup(settings)
	column.add_child(HSeparator.new())
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	column.add_child(grid)
	for entry: Array in KEY_HELP:
		grid.add_child(UiTheme.label(str(entry[0]), 14, UiTheme.OCHRE))
		grid.add_child(UiTheme.label(str(entry[1]), 14))
	visible = false


func _choose(order: Signal) -> void:
	visible = false
	order.emit()
