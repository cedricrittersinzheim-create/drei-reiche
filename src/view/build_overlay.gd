class_name BuildOverlay
extends MultiMeshInstance3D
## Bauplatzsymbole je Knoten. Nur im Baumodus sichtbar.

const ICON_CELL: Dictionary[int, int] = {
	BuildRules.BuildClass.FLAG: 0,
	BuildRules.BuildClass.SMALL: 1,
	BuildRules.BuildClass.MEDIUM: 2,
	BuildRules.BuildClass.LARGE: 3,
	BuildRules.BuildClass.MINE: 4,
	BuildRules.BuildClass.HARBOR: 5,
}

var _sim: GameSim
var _space: MapSpace
var _player: int
var _wanted_size: int = BuildRules.BuildClass.NONE
var _dirty: bool = true


func setup(sim: GameSim, player: int, space: MapSpace) -> void:
	_sim = sim
	_space = space
	_player = player
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.78, 0.78)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	var icon_material: ShaderMaterial = ShaderMaterial.new()
	icon_material.shader = preload("res://shaders/build_icon.gdshader")
	icon_material.set_shader_parameter("atlas", preload("res://assets/icons/build_icons.svg"))
	material_override = icon_material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


func mark_dirty() -> void:
	_dirty = true


## Hebt Plätze hervor, die für die gewählte Größe taugen.
func set_wanted_size(size: int) -> void:
	if _wanted_size != size:
		_wanted_size = size
		_dirty = true


func apply_changes() -> void:
	if not visible or not _dirty:
		return
	_dirty = false
	var nodes: PackedInt32Array = PackedInt32Array()
	for node: int in _sim.map.grid.count:
		if _sim.map.owner[node] == _player and _sim.rules.classes[node] != BuildRules.BuildClass.NONE:
			nodes.append(node)
	multimesh.instance_count = nodes.size()
	for i: int in nodes.size():
		var node_class: int = _sim.rules.classes[nodes[i]]
		var fits: bool = _wanted_size == BuildRules.BuildClass.NONE or BuildRules.class_allows(node_class, _wanted_size)
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, _space.node_position(nodes[i]) + Vector3(0.0, 0.42, 0.0)))
		multimesh.set_instance_custom_data(i, Color(ICON_CELL[node_class], 1.0 if fits else 0.22, 0.0, 0.0))
