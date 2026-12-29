class_name Tutorial
extends PanelContainer
## Geführte Einführung: nennt den nächsten Schritt und erkennt am Zustand der
## Partie, ob er getan ist. Lässt sich in jeder Partie starten; was schon
## erledigt ist, wird übersprungen.

signal step_done
signal closed

## Partie der Einführung aus dem Hauptmenü.
const MAP_SEED: int = 20
const MAP_SIZE: int = 64
const WIDTH: float = 400.0
const CAMERA_MOVE: float = 6.0
const CHECK_SECONDS: float = 0.25


class Step:
	extends RefCounted
	var title: String
	var text: String
	var is_done: Callable
	## Bedienelement, das gerade gebraucht wird, oder null.
	var hint: Control

	func _init(new_title: String, new_text: String, condition: Callable, control: Control = null) -> void:
		title = new_title
		text = new_text
		is_done = condition
		hint = control


var steps: Array[Step] = []
## Nummer des laufenden Schritts; steps.size() = geschafft.
var current: int = 0

var _view: GameView
var _houses: Houses
var _start_target: Vector3
var _start_view: Vector2
var _title: Label
var _text: Label
var _count: Label
var _skip: Button
var _hint: Control = null
var _since_check: float = 0.0
var _time: float = 0.0


## controls: Knöpfe der Oberfläche, auf die gezeigt wird.
func setup(view: GameView, controls: Dictionary[String, Control]) -> void:
	_view = view
	_houses = view.sim.transport.houses
	_start_target = view.camera_rig.target
	_start_view = Vector2(view.camera_rig.yaw, view.camera_rig.distance)
	var column: VBoxContainer = VBoxContainer.new()
	column.custom_minimum_size.x = WIDTH
	column.add_theme_constant_override("separation", 7)
	add_child(column)
	_count = UiTheme.label("", 13, UiTheme.PAPER_DIM)
	column.add_child(_count)
	_title = UiTheme.label("", 20, UiTheme.OCHRE)
	column.add_child(_title)
	_text = UiTheme.label("", 15)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size.x = WIDTH
	column.add_child(_text)
	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 8)
	column.add_child(row)
	_skip = UiTheme.button("Schritt überspringen", _advance)
	row.add_child(_skip)
	row.add_child(UiTheme.button("Einführung beenden", close))
	_create_steps(controls)
	_skip_done()
	_show_step()


func close() -> void:
	_set_hint(null)
	closed.emit()
	queue_free()


func _create_steps(controls: Dictionary[String, Control]) -> void:
	var names: Dictionary[StringName, GameData.BuildingDef] = _view.people().buildings
	var build: Control = controls["build"]
	steps = [
		Step.new("Umsehen", "Das große Haus mit der Fahne ist dein Hauptquartier. Dort lagern alle Waren, und dort warten deine Siedler.\n\nVerschiebe die Karte mit W A S D oder mit gedrückter rechter Maustaste. Das Mausrad zoomt, Q und E drehen.",
			_has_looked_around),
		Step.new("Baumodus", "Öffne den Baumodus mit der Leertaste oder dem Knopf oben. Kleine Symbole zeigen dann, was an jeder Stelle Platz hat.",
			func() -> bool: return _view.build_mode or _has(&"holzfaeller"), build),
		Step.new("Holzfäller", "Ohne Holz kein Haus. Wähle links unter „Klein“ den %s und klicke auf einen Bauplatz nahe bei Bäumen.\n\nDamit ist der Platz nur abgesteckt: Siedler brauchen einen Weg dorthin." % names[&"holzfaeller"].name,
			func() -> bool: return _has(&"holzfaeller")),
		Step.new("Straße", "Vor jedem Gebäude steht eine Flagge. Wähle „Straße“ (R), klicke die Flagge am Bauplatz an und dann die Flagge vor dem Hauptquartier. Der Weg dazwischen wird von selbst gesucht.\n\nMit gedrückter Umschalttaste entstehen unterwegs gleich Flaggen.",
			func() -> bool: return _is_reached(&"holzfaeller"), controls["road"]),
		Step.new("Flaggen", "Auf jedem Abschnitt zwischen zwei Flaggen trägt ein Siedler die Waren. Mehr Abschnitte bedeuten mehr Träger und damit mehr Durchsatz.\n\nSetze mit „Flagge“ (F) Flaggen auf deine Straße, bis sie aus mindestens drei Abschnitten besteht.",
			func() -> bool: return _own_segments() >= 3, controls["flag"]),
		Step.new("Bauarbeiten", "Träger bringen nun Bretter und Steine, ein Bauarbeiter richtet das Haus auf. Du steuerst niemanden selbst, du planst nur.\n\nOben kannst du das Tempo erhöhen (Tasten 1 bis 3). Warte, bis der Holzfäller arbeitet.",
			func() -> bool: return _has(&"holzfaeller", Building.Phase.DONE), controls["fast"]),
		Step.new("Bretter und Nachschub", "Baue ein %s (unter „Mittel“) und einen %s und schließe beide an. Das eine macht Bretter aus Stämmen, der andere pflanzt nach, was gefällt wird." % [names[&"saegewerk"].name, names[&"foerster"].name],
			func() -> bool: return _is_reached(&"saegewerk") and _is_reached(&"foerster")),
		Step.new("Steine", "Der %s baut graue Felsen ab. Baue ihn in ihre Nähe und schließe ihn an." % names[&"steinmetz"].name,
			func() -> bool: return _is_reached(&"steinmetz")),
		Step.new("Wirtschaft", "Öffne das Fenster „Wirtschaft“ (T). Dort legst du fest, welche Waren zuerst getragen werden, wohin knappe Güter gehen und welche Werkzeuge entstehen.\n\nFürs Erste genügen die Vorgaben.",
			func() -> bool: return controls["economy_panel"].visible, controls["economy"]),
		Step.new("Land gewinnen", "Dein Gebiet endet an den Grenzsteinen. Ein Militärgebäude schiebt die Grenze hinaus, sobald Soldaten darin wohnen.\n\nBaue einen Posten nahe der Grenze, am besten in Richtung der Berge, und schließe ihn an.",
			_holds_post),
		Step.new("Berge untersuchen", "Berge bergen Kohle, Eisen, Gold oder Granit. Lege eine Straße mit einer Flagge an den Hang, wähle „Geologe“ (G) und klicke die Flagge an. Er stellt Schilder auf, die seine Funde zeigen.\n\nReicht dein Land noch nicht bis zum Berg, baue einen weiteren Posten.",
			func() -> bool: return _view.sim.economy.geology.signs.values().any(func(sign: Geology.Sign) -> bool: return sign.player == GameView.PLAYER), controls["geologist"]),
		Step.new("Essen", "Bergleute arbeiten nur mit Verpflegung. Schließe einen %s am Wasser oder einen %s im Wald an." % [names[&"fischer"].name, names[&"jaeger"].name],
			func() -> bool: return _is_reached(&"fischer") or _is_reached(&"jaeger")),
		Step.new("Bergwerk", "Baue unter „Berg“ ein Bergwerk dort, wo der Geologe etwas gefunden hat, und schließe es an.",
			_has_mine),
	]


func _has_looked_around() -> bool:
	var rig: CameraRig = _view.camera_rig
	return rig.target.distance_to(_start_target) > CAMERA_MOVE or not Vector2(rig.yaw, rig.distance).is_equal_approx(_start_view)


func _own() -> Array[Building]:
	var result: Array[Building] = []
	for building: Building in _houses.all.values():
		if building.player == GameView.PLAYER:
			result.append(building)
	return result


func _has(type: StringName, phase: int = Building.Phase.LEVELING) -> bool:
	return _own().any(func(building: Building) -> bool: return building.type == type and building.phase >= phase)


## Führt von einem solchen Gebäude eine Straße zum Hauptquartier?
func _is_reached(type: StringName) -> bool:
	var home: Building = _houses.main_storage(GameView.PLAYER)
	if home == null:
		return false
	return _own().any(func(building: Building) -> bool:
		return building.type == type and _view.sim.transport.network.ticks_between(_houses.flag_of(building), _houses.flag_of(home)) >= 0)


func _own_segments() -> int:
	return _view.sim.transport.network.segments.values().filter(func(segment: RoadSegment) -> bool: return segment.player == GameView.PLAYER).size()


func _holds_post() -> bool:
	return _own().any(func(building: Building) -> bool: return building.holds_land and _houses.def_of(building).military != null)


func _has_mine() -> bool:
	return _own().any(func(building: Building) -> bool:
		return _houses.def_of(building).size == BuildRules.BuildClass.MINE and _is_reached(building.type))


func _process(delta: float) -> void:
	_time += delta
	if _hint != null:
		_hint.self_modulate = Color.WHITE.lerp(Color(1.9, 1.6, 0.8), 0.5 + 0.5 * sin(_time * 5.0))
	_since_check += delta
	if _since_check < CHECK_SECONDS or current >= steps.size():
		return
	_since_check = 0.0
	if steps[current].is_done.call():
		_advance()


func _advance() -> void:
	current += 1
	_skip_done()
	_show_step()
	step_done.emit()


func _skip_done() -> void:
	while current < steps.size() and steps[current].is_done.call():
		current += 1


func _show_step() -> void:
	var is_over: bool = current >= steps.size()
	_skip.visible = not is_over
	_set_hint(null if is_over else steps[current].hint)
	_count.text = "Einführung" if is_over else "Einführung, Schritt %d von %d" % [current + 1, steps.size()]
	_title.text = "Geschafft!" if is_over else steps[current].title
	_text.text = "Der Anfang steht. Aus Eisenerz und Kohle macht die %s Eisen; daraus entstehen Werkzeuge, Schwerter und Schilde. Zusammen mit einem Getränk wird aus einem Siedler ein Soldat.\n\nKlicke auf ein Gebäude, um zu sehen, was ihm fehlt. Du kannst hier weiterspielen oder im Hauptmenü eine Partie gegen andere Reiche beginnen." % _view.people().buildings[&"eisenschmelze"].name \
		if is_over else steps[current].text
	reset_size()


func _set_hint(control: Control) -> void:
	if _hint != null:
		_hint.self_modulate = Color.WHITE
	_hint = control
