class_name ObjectView
extends Node3D
## Zeichnet Bäume, Felsen, Flaggen, Baustellen, Grenzsteine und Zierpflanzen
## als MultiMesh je Kachel. Unentdeckte Knoten werden nicht gezeichnet.

const CHUNK: int = 16
const TREE_LOD_DISTANCE: float = 62.0
const DETAIL_DISTANCE: float = 58.0
const STAGE_SCALE: PackedFloat32Array = [0.28, 0.52, 0.76, 1.0]
## Drehung, mit der ein Gebäude seine Tür zur Flagge im Südosten richtet.
const DOOR_YAW: float = 0.5236


class Batch:
	extends RefCounted
	var transforms: Array[Transform3D] = []
	var custom: PackedColorArray = PackedColorArray()


var material: ShaderMaterial = ShaderMaterial.new()

var _sim: GameSim
var _map: WorldMap
var _space: MapSpace
var _grid: HexGrid
var _library: AssetLibrary
var _visuals: VisualConfig
var _textures: MapTextures
var _player: int
var _columns: int
var _chunks: Array[Node3D] = []
var _dirty: Dictionary[int, bool] = {}
## Was der Spieler je Knoten sieht, als Zahl; ändert sie sich, wird neu gezeichnet.
var _looks: PackedInt32Array


func setup(sim: GameSim, player: int, space: MapSpace, textures: MapTextures, library: AssetLibrary, visuals: VisualConfig) -> void:
	_sim = sim
	_map = sim.map
	_space = space
	_grid = space.grid
	_library = library
	_visuals = visuals
	_textures = textures
	_player = player
	material.shader = preload("res://shaders/object.gdshader")
	textures.bind(material)
	_looks = PackedInt32Array()
	_looks.resize(_grid.count)
	for node: int in _grid.count:
		_looks[node] = _look(node)
	_columns = ceili(float(_grid.width) / CHUNK)
	for chunk: int in _columns * ceili(float(_grid.height) / CHUNK):
		var parent: Node3D = Node3D.new()
		add_child(parent)
		_chunks.append(parent)
		_rebuild(chunk)


func objects_changed(nodes: Array[int]) -> void:
	for node: int in nodes:
		_dirty[_chunk_of(node)] = true


## Besitz wirkt auf die Grenzsteine der Nachbarn.
func owner_changed(nodes: Array[int]) -> void:
	for node: int in nodes:
		for near: int in _grid.nodes_in_radius(node, 1):
			_dirty[_chunk_of(near)] = true


func fog_changed(nodes: Array[int]) -> void:
	for node: int in nodes:
		var look: int = _look(node)
		if _looks[node] != look:
			_looks[node] = look
			_dirty[_chunk_of(node)] = true


func apply_changes() -> void:
	for chunk: int in _dirty:
		_rebuild(chunk)
	_dirty.clear()


func _is_known(node: int) -> bool:
	return _textures.is_revealing_all() or _sim.vision[_player].state_of(node) != Vision.State.UNKNOWN


func _is_live(node: int) -> bool:
	return _textures.is_revealing_all() or _sim.vision[_player].sees(node)


## Außer Sicht gelten der letzte bekannte Besitzer und das letzte bekannte Bauwerk.
func _owner_of(node: int) -> int:
	return _map.owner[node] if _is_live(node) else _sim.vision[_player].known_owner[node]


func _kind_of(node: int) -> int:
	if _is_live(node):
		return _map.object_kind[node]
	var known: int = _sim.vision[_player].known_kind[node]
	if known != WorldMap.Obj.NONE:
		return known
	return _map.object_kind[node] if _map.object_kind[node] < WorldMap.Obj.FLAG else WorldMap.Obj.NONE


func _building_look(node: int) -> int:
	return _sim.look_of(node) if _is_live(node) else _sim.vision[_player].known_look[node]


func _look(node: int) -> int:
	if not _is_known(node):
		return -1
	return _kind_of(node) | _owner_of(node) << 4 | _building_look(node) << 12


func _chunk_of(node: int) -> int:
	return node / _grid.width / CHUNK * _columns + node % _grid.width / CHUNK


func _rebuild(chunk: int) -> void:
	for child: Node in _chunks[chunk].get_children():
		child.free()
	var x0: int = chunk % _columns * CHUNK
	var y0: int = chunk / _columns * CHUNK
	var batches: Dictionary[String, Batch] = {}
	for y: int in range(y0, mini(y0 + CHUNK, _grid.height)):
		for x: int in range(x0, mini(x0 + CHUNK, _grid.width)):
			var node: int = y * _grid.width + x
			if _is_known(node):
				_collect(node, batches)
	var origin: Vector3 = Vector3((x0 + CHUNK * 0.5) * MapSpace.EDGE, 3.0, (y0 + CHUNK * 0.5) * MapSpace.ROW)
	for key: String in batches:
		var batch: Batch = batches[key]
		if key.begins_with("tree_"):
			_add_instances(chunk, key, batch, origin, 0.0, TREE_LOD_DISTANCE)
			_add_instances(chunk, key + "_far", batch, origin, TREE_LOD_DISTANCE, 0.0)
		elif key in ["grass", "flowers", "reed"]:
			var instance: MultiMeshInstance3D = _add_instances(chunk, key, batch, origin, 0.0, DETAIL_DISTANCE)
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			_add_instances(chunk, key, batch, origin, 0.0, 0.0)


func _add_instances(chunk: int, key: String, batch: Batch, origin: Vector3, from: float, to: float) -> MultiMeshInstance3D:
	var multi: MultiMesh = MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = true
	# Der Browser-Renderer setzt COLOR sonst auf Schwarz.
	multi.use_colors = true
	multi.mesh = _library.mesh(key)
	multi.instance_count = batch.transforms.size()
	for i: int in batch.transforms.size():
		multi.set_instance_transform(i, batch.transforms[i].translated(-origin))
		multi.set_instance_custom_data(i, batch.custom[i])
		multi.set_instance_color(i, Color.WHITE)
	var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
	instance.multimesh = multi
	instance.material_override = material
	instance.position = origin
	instance.visibility_range_begin = from
	instance.visibility_range_end = to
	_chunks[chunk].add_child(instance)
	return instance


func _collect(node: int, batches: Dictionary[String, Batch]) -> void:
	var random: int = SimRng.hash3(node, 17, _sim.map_seed)
	var place: Vector3 = _space.node_position(node)
	var spin: float = random % 628 / 100.0
	var jitter: Vector3 = Vector3(random % 100 / 100.0 - 0.5, 0.0, random / 100 % 100 / 100.0 - 0.5) * 0.55
	var tone: float = random / 7 % 100 / 100.0
	var owner_color: Color = Color.WHITE
	var owner: int = _owner_of(node)
	if owner != WorldMap.NO_OWNER:
		owner_color = _visuals.player_colors[owner]
	var kind: int = _kind_of(node)
	match kind:
		WorldMap.Obj.TREE:
			var size: float = STAGE_SCALE[_map.tree_stage(node)] * (0.88 + tone * 0.3)
			_add(batches, "tree_%d" % _map.tree_species(node), _on_ground(place + jitter), spin, size, Color.WHITE, tone)
		WorldMap.Obj.ROCK:
			var variant: int = _map.object_data[node] >> 4
			var size: float = 0.62 + 0.09 * _map.rock_amount(node)
			_add(batches, "rock_%d" % variant, place, spin, size, Color.WHITE, tone)
		WorldMap.Obj.FLAG:
			_add(batches, "flag", place, 0.35, 1.0, owner_color, 0.5)
		WorldMap.Obj.BUILDING:
			var look: int = _building_look(node)
			var def: GameData.BuildingDef = _sim.data.buildings.values()[look & 63]
			var building: Building = _sim.buildings[_map.object_ref[node]] if _is_live(node) else null
			if look < 128:
				_add(batches, AssetLibrary.house_key(def, _style_of(owner)), place, DOOR_YAW, 1.0, owner_color, 0.5)
				if look >= 64 and def.military != null:
					_add(batches, "banner_%s" % def.id, place, DOOR_YAW, 1.0, owner_color, 0.5)
			elif building == null or building.steps_done == 0:
				_add(batches, "site_%d" % def.size, place, DOOR_YAW, 1.0, owner_color, 0.5)
			else:
				var stage: int = 1 + building.steps_done * 3 / _sim.transport.houses.total_steps(building)
				_add(batches, AssetLibrary.styled("frame_%d_%d" % [def.size, mini(stage, 3)], _style_of(owner)), place, DOOR_YAW, 1.0, owner_color, 0.5)
		WorldMap.Obj.FIELD:
			_add(batches, "field_%d" % _building_look(node), place, 0.0, 1.0, Color.WHITE, tone)
		WorldMap.Obj.NONE:
			_collect_decoration(node, random, batches)
	var sign: Geology.Sign = _sim.economy.geology.signs.get(node)
	if sign != null and sign.player == _player:
		_add(batches, "sign_%d_%d" % [sign.kind, sign.level], _on_ground(place + Vector3(-0.35, 0.0, 0.35)), 0.3, 1.0, Color.WHITE, 0.5)
	if owner != WorldMap.NO_OWNER and kind != WorldMap.Obj.FLAG and _is_border(node, owner):
		if _map.heights[node] >= _sim.data.sea_level:
			_add(batches, "border", _on_ground(place + Vector3(0.35, 0.0, 0.3)), 0.0, 1.0, owner_color, 0.5)


## Volk, in dessen Stil der Besitzer baut.
func _style_of(owner: int) -> StringName:
	return _sim.transport.houses.peoples[owner] if owner != WorldMap.NO_OWNER else &""


func _is_border(node: int, owner: int) -> bool:
	for dir: int in HexGrid.DIR_COUNT:
		var near: int = _grid.neighbor(node, dir)
		if near != HexGrid.NONE and _owner_of(near) != owner:
			return true
	return false


## Reine Zierde ohne Einfluss auf die Simulation.
func _collect_decoration(node: int, random: int, batches: Dictionary[String, Batch]) -> void:
	if _grid.is_edge(node) or _map.heights[node] < _sim.data.sea_level:
		return
	var kind: int = _map.terrain[node * 2]
	for i: int in 3:
		var roll: int = SimRng.hash3(random, i, 5)
		var key: String = ""
		if kind == WorldMap.Terrain.MEADOW and roll % 100 < 55:
			key = "flowers" if roll / 100 % 100 < 14 else "grass"
		elif kind == WorldMap.Terrain.FOREST and roll % 100 < 30:
			key = "grass"
		elif kind == WorldMap.Terrain.SWAMP and roll % 100 < 60:
			key = "reed"
		if key.is_empty():
			continue
		var angle: float = roll / 1000 % 628 / 100.0
		var place: Vector3 = _space.node_position(node) + Vector3(cos(angle), 0.0, sin(angle)) * (0.3 + roll / 50 % 70 / 100.0)
		_add(batches, key, _on_ground(place), angle, 0.8 + roll % 50 / 100.0, Color.WHITE, roll / 3 % 100 / 100.0)


func _on_ground(place: Vector3) -> Vector3:
	return Vector3(place.x, _space.height_at(place.x, place.z), place.z)


func _add(batches: Dictionary[String, Batch], key: String, place: Vector3, yaw: float, size: float, color: Color, tone: float) -> void:
	if not batches.has(key):
		batches[key] = Batch.new()
	batches[key].transforms.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size), place))
	batches[key].custom.append(Color(color, tone))
