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
var _coins: CheckButton
var _attack: HBoxContainer
var _attack_count: Label
var _wanted: int = 1
var _raid: Button
var _voyages: HBoxContainer
var _settle: Button
var _explore: Button
var _cancel: Button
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
	_coins = CheckButton.new()
	_coins.text = "Münzen annehmen"
	_coins.tooltip_text = "Je Münze steigt ein Soldat im Rang"
	_coins.focus_mode = Control.FOCUS_NONE
	_coins.toggled.connect(func(active: bool) -> void: _order(SimCommand.Kind.SET_COINS, 1 if active else 0))
	column.add_child(_coins)
	_attack = HBoxContainer.new()
	column.add_child(_attack)
	_attack.add_child(UiTheme.button("−", func() -> void: _change_count(-1)))
	_attack_count = UiTheme.label("", 16, UiTheme.OCHRE)
	_attack_count.custom_minimum_size.x = 96.0
	_attack_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_attack.add_child(_attack_count)
	_attack.add_child(UiTheme.button("+", func() -> void: _change_count(1)))
	_attack.add_child(UiTheme.button("Alle", func() -> void: _change_count(1000)))
	_attack.add_child(UiTheme.button("Angreifen", func() -> void: _order(SimCommand.Kind.ATTACK, _wanted)))
	_raid = UiTheme.button("", func() -> void: _order(SimCommand.Kind.RAID, _view.sim.data.raid_max))
	_raid.tooltip_text = "Soldaten aus den Lagern bei deinem Hafen setzen mit dem Schiff über"
	column.add_child(_raid)
	_voyages = HBoxContainer.new()
	column.add_child(_voyages)
	_settle = UiTheme.button("Expedition", func() -> void: _view.select_tool(GameView.Tool.EXPEDITION))
	_settle.tooltip_text = "Einen Hafen an einem fernen Ufer gründen"
	_voyages.add_child(_settle)
	_explore = UiTheme.button("Meer erkunden", func() -> void: _order(SimCommand.Kind.EXPLORE_SEA, 0))
	_explore.tooltip_text = "Ein Schiff segelt in unbekannte Gewässer und kehrt zurück"
	_voyages.add_child(_explore)
	_cancel = UiTheme.button("Fahrt absagen", func() -> void: _order(SimCommand.Kind.CANCEL_VOYAGE, 0))
	_voyages.add_child(_cancel)
	var row: HBoxContainer = HBoxContainer.new()
	column.add_child(row)
	_demolish = UiTheme.button("Abreißen", _tear_down)
	row.add_child(_demolish)
	row.add_child(UiTheme.button("Schließen", func() -> void: _view.select_house(0)))
	_view.house_selected.connect(func() -> void:
		_wanted = 1
		refresh())
	refresh()


func _tear_down() -> void:
	_view.give_order(SimCommand.Kind.DEMOLISH, _view.sim.buildings[_view.selected_house].node)


func _order(kind: int, value: int) -> void:
	_view.sim.queue(SimCommand.at_house(kind, GameView.PLAYER, _view.sim.buildings[_view.selected_house].node, value))
	_elapsed = REFRESH_SECONDS


func _change_count(by: int) -> void:
	_wanted += by
	refresh()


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
	var def: GameData.BuildingDef = _view.sim.transport.houses.def_of(building)
	_title.text = def.name
	if building.player != GameView.PLAYER:
		_show_enemy(building)
		return
	_attack.visible = false
	_raid.visible = false
	var is_harbor: bool = _view.sim.transport.houses.is_harbor(building)
	var voyage: Voyage = _view.sim.shipping.voyage_from(building) if is_harbor else null
	_voyages.visible = is_harbor
	_settle.visible = voyage == null
	_explore.visible = voyage == null
	_cancel.visible = voyage != null
	_coins.visible = def.military != null and building.phase == Building.Phase.DONE
	_coins.set_pressed_no_signal(building.accepts_coins)
	_status.text = status_text(_view.sim, building)
	_wares.text = _ware_text(building, def)
	_wares.visible = not _wares.text.is_empty()
	_demolish.visible = not def.headquarters
	_place()


func _show_enemy(building: Building) -> void:
	_coins.visible = false
	_demolish.visible = false
	_wares.visible = false
	_voyages.visible = false
	var by_sea: int = _view.sim.shipping.available_by_sea(GameView.PLAYER, building) if building.holds_land else 0
	_raid.visible = by_sea > 0
	_raid.text = "Übers Meer angreifen: %d Soldaten" % by_sea
	var ready: int = _view.sim.military.available(GameView.PLAYER, building) if building.holds_land else 0
	_wanted = clampi(_wanted, 1, maxi(1, ready))
	_attack.visible = ready > 0
	_attack_count.text = "%d von %d" % [_wanted, ready]
	if not building.holds_land:
		_status.text = "Gegnerisches Gebäude. Es fällt, wenn der Gegner das Land verliert."
	elif ready > 0:
		_status.text = "Gegnerisches Militärgebäude. So viele Soldaten in Reichweite können angreifen, die stärksten zuerst."
	elif by_sea > 0:
		_status.text = "Gegnerisches Militärgebäude. Zu Lande ist niemand in Reichweite, aber dein Hafen liegt am selben Meer."
	else:
		_status.text = "Gegnerisches Militärgebäude. Keine freien Soldaten in Reichweite: Je Gebäude bleibt einer zurück."
	_place()


## Sagt in einem Satz, was gerade geschieht oder woran es hakt.
static func status_text(sim: GameSim, building: Building) -> String:
	var def: GameData.BuildingDef = sim.transport.houses.def_of(building)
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
	if sim.transport.houses.is_harbor(building):
		return _harbor_text(sim, building)
	if def.headquarters or def.storage:
		return "Freie Siedler: %d, Lasttiere: %d, Soldaten: %d" % [building.settlers, building.animals, sim.transport.houses.soldier_count(building)]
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


static func _harbor_text(sim: GameSim, building: Building) -> String:
	var text: String = "Siedler: %d, Soldaten: %d, eigene Schiffe: %d" % [building.settlers, sim.transport.houses.soldier_count(building), sim.shipping.count_ships(building.player)]
	var voyage: Voyage = sim.shipping.voyage_from(building)
	if voyage != null:
		var missing: int = 0
		for need: Vector2i in voyage.wanted:
			missing += need.y
		var purpose: String = ["Expedition", "Erkundung", "Angriff übers Meer"][voyage.kind]
		return text + "\n%s: %s" % [purpose, "wartet auf ein Schiff" if voyage.ready else "es fehlen noch %d Lasten" % missing]
	if not building.packed.is_empty():
		text += "\n%d Lasten warten auf ein Schiff" % building.packed.size()
	return text


static func _problem(sim: GameSim, building: Building, work: GameData.WorkDef) -> String:
	if work.is_indoor():
		match sim.economy.production.obstacle(building):
			Production.Obstacle.NO_DEPOSIT:
				return "Das Vorkommen ist erschöpft"
			Production.Obstacle.NO_ORDER:
				return "Kein Werkzeug gewünscht, siehe Werkzeugvorrat (T)"
			Production.Obstacle.ENOUGH_SHIPS:
				return "Genug Schiffe, siehe Werkzeugvorrat (T)"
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
	if def.military != null and building.phase == Building.Phase.DONE:
		var ranks: Array[GameData.RankDef] = _view.sim.data.ranks
		for rank: int in range(ranks.size() - 1, -1, -1):
			var count: int = building.garrison.reduce(func(sum: int, state: Vector2i) -> int: return sum + (1 if state.x == rank else 0), 0)
			if count > 0:
				lines.append("%s: %d" % [ranks[rank].name, count])
		lines.append("Münzen: %d von %d" % [building.stock[_view.sim.data.coin], def.military.coins])
		return "\n".join(lines)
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
