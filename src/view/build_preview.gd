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
var _road: MultiMeshInstance3D
var _rings: Array[MeshInstance3D] = []
## Bauplätze für Expeditionen, die das Bauraster nicht zeigt.
var _sites: MultiMeshInstance3D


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
	var plank: BoxMesh = BoxMesh.new()
	plank.size = Vector3(0.34, 0.07, 1.0)
	_road = MultiMeshInstance3D.new()
	_road.multimesh = MultiMesh.new()
	_road.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	# Der Browser-Renderer setzt COLOR sonst auf Schwarz.
	_road.multimesh.use_colors = true
	_road.multimesh.mesh = plank
	_road.material_override = _material
	_road.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_road)
	_sites = MultiMeshInstance3D.new()
	_sites.multimesh = MultiMesh.new()
	_sites.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_sites.multimesh.use_colors = true
	_sites.multimesh.mesh = ring
	var marked: ShaderMaterial = _material.duplicate()
	marked.set_shader_parameter("tint", GOOD)
	_sites.material_override = marked
	_sites.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sites.top_level = true
	add_child(_sites)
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


## Kennzeichnet mögliche Landeplätze; leer blendet sie aus.
func show_sites(nodes: PackedInt32Array) -> void:
	_sites.multimesh.instance_count = nodes.size()
	for i: int in nodes.size():
		_sites.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, _space.node_position(nodes[i]) + Vector3(0.0, 0.1, 0.0)))
		_sites.multimesh.set_instance_color(i, Color.WHITE)


func show_flag(node: int, allowed: bool) -> void:
	_begin(allowed)
	_house.visible = false
	_flag.visible = true
	_flag.position = _space.node_position(node)
	_show_rings(PackedInt32Array([node]))


func show_building(node: int, model: String, footprint: PackedInt32Array, allowed: bool) -> void:
	_begin(allowed)
	_house.visible = true
	_house.mesh = _library.mesh(model)
	_house.position = _space.node_position(node)
	_house.rotation.y = ObjectView.DOOR_YAW
	var entrance: int = _space.grid.neighbor(node, HexGrid.Dir.SE)
	_flag.visible = entrance != HexGrid.NONE
	if _flag.visible:
		_flag.position = _space.node_position(entrance)
	var nodes: PackedInt32Array = PackedInt32Array([node])
	nodes.append_array(footprint)
	_show_rings(nodes)


## Straßenverlauf; ein einzelner Knoten markiert nur den Anfang.
func show_road(path: PackedInt32Array, target: int, allowed: bool) -> void:
	show_flag(target, allowed)
	_road.visible = path.size() > 1
	if not _road.visible:
		return
	_show_rings(PackedInt32Array([target, path[0]]))
	_road.multimesh.instance_count = (path.size() - 1) * 2
	for i: int in range(1, path.size()):
		for half: int in 2:
			var from: Vector3 = _space.edge_point(path[i - 1], path[i], half * 0.5)
			var to: Vector3 = _space.edge_point(path[i - 1], path[i], half * 0.5 + 0.5)
			var basis_along: Basis = Basis.looking_at(to - from) * Basis.from_scale(Vector3(1.0, 1.0, from.distance_to(to)))
			var at: int = (i - 1) * 2 + half
			_road.multimesh.set_instance_transform(at, Transform3D(basis_along, (from + to) * 0.5 + Vector3(0.0, 0.08, 0.0)))
			_road.multimesh.set_instance_color(at, Color.WHITE)


## Markiert ein Abrissziel.
func show_marker(node: int, allowed: bool) -> void:
	_begin(not allowed)
	_house.visible = false
	_flag.visible = false
	_show_rings(PackedInt32Array([node]))


func _begin(allowed: bool) -> void:
	visible = true
	_road.visible = false
	_material.set_shader_parameter("tint", GOOD if allowed else BAD)


func _show_rings(nodes: PackedInt32Array) -> void:
	for i: int in _rings.size():
		var used: bool = i < nodes.size() and nodes[i] != HexGrid.NONE
		_rings[i].visible = used
		if used:
			_rings[i].position = _space.node_position(nodes[i]) + Vector3(0.0, 0.08, 0.0)
