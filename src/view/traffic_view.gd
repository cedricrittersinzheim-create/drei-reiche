class_name TrafficView
extends Node3D
## Zeichnet Träger, Lasttiere und Waren in jedem Bild neu. Zwischen zwei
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


var _transport: Transport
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
	_transport = sim.transport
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
	for key: String in _layers:
		_write(_layers[key])


## Wie viele Objekte einer Art gerade gezeichnet werden; für Tests.
func drawn(key: String) -> int:
	return _layers[key].multi.visible_instance_count if _layers.has(key) else 0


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
	var place: Vector3 = _space.node_position(from)
	var yaw: float = 0.6
	var tilt: float = 0.0
	if carrier.heading != 0:
		var to: int = path[carrier.index + carrier.heading]
		var ticks: int = segment.edge_ticks(carrier.index, carrier.heading)
		var t: float = minf((carrier.progress + fraction) / ticks, 1.0)
		place = _space.edge_point(from, to, t)
		var along: Vector3 = _space.node_position(to) - _space.node_position(from)
		along.y = 0.0
		along = along.normalized()
		yaw = atan2(along.x, along.z)
		place += Vector3(-along.z, 0.0, along.x) * LANE
		var stride: float = sin(t * MapSpace.EDGE / STEP_LENGTH * PI)
		place.y += absf(stride) * 0.045
		tilt = stride * 0.07
	elif carrier.kind == Carrier.Kind.PACK_ANIMAL:
		place += Vector3(0.42, 0.0, 0.0)
	var pose: Transform3D = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, tilt), place)
	var is_animal: bool = carrier.kind == Carrier.Kind.PACK_ANIMAL
	_draw("donkey" if is_animal else "carrier", pose, _visuals.player_colors[segment.player])
	if carrier.load != 0:
		var hold: Vector3 = Vector3(0.0, 0.60, -0.02) if is_animal else Vector3(0.0, 0.43, 0.22)
		_draw(_ware_keys[_transport.wares[carrier.load].type], pose * Transform3D(Basis.IDENTITY, hold), Color.WHITE)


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
