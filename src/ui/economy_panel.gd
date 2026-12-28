class_name EconomyPanel
extends PanelContainer
## Wirtschaftsfenster: Transport, Verteilung, Werkzeugvorrat und Bestandsgrenzen.

const HEIGHT: float = 430.0
const LIMIT_STEP: int = 5
const HIGHEST_LIMIT: int = 100

var _view: GameView
var _tabs: HBoxContainer = HBoxContainer.new()
var _pages: Array[Control] = []


func setup(view: GameView) -> void:
	_view = view
	custom_minimum_size.x = 430.0
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	add_child(column)
	column.add_child(UiTheme.label("Wirtschaft", 20, UiTheme.OCHRE))
	column.add_child(_tabs)
	var transport: TransportPanel = TransportPanel.new()
	transport.setup(view)
	_add_page(column, "Transport", transport)
	_add_page(column, "Verteilung", _list("Anteil je Betrieb an einer knappen Ware, 0 = keine Lieferung. Baustellen gehen immer vor.", _shares()))
	_add_page(column, "Werkzeuge", _list("So viele Werkzeuge hält der Schlosser vorrätig. Was ein Betrieb gerade braucht, fertigt er ohnehin zuerst.", _tools()))
	_add_page(column, "Vorräte", _list("Ab diesem Bestand im Lager pausieren die Betriebe, die diese Ware herstellen.", _limits()))
	_show(0)


func _add_page(column: VBoxContainer, title: String, page: Control) -> void:
	var index: int = _pages.size()
	var tab: Button = UiTheme.button(title, func() -> void: _show(index))
	tab.toggle_mode = true
	tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab.add_theme_font_size_override("font_size", 14)
	_tabs.add_child(tab)
	page.custom_minimum_size.y = HEIGHT
	column.add_child(page)
	_pages.append(page)


func _show(index: int) -> void:
	for i: int in _pages.size():
		_pages[i].visible = i == index
		(_tabs.get_child(i) as Button).set_pressed_no_signal(i == index)


func _list(hint: String, entries: Array[SettingsList.Entry]) -> SettingsList:
	var list: SettingsList = SettingsList.new()
	list.setup(_view, hint, entries)
	return list


func _entry(command: int, id: StringName, label: String, type: int, highest: int) -> SettingsList.Entry:
	var entry: SettingsList.Entry = SettingsList.Entry.new()
	entry.command = command
	entry.id = id
	entry.label = label
	entry.highest = highest
	entry.stock = func() -> String: return "%d im Lager " % _view.sim.transport.houses.stored(GameView.PLAYER, type)
	return entry


func _settings() -> PlayerSettings:
	return _view.sim.transport.houses.settings[GameView.PLAYER]


## Nur Waren, um die sich mehrere Betriebsarten bewerben.
func _shares() -> Array[SettingsList.Entry]:
	var data: GameData = _view.sim.data
	var result: Array[SettingsList.Entry] = []
	for type: int in data.wares.size():
		var consumers: Array[GameData.BuildingDef] = []
		for id: StringName in data.building_order:
			var def: GameData.BuildingDef = data.buildings[id]
			if def.work != null and def.work.input_for(type) != null:
				consumers.append(def)
		if consumers.size() < 2:
			continue
		for def: GameData.BuildingDef in consumers:
			var entry: SettingsList.Entry = _entry(SimCommand.Kind.SET_SHARE, StringName("%s:%s" % [data.wares[type].id, def.id]),
				"%s → %s" % [data.wares[type].name, def.name], type, data.max_share)
			entry.read = func() -> int: return _settings().share(type, def.id)
			entry.stock = func() -> String: return ""
			result.append(entry)
	return result


func _tools() -> Array[SettingsList.Entry]:
	var data: GameData = _view.sim.data
	var result: Array[SettingsList.Entry] = []
	for type: int in data.wares.size():
		if data.wares[type].is_tool:
			var entry: SettingsList.Entry = _entry(SimCommand.Kind.SET_TOOL_TARGET, data.wares[type].id, data.wares[type].name, type, data.max_tool_target)
			entry.read = func() -> int: return _settings().tool_targets[type]
			result.append(entry)
	return result


func _limits() -> Array[SettingsList.Entry]:
	var data: GameData = _view.sim.data
	var result: Array[SettingsList.Entry] = []
	for type: int in data.wares.size():
		if not data.wares[type].is_tool:
			var entry: SettingsList.Entry = _entry(SimCommand.Kind.SET_STOCK_LIMIT, data.wares[type].id, data.wares[type].name, type, HIGHEST_LIMIT)
			entry.read = func() -> int: return _settings().limits[type]
			entry.step = LIMIT_STEP
			entry.can_be_unlimited = true
			result.append(entry)
	return result
