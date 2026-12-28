class_name MapTextures
extends RefCounted
## Hält Nebel und Höhen als Texturen bereit und versorgt alle Kartenmaterialien.
## Der Nebel gleitet weich zum Zielwert.

const FOG_VALUE: PackedInt32Array = [0, 128, 255]
const FADE_PER_SECOND: float = 260.0

var fog_texture: ImageTexture
var height_texture: ImageTexture
## Je Knoten: 1, 2, 4 = Straße nach O, SO, SW; 8 = Knoten liegt an einer Straße.
var road_texture: ImageTexture

var _map: WorldMap
var _vision: Vision
var _current: PackedFloat32Array
var _bytes: PackedByteArray
var _fading: Dictionary[int, bool] = {}
var _reveal_all: bool = false

static var _noise_soft: Texture2D
static var _noise_fine: Texture2D


func _init(map: WorldMap, vision: Vision) -> void:
	_map = map
	_vision = vision
	var count: int = map.grid.count
	_current = PackedFloat32Array()
	_current.resize(count)
	_bytes = PackedByteArray()
	_bytes.resize(count)
	for node: int in count:
		_bytes[node] = _target(node)
		_current[node] = _bytes[node]
	fog_texture = ImageTexture.create_from_image(_image(_bytes))
	height_texture = ImageTexture.create_from_image(_image(map.heights))
	var no_roads: PackedByteArray = PackedByteArray()
	no_roads.resize(count)
	road_texture = ImageTexture.create_from_image(_image(no_roads))
	if _noise_soft == null:
		_noise_soft = _make_noise(0.012, 5, 11)
		_noise_fine = _make_noise(0.035, 4, 29)


func bind(material: ShaderMaterial) -> void:
	material.set_shader_parameter("fog_map", fog_texture)
	material.set_shader_parameter("noise_soft", _noise_soft)
	material.set_shader_parameter("noise_fine", _noise_fine)


func refresh_heights() -> void:
	height_texture.update(_image(_map.heights))


## Außer Sicht erscheint das Straßennetz so, wie der Spieler es zuletzt sah.
func refresh_roads(network: RoadNetwork) -> void:
	var bits: PackedByteArray = PackedByteArray()
	bits.resize(_map.grid.count)
	for segment: RoadSegment in network.segments.values():
		for i: int in segment.path.size():
			var node: int = segment.path[i]
			bits[node] |= 8
			for dir: int in 3:
				var near: int = _map.grid.neighbor(node, dir)
				if (i > 0 and near == segment.path[i - 1]) or (i < segment.path.size() - 1 and near == segment.path[i + 1]):
					bits[node] |= 1 << dir
	if not _reveal_all:
		for node: int in bits.size():
			if not _vision.sees(node):
				bits[node] = _vision.known_road[node]
	road_texture.update(_image(bits))


func has_road(nodes: Array[int]) -> bool:
	for node: int in nodes:
		if _vision.known_road[node] != 0 or _map.object_kind[node] in [WorldMap.Obj.ROAD, WorldMap.Obj.FLAG]:
			return true
	return false


func fog_changed(nodes: Array[int]) -> void:
	for node: int in nodes:
		_fading[node] = true


func set_reveal_all(enabled: bool) -> void:
	_reveal_all = enabled
	for node: int in _map.grid.count:
		_fading[node] = true


func is_revealing_all() -> bool:
	return _reveal_all


func animate(delta: float) -> void:
	if _fading.is_empty():
		return
	for node: int in _fading.keys():
		var target: float = _target(node)
		_current[node] = move_toward(_current[node], target, FADE_PER_SECOND * delta)
		_bytes[node] = int(_current[node])
		if _current[node] == target:
			_fading.erase(node)
	fog_texture.update(_image(_bytes))


func _target(node: int) -> int:
	return 255 if _reveal_all else FOG_VALUE[_vision.state_of(node)]


func _image(bytes: PackedByteArray) -> Image:
	return Image.create_from_data(_map.grid.width, _map.grid.height, false, Image.FORMAT_R8, bytes)


static func _make_noise(frequency: float, octaves: int, seed_value: int) -> Texture2D:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = frequency
	noise.fractal_octaves = octaves
	var image: Image = noise.get_seamless_image(512, 512)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
