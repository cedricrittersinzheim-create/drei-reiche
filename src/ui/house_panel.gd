class_name HousePanel
extends PanelContainer
## Fenster zum angeklickten Gebäude: Zustand, Bestand und Abriss.

const REFRESH_SECONDS: float = 0.25
## Abstand zum linken und unteren Rand; darunter steht die Leistungsanzeige.
const MARGIN: Vector2 = Vector2(12.0, 44.0)

var _view: GameView
var _title: Label
var _status: Label
var _wares: Label
var _demolish: Button
var _elapsed: float = 0.0


func setup(view: GameView) -> void:
	_view = view
	custom_minimum_size.x = 330.0
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	add_child(column)
	_title = UiTheme.label("", 20, UiTheme.OCHRE)
	column.add_child(_title)
	_status = UiTheme.label("", 15)
	_status.custom_minimum_size.x = 300.0
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status)
	_wares = UiTheme.label("", 14, UiTheme.PAPER_DIM)
	column.add_child(_wares)
	var row: HBoxContainer = HBoxContainer.new()
	column.add_child(row)
	_demolish = UiTheme.button("Abreißen", _tear_down)
	row.add_child(_demolish)
	row.add_child(UiTheme.button("Schließen", func() -> void: _view.select_house(0)))
	_view.house_selected.connect(refresh)
	refresh()


func _tear_down() -> void:
	_view.give_order(SimCommand.Kind.DEMOLISH, _view.sim.buildings[_view.selected_house].node)


func _process(delta: float) -> void:
	_elapsed += delta
	if visible and _elapsed >= REFRESH_SECONDS:
		refresh()
	if visible:
		_place()


## Umbrochener Text kennt seine Höhe erst im nächsten Bild, daher laufend.
func _place() -> void:
	reset_size()
	position = Vector2(MARGIN.x, get_parent_area_size().y - size.y - MARGIN.y)


func refresh() -> void:
	_elapsed = 0.0
	if not _view.sim.buildings.has(_view.selected_house):
		_view.selected_house = 0
	visible = _view.selected_house != 0
	if not visible:
		return
	var building: Building = _view.sim.buildings[_view.selected_house]
	var def: GameData.BuildingDef = _view.sim.data.buildings[building.type]
	_title.text = def.name
	_status.text = status_text(_view.sim, building)
	_wares.text = _ware_text(building, def)
	_wares.visible = not _wares.text.is_empty()
	_demolish.visible = not def.headquarters
	_place()


## Sagt in einem Satz, was gerade geschieht oder woran es hakt.
static func status_text(sim: GameSim, building: Building) -> String:
	var def: GameData.BuildingDef = sim.data.buildings[building.type]
	var crew: Settler = sim.economy.settlers.get(building.crew)
	if building.phase != Building.Phase.DONE or def.work != null:
		if crew == null:
			if not _is_connected(sim, building):
				return "Keine Straße zu einem Lager"
			return "Wartet auf einen freien Siedler" if sim.transport.houses.free_settlers(building.player) == 0 else "Ein Siedler wird gerufen"
		if crew.task == Settler.Task.TRAVEL:
			return "%s ist unterwegs" % _worker_name(building, def)
	match building.phase:
		Building.Phase.LEVELING:
			return "Der Bauplatz wird eingeebnet"
		Building.Phase.CONSTRUCTION:
			return "Im Bau: %d von %d Abschnitten" % [building.steps_done, sim.transport.houses.total_steps(building)] \
				+ ("" if crew.timer > 0 else ", wartet auf Waren")
	if def.headquarters or def.storage:
		return "Freie Siedler: %d, Lasttiere: %d" % [building.settlers, building.animals]
	if def.work == null:
		return "Fertig, aber noch ohne Aufgabe"
	if building.exhausted:
		return "%s findet nichts mehr zu tun" % def.work.worker
	if def.work.input >= 0 and crew.task == Settler.Task.INSIDE and crew.timer == 0 and building.stock[def.work.input] == 0:
		return "%s wartet auf %s" % [def.work.worker, sim.data.wares[def.work.input].name]
	if crew.task == Settler.Task.INSIDE and def.work.action != "craft":
		return "%s ruht sich aus" % def.work.worker
	return "%s arbeitet" % def.work.worker


static func _worker_name(building: Building, def: GameData.BuildingDef) -> String:
	match building.phase:
		Building.Phase.LEVELING:
			return "Planierer"
		Building.Phase.CONSTRUCTION:
			return "Bauarbeiter"
	return def.work.worker


static func _is_connected(sim: GameSim, building: Building) -> bool:
	var houses: Houses = sim.transport.houses
	for store: Building in houses.storages(building.player):
		if sim.transport.network.ticks_between(houses.flag_of(store), houses.flag_of(building)) >= 0:
			return true
	return false


func _ware_text(building: Building, def: GameData.BuildingDef) -> String:
	var lines: PackedStringArray = PackedStringArray()
	var wares: Array[GameData.WareDef] = _view.sim.data.wares
	for type: int in wares.size():
		var cost: int = def.cost.get(wares[type].id, 0)
		if building.phase != Building.Phase.DONE:
			if cost > 0:
				lines.append("%s: %d von %d geliefert" % [wares[type].name, building.stock[type] + building.built_in[type], cost])
		elif def.storage:
			lines.append("%s: %d" % [wares[type].name, building.stock[type]])
		elif def.work != null and def.work.input == type:
			lines.append("%s: %d von %d vorrätig" % [wares[type].name, building.stock[type], def.work.input_stock])
	return "\n".join(lines)
