class_name BuildPreview
extends Node3D
## Durchscheinende Vorschau des gewählten Gebäudes samt Flagge und Standfläche.

const GOOD: Color = Color(0.45, 0.95, 0.42)
const BAD: Color = Color(0.98, 0.26, 0.18)

var _space: MapSpace
var _library: AssetLibrary
var _material: ShaderMaterial = ShaderMaterial.new()
var _house: MeshInstance3D
var _flag: MeshInstance3D
var _rings: Array[MeshInstance3D] = []


func setup(space: MapSpace, library: AssetLibrary) -> void:
	_space = space
	_library = library
	_material.shader = preload("res://shaders/ghost.gdshader")
	_house = _instance(null)
	_flag = _instance(library.mesh("flag"))
	_flag.rotation.y = 0.35
	var ring: TorusMesh = TorusMesh.new()
	ring.inner_radius = 0.78
	ring.outer_radius = 0.90
	ring.rings = 24
	ring.ring_segments = 5
	for i: int in 4:
		_rings.append(_instance(ring))
	hide_preview()


func _instance(mesh: Mesh) -> MeshInstance3D:
	var result: MeshInstance3D = MeshInstance3D.new()
	result.mesh = mesh
	result.material_override = _material
	result.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(result)
	return result


func hide_preview() -> void:
	visible = false


func show_flag(node: int, allowed: bool) -> void:
	_begin(allowed)
	_house.visible = false
	_flag.visible = true
	_flag.position = _space.node_position(node)
	_show_rings(PackedInt32Array([node]))


func show_building(node: int, size: int, footprint: PackedInt32Array, allowed: bool) -> void:
	_begin(allowed)
	_house.visible = true
	_house.mesh = _library.mesh("ghost_%d" % size)
	_house.position = _space.node_position(node)
	_house.rotation.y = ObjectView.DOOR_YAW
	var entrance: int = _space.grid.neighbor(node, HexGrid.Dir.SE)
	_flag.visible = entrance != HexGrid.NONE
	if _flag.visible:
		_flag.position = _space.node_position(entrance)
	var nodes: PackedInt32Array = PackedInt32Array([node])
	nodes.append_array(footprint)
	_show_rings(nodes)


## Markiert ein Abrissziel.
func show_marker(node: int, allowed: bool) -> void:
	_begin(not allowed)
	_house.visible = false
	_flag.visible = false
	_show_rings(PackedInt32Array([node]))


func _begin(allowed: bool) -> void:
	visible = true
	_material.set_shader_parameter("tint", GOOD if allowed else BAD)


func _show_rings(nodes: PackedInt32Array) -> void:
	for i: int in _rings.size():
		var used: bool = i < nodes.size() and nodes[i] != HexGrid.NONE
		_rings[i].visible = used
		if used:
			_rings[i].position = _space.node_position(nodes[i]) + Vector3(0.0, 0.08, 0.0)
