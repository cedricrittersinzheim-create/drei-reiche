class_name SettingsList
extends ScrollContainer
## Zeilen mit Name, Bestand, Wert und zwei Knöpfen für Wirtschaftsvorgaben.

const REFRESH_SECONDS: float = 0.3


class Entry:
	extends RefCounted
	var label: String
	var command: int
	var id: StringName
	var read: Callable
	## Bestand als Text; leer, wenn er hier nichts sagt.
	var stock: Callable
	var highest: int
	var step: int = 1
	## Über dem höchsten Wert folgt "keine Grenze".
	var can_be_unlimited: bool = false


var _view: GameView
var _entries: Array[Entry] = []
var _values: Array[Label] = []
var _stocks: Array[Label] = []
var _elapsed: float = 0.0


func setup(view: GameView, hint: String, entries: Array[Entry]) -> void:
	_view = view
	_entries = entries
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var column: VBoxContainer = VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 3)
	add_child(column)
	var text: Label = UiTheme.label(hint, 13, UiTheme.PAPER_DIM)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(text)
	for entry: Entry in entries:
		var row: HBoxContainer = HBoxContainer.new()
		column.add_child(row)
		var title: Label = UiTheme.label(entry.label, 15)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(title)
		var stock: Label = UiTheme.label("", 13, UiTheme.PAPER_DIM)
		row.add_child(stock)
		_stocks.append(stock)
		row.add_child(_button("−", entry, -1))
		var value: Label = UiTheme.label("", 15, UiTheme.OCHRE)
		value.custom_minimum_size.x = 48.0
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(value)
		_values.append(value)
		row.add_child(_button("+", entry, 1))
	refresh()


func _button(text: String, entry: Entry, direction: int) -> Button:
	var button: Button = UiTheme.button(text, func() -> void: _change(entry, direction))
	button.custom_minimum_size.x = 32.0
	button.set_meta("id", entry.id)
	return button


func _change(entry: Entry, direction: int) -> void:
	_view.sim.queue(SimCommand.setting(entry.command, GameView.PLAYER, entry.id, next_value(entry, direction)))
	_elapsed = REFRESH_SECONDS


static func next_value(entry: Entry, direction: int) -> int:
	var value: int = entry.read.call()
	if value == PlayerSettings.NO_LIMIT:
		return entry.highest if direction < 0 else value
	value += direction * entry.step
	if value > entry.highest and entry.can_be_unlimited:
		return PlayerSettings.NO_LIMIT
	return clampi(value, 0, entry.highest)


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= REFRESH_SECONDS and is_visible_in_tree():
		refresh()


func refresh() -> void:
	_elapsed = 0.0
	for i: int in _entries.size():
		var value: int = _entries[i].read.call()
		_values[i].text = "keine" if value == PlayerSettings.NO_LIMIT else str(value)
		_stocks[i].text = str(_entries[i].stock.call())
