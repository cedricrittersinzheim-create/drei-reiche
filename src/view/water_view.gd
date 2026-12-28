class_name WaterView
extends MeshInstance3D
## Wasseroberfläche über der ganzen Karte. Wellen, Tiefe und Schaum
## entstehen im Shader aus der Höhentextur.


func setup(space: MapSpace, textures: MapTextures) -> void:
	var extent: Vector2 = space.size()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = extent
	plane.subdivide_width = space.grid.width
	plane.subdivide_depth = space.grid.height
	mesh = plane
	position = Vector3(extent.x * 0.5, space.sea_y, extent.y * 0.5)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = preload("res://shaders/water.gdshader")
	textures.bind(material)
	material.set_shader_parameter("height_map", textures.height_texture)
	material.set_shader_parameter("height_scale", 255.0 * MapSpace.HEIGHT_STEP)
	material.set_shader_parameter("sea_y", space.sea_y)
	material_override = material
