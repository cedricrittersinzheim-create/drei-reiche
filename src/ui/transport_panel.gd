class_name TransportPanel
extends ScrollContainer
## Transportreihenfolge: Was oben steht, holen die Träger zuerst.

const REFRESH_SECONDS: float = 0.4

var _view: GameView
var _rows: Array[HBoxContainer] = []
var _elapsed: float = 0.0


func setup(view: GameView) -> void:
	_view = view
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	add_child(column)
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(UiTheme.label("Was oben steht, holen die Träger zuerst.", 13, UiTheme.PAPER_DIM))
	var head: HBoxContainer = _row(column)
	for text: String in ["Ware", "im Lager", "unterwegs"]:
		head.add_child(_cell(text, 13, UiTheme.PAPER_DIM))
	for position_in_order: int in view.sim.data.wares.size():
		var row: HBoxContainer = _row(column)
		for i: int in 3:
			row.add_child(_cell("", 15, UiTheme.PAPER))
		row.add_child(_arrow("Früher", position_in_order, -1))
		row.add_child(_arrow("Später", position_in_order, 1))
		_rows.append(row)
	(_rows[0].get_child(3) as Button).disabled = true
	(_rows[_rows.size() - 1].get_child(4) as Button).disabled = true
	refresh()


func _row(parent: Control) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	parent.add_child(row)
	return row


func _cell(text: String, size_in_pixels: int, color: Color) -> Label:
	var cell: Label = UiTheme.label(text, size_in_pixels, color)
	cell.custom_minimum_size.x = 84.0
	return cell


func _arrow(text: String, at: int, step: int) -> Button:
	var button: Button = UiTheme.button(text, func() -> void: _move(at, step))
	button.add_theme_font_size_override("font_size", 13)
	return button


func _move(at: int, step: int) -> void:
	var order: PackedInt32Array = _view.sim.transport.transport_order(GameView.PLAYER)
	var goal: int = at + step
	# Waren, die das eigene Volk nicht kennt, stehen nicht in der Liste.
	while goal > 0 and goal < order.size() - 1 and _view.people().uses[order[goal]] == 0:
		goal += step
	_view.sim.queue(SimCommand.transport_rank(GameView.PLAYER, _view.sim.data.wares[order[at]].id, goal))
	_elapsed = REFRESH_SECONDS


func _process(delta: float) -> void:
	_elapsed += delta
	if is_visible_in_tree() and _elapsed >= REFRESH_SECONDS:
		_elapsed = 0.0
		refresh()


func refresh() -> void:
	var transport: Transport = _view.sim.transport
	var order: PackedInt32Array = transport.transport_order(GameView.PLAYER)
	var moving: PackedInt32Array = PackedInt32Array()
	moving.resize(_rows.size())
	for ware: Ware in transport.wares.values():
		if ware.player == GameView.PLAYER:
			moving[ware.type] += 1
	for i: int in _rows.size():
		var type: int = order[i]
		_rows[i].visible = _view.people().uses[type] == 1
		(_rows[i].get_child(0) as Label).text = _view.sim.data.wares[type].name
		(_rows[i].get_child(1) as Label).text = str(transport.houses.stored(GameView.PLAYER, type))
		(_rows[i].get_child(2) as Label).text = str(moving[type])
