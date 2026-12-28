class_name TerrainView
extends Node3D
## Weich gerendertes Gelände in Kacheln. Jede Dreieckskante erhält einen
## Zwischenpunkt auf einer Hermite-Kurve, dadurch wirken Hügel rund, obwohl
## die Simulation nur Höhen je Knoten kennt.

const CHUNK: int = 16
## Zwischenpunkte je Knoten: 0 Knoten, 1 Mitte O, 2 Mitte SO, 3 Mitte SW.
const MID_DIRS: PackedInt32Array = [HexGrid.Dir.E, HexGrid.Dir.SE, HexGrid.Dir.SW]

var material: ShaderMaterial = ShaderMaterial.new()

var _map: WorldMap
var _space: MapSpace
var _grid: HexGrid
var _columns: int
var _chunks: Array[MeshInstance3D] = []
var _dirty: Dictionary[int, bool] = {}
var _directions: PackedVector3Array = PackedVector3Array()


func setup(space: MapSpace, textures: MapTextures, visuals: VisualConfig) -> void:
	_space = space
	_map = space.map
	_grid = space.grid
	material.shader = preload("res://shaders/terrain.gdshader")
	textures.bind(material)
	material.set_shader_parameter("sea_y", space.sea_y)
	material.set_shader_parameter("color_meadow", visuals.terrain_colors[WorldMap.Terrain.MEADOW])
	material.set_shader_parameter("color_forest", visuals.terrain_colors[WorldMap.Terrain.FOREST])
	material.set_shader_parameter("color_mountain", visuals.terrain_colors[WorldMap.Terrain.MOUNTAIN])
	material.set_shader_parameter("color_sand", visuals.terrain_colors[WorldMap.Terrain.SAND])
	material.set_shader_parameter("color_swamp", visuals.terrain_colors[WorldMap.Terrain.SWAMP])
	material.set_shader_parameter("color_snow", visuals.terrain_colors[WorldMap.Terrain.SNOW])
	for angle: int in [0, 60, 120]:
		_directions.append(Vector3(cos(deg_to_rad(angle)), 0.0, sin(deg_to_rad(angle))) * MapSpace.EDGE)
	_columns = ceili(float(_grid.width) / CHUNK)
	for chunk: int in _columns * ceili(float(_grid.height) / CHUNK):
		var instance: MeshInstance3D = MeshInstance3D.new()
		instance.material_override = material
		instance.mesh = _build(chunk)
		add_child(instance)
		_chunks.append(instance)


func set_grid_strength(value: float) -> void:
	material.set_shader_parameter("grid_strength", value)


func ground_changed(nodes: Array[int]) -> void:
	for node: int in nodes:
		# Normalen reichen einen Knoten, Kantenmitten einen weiteren.
		for near: int in _grid.nodes_in_radius(node, 2):
			_dirty[near / _grid.width / CHUNK * _columns + near % _grid.width / CHUNK] = true
	for chunk: int in _dirty:
		_chunks[chunk].mesh = _build(chunk)
	_dirty.clear()


func _slope(node: int, dir: int) -> float:
	var ahead: int = _grid.neighbor(node, dir)
	var behind: int = _grid.neighbor(node, dir + 3)
	var a: int = _map.heights[ahead if ahead != HexGrid.NONE else node]
	var b: int = _map.heights[behind if behind != HexGrid.NONE else node]
	return (a - b) * 0.5 * MapSpace.HEIGHT_STEP


func _normal(node: int) -> Vector3:
	var gradient: Vector3 = Vector3.ZERO
	for i: int in 3:
		gradient += _directions[i] * _slope(node, MID_DIRS[i])
	gradient *= 2.0 / (3.0 * MapSpace.EDGE * MapSpace.EDGE)
	return Vector3(-gradient.x, 1.0, -gradient.z).normalized()


func _weights(node: int) -> PackedFloat32Array:
	var result: PackedFloat32Array = PackedFloat32Array()
	result.resize(8)
	var around: PackedInt32Array = _grid.triangles_around(node)
	if around.is_empty():
		result[WorldMap.Terrain.WATER] = 1.0
	for triangle: int in around:
		result[_map.terrain[triangle]] += 1.0 / 6.0
	return result


func _build(chunk: int) -> ArrayMesh:
	var x0: int = chunk % _columns * CHUNK
	var y0: int = chunk / _columns * CHUNK
	var stride: int = CHUNK + 2
	var slots: int = stride * (CHUNK + 1)
	var nodes: PackedInt32Array = PackedInt32Array()
	for y: int in range(y0, y0 + CHUNK + 1):
		for x: int in range(x0 - 1, x0 + CHUNK + 1):
			nodes.append(_grid.index(clampi(x, 0, _grid.width - 1), mini(y, _grid.height - 1)))
	var positions: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var colors: PackedColorArray = PackedColorArray()
	var weights_low: PackedVector2Array = PackedVector2Array()
	var weights_high: PackedVector2Array = PackedVector2Array()
	positions.resize(slots * 4)
	normals.resize(slots * 4)
	colors.resize(slots * 4)
	weights_low.resize(slots * 4)
	weights_high.resize(slots * 4)
	for slot: int in slots:
		var node: int = nodes[slot]
		var here: Vector3 = _space.node_position(node)
		var normal: Vector3 = _normal(node)
		var weights: PackedFloat32Array = _weights(node)
		_put(slot * 4, here, normal, weights, positions, normals, colors, weights_low, weights_high)
		for i: int in 3:
			var near: int = _grid.neighbor(node, MID_DIRS[i])
			if near == HexGrid.NONE:
				_put(slot * 4 + 1 + i, here, normal, weights, positions, normals, colors, weights_low, weights_high)
				continue
			var middle: Vector3 = (here + _space.node_position(near)) * 0.5
			middle.y += (_slope(node, MID_DIRS[i]) - _slope(near, MID_DIRS[i])) / 8.0
			var mixed: PackedFloat32Array = _weights(near)
			for k: int in 8:
				mixed[k] = (mixed[k] + weights[k]) * 0.5
			_put(slot * 4 + 1 + i, middle, (normal + _normal(near)).normalized(), mixed, positions, normals, colors, weights_low, weights_high)

	var indices: PackedInt32Array = PackedInt32Array()
	for y: int in range(y0, mini(y0 + CHUNK, _grid.height - 1)):
		for x: int in range(x0, mini(x0 + CHUNK, _grid.width)):
			var n: int = ((y - y0) * stride + x - x0 + 1) * 4
			var se: int = n + (stride + (y & 1)) * 4
			var sw: int = se - 4
			var e: int = n + 4
			var has_se: bool = x + (y & 1) < _grid.width
			if has_se and x + (y & 1) > 0:
				_patch(indices, n, se, sw, n + 2, sw + 1, n + 3)
			if has_se and x + 1 < _grid.width:
				_patch(indices, n, e, se, n + 1, e + 3, n + 2)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	# UV statt CUSTOM0: Der Browser-Renderer liest dort nur einen Kanal.
	arrays[Mesh.ARRAY_TEX_UV] = weights_low
	arrays[Mesh.ARRAY_TEX_UV2] = weights_high
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Vier Teildreiecke im Uhrzeigersinn (von oben gesehen).
static func _patch(indices: PackedInt32Array, a: int, b: int, c: int, ab: int, bc: int, ca: int) -> void:
	indices.append_array([a, ab, ca, ab, b, bc, ca, bc, c, ab, bc, ca])


static func _put(at: int, place: Vector3, normal: Vector3, weights: PackedFloat32Array,
		positions: PackedVector3Array, normals: PackedVector3Array,
		colors: PackedColorArray, weights_low: PackedVector2Array, weights_high: PackedVector2Array) -> void:
	positions[at] = place
	normals[at] = normal
	colors[at] = Color(weights[0], weights[1], weights[2], weights[3])
	weights_low[at] = Vector2(weights[4], weights[5])
	weights_high[at] = Vector2(weights[6], weights[7])
