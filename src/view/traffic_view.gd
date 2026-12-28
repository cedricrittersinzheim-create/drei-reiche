class_name TrafficView
extends Node3D
## Zeichnet Siedler, Lasttiere und Waren in jedem Bild neu. Zwischen zwei
## Takten wird die Bewegung weich fortgeführt.

## Der Platz je Objektart wächst in Stufen, weil jede Änderung neu anlegt.
const GROWTH: int = 64
const WARE_RADIUS: float = 0.50
## Entgegenkommende weichen nach rechts aus.
const LANE: float = 0.17
const STEP_LENGTH: float = 0.55


class Layer:
	extends RefCounted
	var multi: MultiMesh
	var poses: Array[Transform3D] = []
	var colors: PackedColorArray = PackedColorArray()


## Abstand der Kämpfenden von der Mitte.
const DUEL_REACH: float = 0.30

var _sim: GameSim
var _transport: Transport
var _economy: Economy
var _vision: Vision
var _player: int
var _space: MapSpace
var _textures: MapTextures
var _library: AssetLibrary
var _visuals: VisualConfig
var _material: ShaderMaterial
var _layers: Dictionary[String, Layer] = {}
var _ware_keys: PackedStringArray = PackedStringArray()


func setup(sim: GameSim, player: int, space: MapSpace, textures: MapTextures, library: AssetLibrary,
		visuals: VisualConfig, material: ShaderMaterial) -> void:
	_sim = sim
	_transport = sim.transport
	_economy = sim.economy
	_vision = sim.vision[player]
	_player = player
	_space = space
	_textures = textures
	_library = library
	_visuals = visuals
	_material = material
	for def: GameData.WareDef in sim.data.wares:
		_ware_keys.append("ware_%s" % def.id)


## fraction: Anteil des laufenden Takts, 0 bis 1.
func refresh(fraction: float) -> void:
	for key: String in _layers:
		_layers[key].poses.clear()
		_layers[key].colors.clear()
	var network: RoadNetwork = _transport.network
	for flag: RoadFlag in network.flags.values():
		if (not flag.wares.is_empty() or flag.depot != RoadFlag.Depot.NONE) and _is_visible(flag.node):
			_draw_flag(flag)
	for segment: RoadSegment in network.segments.values():
		for id: int in segment.carriers:
			var carrier: Carrier = _transport.carriers[id]
			if _is_visible(segment.path[carrier.index]):
				_draw_carrier(segment, carrier, fraction)
	for settler: Settler in _economy.settlers.values():
		if _is_visible(settler.node()):
			_draw_settler(settler, fraction)
	for animal: Wildlife.Animal in _economy.wildlife.animals.values():
		if _is_visible(animal.node):
			_draw_animal(animal, fraction)
	for building: Building in _transport.houses.all.values():
		if building.phase == Building.Phase.CONSTRUCTION and _is_visible(building.node):
			_draw_material(building)
	for key: String in _layers:
		_write(_layers[key])


## Wie viele Objekte einer Art gerade gezeichnet werden, gleich in welchem Stil; für Tests.
func drawn(key: String) -> int:
	var total: int = 0
	for name_with_style: String in _layers:
		if name_with_style.split("@")[0] == key:
			total += _layers[name_with_style].multi.visible_instance_count
	return total


func _is_visible(node: int) -> bool:
	return _textures.is_revealing_all() or _vision.state_of(node) == Vision.State.VISIBLE


func _draw_flag(flag: RoadFlag) -> void:
	var center: Vector3 = _space.node_position(flag.node)
	for i: int in flag.wares.size():
		var angle: float = TAU * i / 8.0 + 0.4
		var place: Vector3 = center + Vector3(cos(angle), 0.0, sin(angle)) * WARE_RADIUS
		place.y = _space.height_at(place.x, place.z)
		var ware: Ware = _transport.wares[flag.wares[i]]
		_draw(_ware_keys[ware.type], Transform3D(Basis(Vector3.UP, -angle + PI * 0.5), place), Color.WHITE)
	if flag.depot != RoadFlag.Depot.NONE:
		var place: Vector3 = center + Vector3(-0.35, 0.0, -0.95)
		place.y = _space.height_at(place.x, place.z)
		_draw("source" if flag.depot == RoadFlag.Depot.SOURCE else "sink", Transform3D(Basis.IDENTITY, place), Color.WHITE)


func _draw_carrier(segment: RoadSegment, carrier: Carrier, fraction: float) -> void:
	var path: PackedInt32Array = segment.path
	var from: int = path[carrier.index]
	var to: int = from
	var ticks: int = 1
	if carrier.door != 0:
		# Mit der Ware ins Haus an der Flagge und wieder heraus.
		to = _space.grid.neighbor(from, HexGrid.Dir.NW)
		if carrier.door < 0:
			from = to
			to = path[carrier.index]
		ticks = _transport.rules.step_ticks(from, to)
	elif carrier.heading != 0:
		to = path[carrier.index + carrier.heading]
		ticks = segment.edge_ticks(carrier.index, carrier.heading)
	if to != from:
		_finish_carrier(segment, carrier, _walk_pose(from, to, minf((carrier.progress + fraction) / ticks, 1.0)))
		return
	var place: Vector3 = _space.node_position(from)
	if carrier.kind == Carrier.Kind.PACK_ANIMAL:
		place += Vector3(0.42, 0.0, 0.0)
	_finish_carrier(segment, carrier, Transform3D(Basis(Vector3.UP, 0.6), place))


## Lage einer gehenden Figur, t = Anteil der Kante.
func _walk_pose(from: int, to: int, t: float) -> Transform3D:
	var along: Vector3 = _space.node_position(to) - _space.node_position(from)
	along.y = 0.0
	along = along.normalized()
	var stride: float = sin(t * MapSpace.EDGE / STEP_LENGTH * PI)
	var place: Vector3 = _space.edge_point(from, to, t) + Vector3(-along.z, 0.0, along.x) * LANE
	place.y += absf(stride) * 0.045
	return Transform3D(Basis(Vector3.UP, atan2(along.x, along.z)) * Basis(Vector3.BACK, stride * 0.07), place)


func _finish_carrier(segment: RoadSegment, carrier: Carrier, pose: Transform3D) -> void:
	var is_animal: bool = carrier.kind == Carrier.Kind.PACK_ANIMAL
	_draw("donkey" if is_animal else AssetLibrary.styled("carrier", _transport.houses.peoples[segment.player]), pose, _visuals.player_colors[segment.player])
	if carrier.load != 0:
		var hold: Vector3 = Vector3(0.0, 0.60, -0.02) if is_animal else Vector3(0.0, 0.43, 0.22)
		_draw(_ware_keys[_transport.wares[carrier.load].type], pose * Transform3D(Basis.IDENTITY, hold), Color.WHITE)


func _draw_settler(settler: Settler, fraction: float) -> void:
	var from: int = settler.node()
	var pose: Transform3D
	if settler.job == Settler.Job.SOLDIER and not settler.is_walking():
		if settler.task in [Settler.Task.SIEGE, Settler.Task.DEFEND]:
			_draw_duelist(settler, fraction)
			return
		if _transport.map.object_kind[from] == WorldMap.Obj.BUILDING:
			return # Steht noch hinter der Tür.
	if settler.is_walking():
		var to: int = settler.trail[settler.at + 1]
		pose = _walk_pose(from, to, minf((settler.progress + fraction) / _transport.rules.step_ticks(from, to), 1.0))
	elif settler.task == Settler.Task.INSIDE:
		var house: Building = _transport.houses.all[settler.house]
		if house.phase != Building.Phase.CONSTRUCTION:
			return
		# Der Bauarbeiter steht vor dem Rohbau und schwingt den Hammer.
		var front: Vector3 = _space.node_position(from) + Vector3(-0.45, 0.0, 1.15)
		front.y = _space.height_at(front.x, front.z)
		pose = _busy_pose(front, PI * 0.9, settler.timer - fraction if settler.timer > 0 else 0.0)
	else:
		var place: Vector3 = _space.node_position(from)
		var yaw: float = 0.6
		if settler.task == Settler.Task.WORK and settler.spot != from:
			var toward: Vector3 = _space.node_position(settler.spot) - place
			yaw = atan2(toward.x, toward.z)
			place += Vector3(toward.x, 0.0, toward.z) * 0.6
			place.y = _space.height_at(place.x, place.z)
		pose = _busy_pose(place, yaw, settler.timer - fraction if settler.task == Settler.Task.WORK else 0.0)
	_draw(_settler_key(settler), pose, _visuals.player_colors[settler.player])
	if settler.load != Settler.NOTHING:
		_draw(_ware_keys[settler.load], pose * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.43, 0.22)), Color.WHITE)


## Angreifer und Verteidiger stehen sich am Tor gegenüber; über ihnen ihre Gesundheit.
func _draw_duelist(soldier: Settler, fraction: float) -> void:
	var gate: Vector3 = _space.node_position(soldier.node())
	var away: Vector3 = gate - _space.node_position(_space.grid.neighbor(soldier.node(), HexGrid.Dir.NW))
	away.y = 0.0
	away = away.normalized()
	var side: float = 1.0 if soldier.task == Settler.Task.SIEGE else -1.0
	var place: Vector3 = gate + away * side * DUEL_REACH + Vector3(-away.z, 0.0, away.x) * 0.45
	place.y = _space.height_at(place.x, place.z)
	var toward: Vector3 = away * -side
	var time: float = _sim.tick + fraction + (0.0 if side > 0.0 else 7.0)
	_draw(_settler_key(soldier), _busy_pose(place, atan2(toward.x, toward.z), time), _visuals.player_colors[soldier.player])
	for i: int in soldier.health:
		var offset: Vector3 = Vector3((i - (soldier.health - 1) * 0.5) * 0.13, 1.05 if side > 0.0 else 1.25, 0.0)
		_draw("pip", Transform3D(Basis.IDENTITY, place + offset), _visuals.player_colors[soldier.player])


func _draw_animal(animal: Wildlife.Animal, fraction: float) -> void:
	if animal.next != animal.node:
		var t: float = (animal.progress + fraction) / _transport.rules.step_ticks(animal.node, animal.next)
		_draw("deer", _walk_pose(animal.node, animal.next, minf(t, 1.0)), Color.WHITE)
		return
	# Beim Grasen neigt es sich leicht.
	var pose: Transform3D = Transform3D(Basis(Vector3.UP, animal.id * 2.4), _space.node_position(animal.node))
	_draw("deer", pose * Transform3D(Basis(Vector3.RIGHT, 0.12), Vector3.ZERO), Color.WHITE)


static func _busy_pose(place: Vector3, yaw: float, time: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, maxf(sin(time * 0.5), 0.0) * 0.38), place)


func _settler_key(settler: Settler) -> String:
	if settler.job == Settler.Job.PACK_ANIMAL:
		return "donkey"
	return AssetLibrary.styled(_figure(settler), _transport.houses.peoples[settler.player])


func _figure(settler: Settler) -> String:
	match settler.job:
		Settler.Job.LEVELER:
			return "person_level"
		Settler.Job.BUILDER:
			return "person_build"
		Settler.Job.GEOLOGIST:
			return "person_geologist"
		Settler.Job.SOLDIER:
			return "person_soldier_%d" % settler.rank
		Settler.Job.WORKER:
			if settler.house != 0:
				return "person_%s" % _transport.houses.def_of(_transport.houses.all[settler.house]).work.action
	return "carrier"


## Angelieferte Waren liegen sichtbar neben dem Rohbau.
func _draw_material(building: Building) -> void:
	var count: int = 0
	for type: int in building.stock.size():
		for i: int in building.stock[type]:
			var place: Vector3 = _space.node_position(building.node) + Vector3(0.75 + 0.42 * (count % 2), 0.0, 1.0 + 0.3 * (count / 2 % 2))
			place.y = _space.height_at(place.x, place.z) + 0.12 * (count / 4)
			_draw(_ware_keys[type], Transform3D(Basis.IDENTITY, place), Color.WHITE)
			count += 1


func _draw(key: String, pose: Transform3D, color: Color) -> void:
	if not _layers.has(key):
		_layers[key] = _create_layer(key)
	_layers[key].poses.append(pose)
	_layers[key].colors.append(Color(color, 0.5))


static func _write(layer: Layer) -> void:
	var count: int = layer.poses.size()
	if count > layer.multi.instance_count:
		layer.multi.instance_count = ceili(float(count) / GROWTH) * GROWTH
		# Der Browser-Renderer setzt COLOR sonst auf Schwarz.
		for i: int in layer.multi.instance_count:
			layer.multi.set_instance_color(i, Color.WHITE)
	for i: int in count:
		layer.multi.set_instance_transform(i, layer.poses[i])
		layer.multi.set_instance_custom_data(i, layer.colors[i])
	layer.multi.visible_instance_count = count


func _create_layer(key: String) -> Layer:
	var layer: Layer = Layer.new()
	layer.multi = MultiMesh.new()
	layer.multi.transform_format = MultiMesh.TRANSFORM_3D
	layer.multi.use_custom_data = true
	layer.multi.use_colors = true
	layer.multi.mesh = _library.mesh(key)
	var extent: Vector2 = _space.size()
	layer.multi.custom_aabb = AABB(Vector3.ZERO, Vector3(extent.x, 24.0, extent.y))
	var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
	instance.multimesh = layer.multi
	instance.material_override = _material
	add_child(instance)
	return layer
