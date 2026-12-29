class_name Hud
extends CanvasLayer
## Spieloberfläche: Kopfleiste, Baumenü, Minimap, Meldungen und Hinweise.

signal save_requested
signal load_requested
signal menu_requested
signal message_shown(is_error: bool)
## 1 = gewonnen, -1 = verloren.
signal decided(outcome: int)

const SIZE_TABS: Array[Array] = [
	[BuildRules.BuildClass.SMALL, "Klein"],
	[BuildRules.BuildClass.MEDIUM, "Mittel"],
	[BuildRules.BuildClass.LARGE, "Groß"],
	[BuildRules.BuildClass.MINE, "Berg"],
	[BuildRules.BuildClass.HARBOR, "Hafen"],
]
const CLASS_TEXT: Dictionary[int, String] = {
	BuildRules.BuildClass.NONE: "Nicht bebaubar",
	BuildRules.BuildClass.FLAG: "Platz für eine Flagge",
	BuildRules.BuildClass.SMALL: "Kleiner Bauplatz",
	BuildRules.BuildClass.MEDIUM: "Mittlerer Bauplatz",
	BuildRules.BuildClass.LARGE: "Großer Bauplatz",
	BuildRules.BuildClass.MINE: "Platz für ein Bergwerk",
	BuildRules.BuildClass.HARBOR: "Hafenplatz",
}
const MESSAGE_SECONDS: float = 5.0
const MAX_MESSAGES: int = 6

var _view: GameView
var _runner: SimRunner
var _root: Control = Control.new()
var _build_panel: PanelContainer
var _build_list: VBoxContainer
var _description: Label
var _tab_buttons: Dictionary[int, Button] = {}
var _tool_buttons: Dictionary[int, Button] = {}
var _speed_buttons: Dictionary[int, Button] = {}
var _build_toggle: Button
var _clock: Label
var _messages: VBoxContainer
var _tooltip: PanelContainer
var _tooltip_title: Label
var _tooltip_text: Label
var _performance: Label
var _developer: PanelContainer
var _economy: EconomyPanel
var _economy_toggle: Button
var _house: HousePanel
var _stock: Label
var _result: PanelContainer
var _result_title: Label
var _result_text: Label
## Die Partie ist entschieden und das Ergebnis schon gezeigt.
var _is_decided: bool = false
var _menu: GameMenu
var _tutorial: Tutorial = null
var _active_tab: int = BuildRules.BuildClass.SMALL


func setup(view: GameView, runner: SimRunner, visuals: VisualConfig, settings: UserSettings) -> void:
	_view = view
	_runner = runner
	_root.theme = UiTheme.create()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_create_top_bar()
	_create_build_panel()
	_create_minimap(visuals)
	_create_messages()
	_create_tooltip()
	_create_performance()
	_create_developer_panel()
	_create_economy_panel()
	_create_house_panel()
	_create_result_panel()
	_create_menu(settings)
	_is_decided = _outcome() != 0
	_view.build_mode_changed.connect(_on_build_mode_changed)
	_view.tool_changed.connect(_on_tool_changed)
	_show_tab(_active_tab)
	set_speed(_runner.speed)
	_on_build_mode_changed(_view.build_mode)


func _create_top_bar() -> void:
	var bar: PanelContainer = PanelContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 10)
	bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_root.add_child(bar)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	bar.add_child(row)
	_build_toggle = UiTheme.button("Baumodus", func() -> void: _view.set_build_mode(not _view.build_mode))
	_build_toggle.toggle_mode = true
	_build_toggle.tooltip_text = "Raster und Bauplätze zeigen (Leertaste)"
	row.add_child(_build_toggle)
	_economy_toggle = UiTheme.button("Wirtschaft", _toggle_economy)
	_economy_toggle.toggle_mode = true
	_economy_toggle.tooltip_text = "Transport, Verteilung, Werkzeuge, Vorräte und Militär (T)"
	row.add_child(_economy_toggle)
	row.add_child(VSeparator.new())
	for entry: Array in [[0, "Pause", "Pause (P)"], [1, "1×", "Normales Tempo (1)"], [2, "2×", "Doppeltes Tempo (2)"], [4, "4×", "Vierfaches Tempo (3)"]]:
		var value: int = entry[0]
		var button: Button = UiTheme.button(str(entry[1]), func() -> void: set_speed(value))
		button.toggle_mode = true
		button.tooltip_text = str(entry[2])
		row.add_child(button)
		_speed_buttons[value] = button
	_clock = UiTheme.label("0:00:00", 18)
	_clock.custom_minimum_size.x = 82.0
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clock.tooltip_text = "Spielzeit"
	_clock.mouse_filter = Control.MOUSE_FILTER_STOP
	row.add_child(_clock)
	row.add_child(VSeparator.new())
	_stock = UiTheme.label("", 14)
	_stock.tooltip_text = "Vorrat in deinen Lagern, freie Siedler und Soldaten in Gebäuden"
	_stock.mouse_filter = Control.MOUSE_FILTER_STOP
	row.add_child(_stock)
	row.add_child(VSeparator.new())
	var menu_button: Button = UiTheme.button("Menü", _toggle_menu)
	menu_button.tooltip_text = "Speichern, laden, Lautstärke, Einführung und Tasten (Esc)"
	row.add_child(menu_button)


func _create_build_panel() -> void:
	_build_panel = PanelContainer.new()
	_build_panel.position = Vector2(12.0, 70.0)
	_build_panel.custom_minimum_size = Vector2(330.0, 0.0)
	_root.add_child(_build_panel)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_build_panel.add_child(column)
	column.add_child(UiTheme.label("Bauen", 22, UiTheme.OCHRE))
	var tools: HBoxContainer = HBoxContainer.new()
	column.add_child(tools)
	for entry: Array in [[GameView.Tool.ROAD, "Straße", "Straße bauen (R)"], [GameView.Tool.FLAG, "Flagge", "Flagge setzen (F)"],
			[GameView.Tool.GEOLOGIST, "Geologe", "Geologen zu einer Flagge am Berg schicken (G)"],
			[GameView.Tool.DEMOLISH, "Abriss", "Straße, Flagge oder Gebäude entfernen (X)"]]:
		var kind: int = entry[0]
		var button: Button = UiTheme.button(str(entry[1]), func() -> void:
			_view.select_tool(GameView.Tool.NONE if _view.tool == kind else kind))
		button.toggle_mode = true
		button.tooltip_text = str(entry[2])
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size", 14)
		tools.add_child(button)
		_tool_buttons[kind] = button
	var tabs: HBoxContainer = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 3)
	column.add_child(tabs)
	var atlas: Texture2D = preload("res://assets/icons/build_icons.svg")
	for entry: Array in SIZE_TABS:
		var size_class: int = entry[0]
		var tab: Button = UiTheme.button(str(entry[1]), func() -> void: _show_tab(size_class))
		var icon: AtlasTexture = AtlasTexture.new()
		icon.atlas = atlas
		icon.region = Rect2(BuildOverlay.ICON_CELL[size_class] * 128, 0, 128, 128)
		tab.icon = icon
		tab.expand_icon = true
		tab.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tab.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		tab.custom_minimum_size = Vector2(60.0, 68.0)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.add_theme_font_size_override("font_size", 13)
		tab.toggle_mode = true
		tabs.add_child(tab)
		_tab_buttons[size_class] = tab
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.custom_minimum_size.y = 400.0
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_build_list = VBoxContainer.new()
	_build_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build_list.add_theme_constant_override("separation", 4)
	scroll.add_child(_build_list)
	_description = UiTheme.label("", 14, UiTheme.PAPER_DIM)
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.custom_minimum_size = Vector2(300.0, 84.0)
	column.add_child(_description)


func _show_tab(size_class: int) -> void:
	_active_tab = size_class
	for key: int in _tab_buttons:
		_tab_buttons[key].set_pressed_no_signal(key == size_class)
	for child: Node in _build_list.get_children():
		child.queue_free()
		_build_list.remove_child(child)
	for def: GameData.BuildingDef in _view.people().buildings.values():
		if def.size != size_class or def.headquarters:
			continue
		var id: StringName = def.id
		var button: Button = UiTheme.button("", func() -> void: _toggle_building(id))
		button.toggle_mode = true
		button.set_meta("id", id)
		button.custom_minimum_size.y = 34.0
		button.tooltip_text = def.description
		var row: HBoxContainer = HBoxContainer.new()
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var title: Label = UiTheme.label(def.name)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(title)
		# Drei Baustoffe brauchen mehr Platz.
		row.add_child(UiTheme.label(_cost_text(def), 13 if def.cost.size() < 3 else 11, UiTheme.PAPER_DIM))
		button.add_child(row)
		_build_list.add_child(button)
	_on_tool_changed()


func _cost_text(def: GameData.BuildingDef) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for id: StringName in def.cost:
		parts.append("%d %s" % [def.cost[id], _view.sim.data.wares[_view.sim.data.ware_index(id)].name])
	return ", ".join(parts)


## Nötiges Werkzeug und Zutaten in einer Zeile.
func _need_text(def: GameData.BuildingDef) -> String:
	if def.work == null:
		return ""
	var data: GameData = _view.sim.data
	var parts: PackedStringArray = PackedStringArray()
	for input: GameData.InputDef in def.work.inputs:
		parts.append(HousePanel.input_name(data, input))
	if def.work.tool >= 0:
		parts.append("%s (%d im Lager)" % [data.wares[def.work.tool].name, _view.sim.transport.houses.stored(GameView.PLAYER, def.work.tool)])
	return "" if parts.is_empty() else "\nBraucht: " + ", ".join(parts)


func _toggle_building(id: StringName) -> void:
	if _view.tool == GameView.Tool.BUILDING and _view.selected_building == id:
		_view.select_tool(GameView.Tool.NONE)
	else:
		_view.select_tool(GameView.Tool.BUILDING, id)


func _on_build_mode_changed(active: bool) -> void:
	_build_panel.visible = active
	_build_toggle.set_pressed_no_signal(active)


func _on_tool_changed() -> void:
	for kind: int in _tool_buttons:
		_tool_buttons[kind].set_pressed_no_signal(_view.tool == kind)
	for button: Button in _build_list.get_children():
		button.set_pressed_no_signal(_view.tool == GameView.Tool.BUILDING and button.get_meta("id") == _view.selected_building)
	match _view.tool:
		GameView.Tool.BUILDING:
			var def: GameData.BuildingDef = _view.people().buildings[_view.selected_building]
			_description.text = def.description + _need_text(def) \
				+ "\nLinksklick steckt den Bauplatz ab, Rechtsklick bricht ab. Gebaut wird, sobald eine Straße zum Lager führt."
		GameView.Tool.GEOLOGIST:
			_description.text = "Klicke eine Flagge nahe am Berg an. Ein Siedler mit Hammer untersucht die Umgebung und stellt Schilder auf."
		GameView.Tool.EXPEDITION:
			_description.text = "Ringe zeigen freie Hafenplätze an bekannten Ufern. Klicke einen an: Ein Schiff bringt Baustoffe und Siedler dorthin. Weitere Ufer findet, wer das Meer erkundet."
		GameView.Tool.FLAG:
			_description.text = "Flaggen brauchen mindestens zwei Kanten Abstand. Auf einer Straße teilen sie den Abschnitt: Mehr Träger, mehr Durchsatz."
		GameView.Tool.ROAD:
			_description.text = "Klicke Anfang und Ende an; der Weg wird gesucht. Mit Umschalt entstehen Flaggen entlang der Straße. Rechtsklick bricht ab."
		GameView.Tool.DEMOLISH:
			_description.text = "Entfernt Straßen, Flaggen und Gebäude. Mit der Flagge fallen ihre Straßen und das angeschlossene Gebäude, mit einem Militärgebäude das Land, das nur es hält. Getragene und eingelagerte Waren gehen verloren."
		_:
			_description.text = "Wähle ein Gebäude. Die Symbole auf der Karte zeigen, was wo passt."


func _create_minimap(visuals: VisualConfig) -> void:
	var panel: PanelContainer = PanelContainer.new()
	_root.add_child(panel)
	var minimap: Minimap = Minimap.new()
	minimap.setup(_view, visuals)
	panel.add_child(minimap)
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN


func _create_messages() -> void:
	_messages = VBoxContainer.new()
	_messages.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_messages)
	_messages.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 14)
	_messages.offset_top = 70.0
	_messages.grow_horizontal = Control.GROW_DIRECTION_BEGIN


func show_message(text: String, is_error: bool = false) -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(UiTheme.label(text, 15, UiTheme.RED if is_error else UiTheme.PAPER))
	_messages.add_child(panel)
	if _messages.get_child_count() > MAX_MESSAGES:
		_messages.get_child(0).free()
	var tween: Tween = panel.create_tween()
	tween.tween_interval(MESSAGE_SECONDS)
	tween.tween_property(panel, "modulate:a", 0.0, 0.6)
	tween.tween_callback(panel.queue_free)
	message_shown.emit(is_error)


func _create_tooltip() -> void:
	_tooltip = PanelContainer.new()
	_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_tooltip)
	var column: VBoxContainer = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 0)
	_tooltip.add_child(column)
	_tooltip_title = UiTheme.label("", 15)
	_tooltip_text = UiTheme.label("", 13, UiTheme.PAPER_DIM)
	column.add_child(_tooltip_title)
	column.add_child(_tooltip_text)
	_tooltip.visible = false


func _create_performance() -> void:
	_performance = UiTheme.label("", 14)
	_performance.add_theme_color_override("font_outline_color", Color.BLACK)
	_performance.add_theme_constant_override("outline_size", 5)
	_performance.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_performance)
	_performance.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 14)
	_performance.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_performance.visible = false


func _create_developer_panel() -> void:
	_developer = PanelContainer.new()
	_root.add_child(_developer)
	var column: VBoxContainer = VBoxContainer.new()
	_developer.add_child(column)
	column.add_child(UiTheme.label("Entwicklerwerkzeuge", 16, UiTheme.OCHRE))
	var reveal: CheckButton = CheckButton.new()
	reveal.text = "Nebel ausblenden (nur Anzeige)"
	reveal.focus_mode = Control.FOCUS_NONE
	reveal.toggled.connect(_view.set_reveal_all)
	column.add_child(reveal)
	column.add_child(UiTheme.button("Testspäher in Bildmitte", func() -> void:
		var target: Vector3 = _view.camera_rig.target
		_view.give_order(SimCommand.Kind.DEV_ADD_SCOUT, _view.space.nearest_node(target.x, target.z))))
	column.add_child(UiTheme.button("Testspäher entfernen", func() -> void:
		_view.give_order(SimCommand.Kind.DEV_REMOVE_SCOUTS, 0)))
	_developer.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 12)
	_developer.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_developer.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_developer.visible = false


func _create_economy_panel() -> void:
	_economy = EconomyPanel.new()
	_root.add_child(_economy)
	_economy.setup(_view)
	_economy.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE, 12)
	_economy.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_economy.grow_vertical = Control.GROW_DIRECTION_BOTH
	# Meldungen darüber und Minimap darunter bleiben sichtbar.
	_economy.offset_top -= 40.0
	_economy.offset_bottom -= 40.0
	_economy.visible = false


func _create_house_panel() -> void:
	_house = HousePanel.new()
	_root.add_child(_house)
	_house.setup(_view)


func _create_menu(settings: UserSettings) -> void:
	_menu = GameMenu.new()
	_root.add_child(_menu)
	_menu.setup(settings)
	_menu.save_requested.connect(save_requested.emit)
	_menu.load_requested.connect(load_requested.emit)
	_menu.menu_requested.connect(menu_requested.emit)
	_menu.tutorial_requested.connect(start_tutorial)


func _toggle_menu() -> void:
	_menu.visible = not _menu.visible
	_menu.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)


## Zeigt die Einführung unten links; eine laufende beginnt von vorn.
func start_tutorial() -> void:
	if _tutorial != null:
		_tutorial.close()
	_tutorial = Tutorial.new()
	_root.add_child(_tutorial)
	_tutorial.setup(_view, {
		"build": _build_toggle, "economy": _economy_toggle, "economy_panel": _economy, "fast": _speed_buttons[4],
		"road": _tool_buttons[GameView.Tool.ROAD], "flag": _tool_buttons[GameView.Tool.FLAG], "geologist": _tool_buttons[GameView.Tool.GEOLOGIST],
	})
	_tutorial.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 12)
	_tutorial.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_tutorial.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_tutorial.step_done.connect(message_shown.emit.bind(false))
	_tutorial.closed.connect(func() -> void: _tutorial = null)


func _create_result_panel() -> void:
	_result = PanelContainer.new()
	_root.add_child(_result)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	_result.add_child(column)
	_result_title = UiTheme.label("", 34, UiTheme.OCHRE)
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_result_title)
	_result_text = UiTheme.label("", 17)
	_result_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_result_text)
	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(row)
	row.add_child(UiTheme.button("Weiter ansehen", func() -> void: _result.visible = false))
	row.add_child(UiTheme.button("Hauptmenü", func() -> void: menu_requested.emit()))
	_result.visible = false


## 1 = gewonnen, -1 = verloren, 0 = noch offen.
func _outcome() -> int:
	if _view.sim.transport.houses.realms[GameView.PLAYER] == Houses.Realm.DEFEATED:
		return -1
	return 1 if _view.sim.military.winner == GameView.PLAYER else 0


func _check_outcome() -> void:
	var outcome: int = _outcome()
	if _is_decided or outcome == 0:
		return
	_is_decided = true
	decided.emit(outcome)
	_result_title.text = "Sieg!" if outcome > 0 else "Niederlage"
	_result_text.text = "Kein anderes Reich hält noch Land." if outcome > 0 else "Dein letztes Gebiet ist gefallen."
	_result_text.text += "\nSpielzeit %s, gefallene Soldaten: %d" % [_clock.text, _view.sim.military.fallen[GameView.PLAYER]]
	_result.visible = true
	_result.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)


func _toggle_economy() -> void:
	_economy.visible = not _economy.visible
	_economy_toggle.set_pressed_no_signal(_economy.visible)


func set_speed(value: int) -> void:
	_runner.speed = value
	for key: int in _speed_buttons:
		_speed_buttons[key].set_pressed_no_signal(key == value)


func _process(_delta: float) -> void:
	var seconds: int = _view.sim.tick / _view.sim.data.ticks_per_second
	_clock.text = "%d:%02d:%02d" % [seconds / 3600, seconds / 60 % 60, seconds % 60]
	for event: GameSim.SimEvent in _view.sim.take_events():
		if event.player == GameView.PLAYER:
			show_message(event.text, event.is_error)
	_update_stock()
	_check_outcome()
	_update_tooltip()
	if _performance.visible:
		_performance.text = "%d Bilder/s   Qualitätsstufe %d von %d   Takt %.2f ms   Zeichenaufrufe %d   Dreiecke %d Tsd." % [
			Engine.get_frames_per_second(), QualityGovernor.LEVELS.size() - _view.quality.level, QualityGovernor.LEVELS.size(), _runner.last_step_usec / 1000.0,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000]


func _update_stock() -> void:
	var houses: Houses = _view.sim.transport.houses
	var parts: PackedStringArray = PackedStringArray()
	for id: StringName in [&"staemme", &"bretter", &"steine", &"ziegel", &"kohle", &"eisen"] as Array[StringName]:
		var type: int = _view.sim.data.ware_index(id)
		if _view.people().uses[type] == 0:
			continue
		parts.append("%s %d" % [_view.sim.data.wares[type].name, houses.stored(GameView.PLAYER, type)])
	var food: int = 0
	for type: int in _view.sim.data.wares.size():
		if _view.sim.data.wares[type].is_food:
			food += houses.stored(GameView.PLAYER, type)
	parts.append("Nahrung %d" % food)
	parts.append("Siedler %d" % houses.free_settlers(GameView.PLAYER))
	var soldiers: int = 0
	for building: Building in houses.all.values():
		if building.player == GameView.PLAYER:
			soldiers += houses.soldier_count(building)
	parts.append("Soldaten %d" % soldiers)
	var text: String = "   ".join(parts)
	if _stock.text != text:
		_stock.text = text


func _update_tooltip() -> void:
	var node: int = _view.target_node
	var sign: Geology.Sign = _view.sim.economy.geology.signs.get(node)
	if sign != null and sign.player != GameView.PLAYER:
		sign = null
	var enemy: Building = _view.enemy_house_at(node) if node != HexGrid.NONE else null
	_tooltip.visible = (_view.build_mode or sign != null or enemy != null) and node != HexGrid.NONE \
		and _view.sim.vision[GameView.PLAYER].state_of(node) != Vision.State.UNKNOWN
	if not _tooltip.visible:
		return
	var sim: GameSim = _view.sim
	var terrain_name: String = sim.data.terrains[sim.map.terrain[node * 2]].name
	var good: bool = _view.target_reason == BuildRules.Reason.OK
	match _view.tool:
		GameView.Tool.ROAD:
			_tooltip_title.text = "Straße"
			if not good:
				_tooltip_text.text = BuildRules.REASON_TEXT[_view.target_reason]
			elif _view.road_start == HexGrid.NONE:
				_tooltip_text.text = "Anfang wählen"
			elif _view.road_path.is_empty():
				_tooltip_text.text = "Ende wählen"
			else:
				_tooltip_text.text = "%d Kanten, Gehzeit %.0f s" % [_view.road_path.size() - 1,
					float(sim.transport.rules.path_ticks(_view.road_path)) / sim.data.ticks_per_second]
			_tooltip_text.add_theme_color_override("font_color", UiTheme.GREEN if good else UiTheme.RED)
		GameView.Tool.GEOLOGIST:
			_tooltip_title.text = "Geologe"
			_tooltip_text.text = "Von hier aus den Berg untersuchen" if good else BuildRules.REASON_TEXT[_view.target_reason]
			_tooltip_text.add_theme_color_override("font_color", UiTheme.GREEN if good else UiTheme.RED)
		GameView.Tool.BUILDING, GameView.Tool.FLAG, GameView.Tool.EXPEDITION:
			_tooltip_title.text = _tool_name()
			_tooltip_text.text = BuildRules.REASON_TEXT[_view.target_reason]
			_tooltip_text.add_theme_color_override("font_color", UiTheme.GREEN if good else UiTheme.RED)
		_:
			_tooltip_title.text = _describe_node(node)
			_tooltip_text.text = "%s, Höhe %d" % [terrain_name, sim.map.heights[node] - sim.data.sea_level]
			if enemy != null:
				_tooltip_text.text = "Gebäude eines Gegners, Klick zeigt Angriff und Stärke" if enemy.holds_land else "Gebäude eines Gegners"
			if sign != null:
				_tooltip_text.text += "\nGeologe: %s" % _describe_sign(sign)
			_tooltip_text.add_theme_color_override("font_color", UiTheme.PAPER_DIM)
	_tooltip.reset_size()
	var mouse: Vector2 = _root.get_local_mouse_position() + Vector2(22.0, 18.0)
	_tooltip.position = mouse.min(_root.size - _tooltip.size - Vector2(8.0, 8.0))


func _tool_name() -> String:
	match _view.tool:
		GameView.Tool.FLAG:
			return "Flagge"
		GameView.Tool.EXPEDITION:
			return "Expedition"
	return _view.people().buildings[_view.selected_building].name


static func _describe_sign(sign: Geology.Sign) -> String:
	if sign.level == 0:
		return "nichts gefunden"
	return "%s %s" % [["wenig", "einiges an", "viel"][sign.level - 1], Economy.DEPOSIT_NAME[sign.kind]]


func _describe_node(node: int) -> String:
	var sim: GameSim = _view.sim
	if not _view.sees(node) and maxi(sim.map.object_kind[node], sim.vision[GameView.PLAYER].known_kind[node]) >= WorldMap.Obj.FLAG:
		return _describe_memory(node)
	match sim.map.object_kind[node]:
		WorldMap.Obj.TREE:
			return "Baum" if sim.map.tree_stage(node) == sim.data.tree_stages - 1 else "Junger Baum"
		WorldMap.Obj.ROCK:
			return "Felsen (Vorrat %d)" % sim.map.rock_amount(node)
		WorldMap.Obj.FIELD:
			return "Reifes Getreidefeld" if sim.map.object_data[node] == Forest.RIPE else "Getreidefeld"
		WorldMap.Obj.FLAG:
			return _describe_flag(sim.transport.network.flags[node])
		WorldMap.Obj.ROAD:
			var segment: RoadSegment = sim.transport.network.segments[sim.map.object_ref[node]]
			if segment.carriers.is_empty():
				return "Straße, Träger ist unterwegs" if segment.recruit != 0 else "Straße ohne Träger: keine Verbindung zum Lager oder niemand frei"
			return "Straße mit Träger" + (" und Lasttier" if segment.carriers.size() > 1 else "")
		WorldMap.Obj.BUILDING, WorldMap.Obj.BUILDING_PART:
			var building: Building = sim.buildings[sim.map.object_ref[node]]
			return "%s%s" % ["" if building.phase == Building.Phase.DONE else "Baustelle: ", sim.transport.houses.def_of(building).name]
	if sim.map.owner[node] != GameView.PLAYER:
		return "Außerhalb deines Gebiets"
	return CLASS_TEXT[sim.rules.classes[node]]


## Außer Sicht weiß der Spieler nur, was er zuletzt gesehen hat.
func _describe_memory(node: int) -> String:
	var sight: Vision = _view.sim.vision[GameView.PLAYER]
	match sight.known_kind[node]:
		WorldMap.Obj.BUILDING, WorldMap.Obj.BUILDING_PART:
			var def: GameData.BuildingDef = _view.sim.data.buildings.values()[sight.known_look[node] & 63]
			return "Zuletzt gesehen: %s" % def.name
		WorldMap.Obj.FLAG:
			return "Zuletzt gesehen: Flagge"
		WorldMap.Obj.ROAD:
			return "Zuletzt gesehen: Straße"
	return "Außerhalb deines Gebiets"


func _describe_flag(flag: RoadFlag) -> String:
	var data: GameData = _view.sim.data
	var text: String = "Flagge (%d von %d Waren)" % [flag.wares.size(), data.flag_capacity]
	match flag.depot:
		RoadFlag.Depot.SOURCE:
			text += ", Testquelle für %s" % data.wares[flag.depot_ware].name
		RoadFlag.Depot.SINK:
			text += ", Testabnehmer"
	return text


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if event.is_action("pause"):
		set_speed(1 if _runner.speed == 0 else 0)
	elif event.is_action("tempo_1"):
		set_speed(1)
	elif event.is_action("tempo_2"):
		set_speed(2)
	elif event.is_action("tempo_4"):
		set_speed(4)
	elif event.is_action("speichern"):
		save_requested.emit()
	elif event.is_action("laden"):
		load_requested.emit()
	elif event.is_action("warenliste"):
		_toggle_economy()
	elif event.is_action("abbrechen") and (_menu.visible or not _view.can_step_back()):
		_toggle_menu()
	elif event.is_action("leistung"):
		_performance.visible = not _performance.visible
	elif event.is_action("entwickler"):
		_developer.visible = not _developer.visible
	else:
		return
	get_viewport().set_input_as_handled()
