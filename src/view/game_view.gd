class_name GameView
extends Node3D
## Verbindet Simulation und Darstellung: verteilt Änderungen an die Ansichten
## und übersetzt Mauseingaben in Befehle. Ändert die Simulation nie direkt.

enum Tool { NONE, FLAG, BUILDING, DEMOLISH }

signal build_mode_changed(active: bool)
signal tool_changed
signal hover_changed(node: int)

const PLAYER: int = 0
const CLICK_TOLERANCE: float = 6.0
## So weit springt die Vorschau zum nächsten passenden Bauplatz.
const SNAP_RADIUS: int = 1

var sim: GameSim
var space: MapSpace
var camera_rig: CameraRig
var textures: MapTextures
var quality: QualityGovernor = QualityGovernor.new()
var build_mode: bool = false
var tool: int = Tool.NONE
var selected_building: StringName = &""
var hovered_node: int = HexGrid.NONE
## Knoten, auf den ein Klick wirkt; kann durch Einrasten vom Mauszeiger abweichen.
var target_node: int = HexGrid.NONE
var target_reason: int = BuildRules.Reason.OK

var _terrain: TerrainView
var _objects: ObjectView
var _overlay: BuildOverlay
var _preview: BuildPreview
var _mouse_position: Vector2
var _press_position: Vector2
var _dragging: bool = false
var _grid_strength: float = 0.0


func setup(game: GameSim, visuals: VisualConfig, library: AssetLibrary) -> void:
	sim = game
	space = MapSpace.new(sim.map, sim.data)
	textures = MapTextures.new(sim.map, sim.vision[PLAYER])
	_add_light()
	_terrain = TerrainView.new()
	add_child(_terrain)
	_terrain.setup(space, textures, visuals)
	var water: WaterView = WaterView.new()
	add_child(water)
	water.setup(space, textures)
	_objects = ObjectView.new()
	add_child(_objects)
	_objects.setup(sim, PLAYER, space, textures, library, visuals)
	_overlay = BuildOverlay.new()
	add_child(_overlay)
	_overlay.setup(sim, PLAYER, space)
	_preview = BuildPreview.new()
	add_child(_preview)
	_preview.setup(space, library)
	camera_rig = CameraRig.new()
	add_child(camera_rig)
	camera_rig.setup(space, start_position())


func start_position() -> Vector3:
	return space.node_position(sim.map.starts[PLAYER])


func _add_light() -> void:
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46.0, 142.0, 0.0)
	sun.light_color = Color(1.0, 0.91, 0.76)
	# Der Browser-Renderer mischt Licht in sRGB und braucht andere Stärken.
	var in_srgb: bool = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	sun.light_energy = 0.60 if in_srgb else 1.25
	sun.shadow_enabled = true
	sun.shadow_blur = 1.3
	sun.shadow_opacity = 0.82
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 130.0
	add_child(sun)
	add_child(quality)
	quality.setup(sun)
	var environment: Environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.055, 0.05, 0.065)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.70, 0.78, 0.92)
	environment.ambient_light_energy = 0.70 if in_srgb else 0.52
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_white = 1.6
	environment.adjustment_enabled = true
	environment.adjustment_saturation = 1.06
	environment.adjustment_contrast = 1.03
	var holder: WorldEnvironment = WorldEnvironment.new()
	holder.environment = environment
	add_child(holder)


func set_build_mode(active: bool) -> void:
	if build_mode == active:
		return
	build_mode = active
	_overlay.visible = active
	if not active:
		select_tool(Tool.NONE)
	build_mode_changed.emit(active)


func select_tool(new_tool: int, building: StringName = &"") -> void:
	if new_tool != Tool.NONE:
		set_build_mode(true)
	tool = new_tool
	selected_building = building
	var wanted: int = BuildRules.BuildClass.NONE
	if tool == Tool.BUILDING:
		wanted = sim.data.buildings[building].size
	_overlay.set_wanted_size(wanted)
	_update_target()
	tool_changed.emit()


func set_reveal_all(enabled: bool) -> void:
	textures.set_reveal_all(enabled)
	var all: Array[int] = []
	for node: int in sim.map.grid.count:
		all.append(node)
	_objects.fog_changed(all)


func give_order(kind: int, node: int, building: StringName = &"") -> void:
	sim.queue(SimCommand.create(kind, PLAYER, node, building))


func _process(delta: float) -> void:
	_apply_sim_changes()
	textures.animate(delta)
	_grid_strength = move_toward(_grid_strength, 1.0 if build_mode else 0.0, delta * 5.0)
	_terrain.set_grid_strength(_grid_strength)
	_overlay.apply_changes()
	_objects.apply_changes()
	_update_hover()


func _apply_sim_changes() -> void:
	var map: WorldMap = sim.map
	if not map.changed_ground.is_empty():
		_terrain.ground_changed(map.changed_ground.keys())
		textures.refresh_heights()
		_objects.objects_changed(map.changed_ground.keys())
		_overlay.mark_dirty()
		map.changed_ground.clear()
	if not map.changed_objects.is_empty():
		_objects.objects_changed(map.changed_objects.keys())
		map.changed_objects.clear()
	if not map.changed_owner.is_empty():
		_objects.owner_changed(map.changed_owner.keys())
		_overlay.mark_dirty()
		map.changed_owner.clear()
	if not sim.rules.changed_classes.is_empty():
		_overlay.mark_dirty()
		sim.rules.changed_classes.clear()
		_update_target()
	var vision: Vision = sim.vision[PLAYER]
	if not vision.changed.is_empty():
		textures.fog_changed(vision.changed.keys())
		_objects.fog_changed(vision.changed.keys())
		vision.changed.clear()


func _update_hover() -> void:
	var node: int = HexGrid.NONE
	if get_viewport().gui_get_hovered_control() == null:
		node = pick(_mouse_position)
	if node != hovered_node:
		hovered_node = node
		_update_target()
		hover_changed.emit(node)


## Knoten unter einem Bildschirmpunkt oder HexGrid.NONE.
func pick(screen: Vector2) -> int:
	var hit: Vector3 = space.raycast(camera_rig.ray_origin(screen), camera_rig.ray_direction(screen))
	return space.nearest_node(hit.x, hit.z) if hit.is_finite() else HexGrid.NONE


func _update_target() -> void:
	target_node = hovered_node
	target_reason = BuildRules.Reason.OK
	if tool == Tool.NONE or hovered_node == HexGrid.NONE:
		_preview.hide_preview()
		return
	if tool == Tool.DEMOLISH:
		var kind: int = sim.map.object_kind[target_node]
		var removable: bool = sim.map.owner[target_node] == PLAYER and kind >= WorldMap.Obj.FLAG
		_preview.show_marker(target_node, removable)
		return
	target_reason = _check(target_node)
	if target_reason != BuildRules.Reason.OK:
		for near: int in sim.map.grid.nodes_in_radius(hovered_node, SNAP_RADIUS):
			if _check(near) == BuildRules.Reason.OK:
				target_node = near
				target_reason = BuildRules.Reason.OK
				break
	var allowed: bool = target_reason == BuildRules.Reason.OK
	if tool == Tool.FLAG:
		_preview.show_flag(target_node, allowed)
	else:
		var size: int = sim.data.buildings[selected_building].size
		_preview.show_building(target_node, size, sim.rules.footprint(target_node, size), allowed)


func _check(node: int) -> int:
	if tool == Tool.FLAG:
		return sim.rules.check_flag(node, PLAYER)
	return sim.rules.check_building(node, PLAYER, sim.data.buildings[selected_building].size)


func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_mouse_position = (event as InputEventMouse).position


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		_mouse_button(event as InputEventMouseButton)
	elif event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event
		if motion.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			if motion.position.distance_to(_press_position) > CLICK_TOLERANCE:
				_dragging = true
			if _dragging:
				camera_rig.pan_pixels(motion.relative)
		elif motion.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			camera_rig.rotate_by(-motion.relative.x * 0.006)
	elif event is InputEventKey and event.is_pressed() and not event.is_echo():
		_key(event)


func _mouse_button(event: InputEventMouseButton) -> void:
	match event.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed:
				var anchor: Vector3 = space.raycast(camera_rig.ray_origin(event.position), camera_rig.ray_direction(event.position))
				camera_rig.zoom(0.88 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.88, anchor)
		MOUSE_BUTTON_RIGHT:
			if event.pressed:
				_press_position = event.position
				_dragging = false
			elif not _dragging:
				select_tool(Tool.NONE)
		MOUSE_BUTTON_LEFT:
			if event.pressed:
				_update_hover()
				_use_tool()


func _use_tool() -> void:
	if target_node == HexGrid.NONE:
		return
	match tool:
		Tool.FLAG:
			give_order(SimCommand.Kind.PLACE_FLAG, target_node)
		Tool.BUILDING:
			give_order(SimCommand.Kind.PLACE_BUILDING, target_node, selected_building)
		Tool.DEMOLISH:
			give_order(SimCommand.Kind.DEMOLISH, target_node)


func _key(event: InputEvent) -> void:
	if event.is_action("baumodus"):
		set_build_mode(not build_mode)
	elif event.is_action("werkzeug_flagge"):
		select_tool(Tool.FLAG)
	elif event.is_action("werkzeug_abriss"):
		select_tool(Tool.DEMOLISH)
	elif event.is_action("kamera_start"):
		camera_rig.look_at_point(start_position())
	elif event.is_action("abbrechen") and (tool != Tool.NONE or build_mode):
		if tool != Tool.NONE:
			select_tool(Tool.NONE)
		else:
			set_build_mode(false)
	else:
		return
	get_viewport().set_input_as_handled()
