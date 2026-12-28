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
			var tool: int = def.work.tool if building.phase == Building.Phase.DONE else Settler.NOTHING
			if tool >= 0 and sim.transport.houses.stored(building.player, tool) == 0:
				return "Es fehlt ein Werkzeug: %s" % sim.data.wares[tool].name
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
	if def.military != null:
		if building.besieger != 0:
			return "Wird angegriffen!"
		if not building.holds_land:
			return "Wartet auf Soldaten"
		var place: String = "An der Grenze" if sim.military.is_at_border(building) else "Im Hinterland"
		return "%s: %d von %d Soldaten, gewünscht %d" % [place, building.garrison.size(), def.military.soldiers, sim.military.wanted_soldiers(building)]
	if def.work == null:
		return "Fertig, aber noch ohne Aufgabe"
	if building.product != Building.NOTHING:
		return "%s arbeitet: %s" % [def.work.worker, "Lasttier" if building.product == Building.ANIMAL else sim.data.wares[building.product].name]
	if crew.task == Settler.Task.INSIDE:
		var problem: String = _problem(sim, building, def.work)
		if not problem.is_empty():
			return problem
		if not def.work.is_indoor():
			return "%s ruht sich aus" % def.work.worker
	return "%s arbeitet" % def.work.worker


static func _problem(sim: GameSim, building: Building, work: GameData.WorkDef) -> String:
	if work.is_indoor():
		match sim.economy.production.obstacle(building):
			Production.Obstacle.NO_DEPOSIT:
				return "Das Vorkommen ist erschöpft"
			Production.Obstacle.NO_ORDER:
				return "Kein Werkzeug gewünscht, siehe Werkzeugvorrat (T)"
			Production.Obstacle.LIMIT:
				return "Der Vorrat reicht, siehe Bestandsgrenzen (T)"
			Production.Obstacle.INPUT:
				var names: PackedStringArray = PackedStringArray()
				for input: GameData.InputDef in work.inputs:
					if not Array(input.types).any(func(type: int) -> bool: return building.stock[type] > 0):
						names.append(input_name(sim.data, input))
				return "%s wartet auf %s" % [work.worker, " und ".join(names)]
		return ""
	if not work.outputs.is_empty() and sim.economy.production.is_enough(building.player, work.outputs[0]):
		return "Der Vorrat reicht, siehe Bestandsgrenzen (T)"
	return "%s findet nichts mehr zu tun" % work.worker if building.exhausted else ""


## "Nahrung", wenn mehrere Waren recht sind, sonst der Name der Ware.
static func input_name(data: GameData, input: GameData.InputDef) -> String:
	return data.wares[input.types[0]].name if input.types.size() == 1 else "Nahrung"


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
			if building.stock[type] > 0:
				lines.append("%s: %d" % [wares[type].name, building.stock[type]])
	if def.storage and building.phase == Building.Phase.DONE:
		return _in_columns(lines)
	if def.work != null and building.phase == Building.Phase.DONE:
		for input: GameData.InputDef in def.work.inputs:
			var amount: int = 0
			for type: int in input.types:
				amount += building.stock[type]
			lines.append("%s: %d von %d vorrätig" % [input_name(_view.sim.data, input), amount, input.stock])
	return "\n".join(lines)


## Zwei Waren je Zeile, damit volle Lager ins Bild passen.
static func _in_columns(lines: PackedStringArray) -> String:
	var rows: PackedStringArray = PackedStringArray()
	for i: int in range(0, lines.size(), 2):
		rows.append("   ".join(lines.slice(i, i + 2)))
	return "\n".join(rows)
