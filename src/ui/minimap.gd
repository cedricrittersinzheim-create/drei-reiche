class_name Minimap
extends Control
## Übersichtskarte mit Gelände, Nebel, Gebieten und Kameraposition.
## Klicken oder Ziehen bewegt die Kamera.

const REFRESH_SECONDS: float = 0.5

var _view: GameView
var _visuals: VisualConfig
var _texture: ImageTexture
var _elapsed: float = 0.0


func setup(view: GameView, visuals: VisualConfig) -> void:
	_view = view
	_visuals = visuals
	custom_minimum_size = Vector2(230.0, 200.0)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_refresh()


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= REFRESH_SECONDS:
		_elapsed = 0.0
		_refresh()
	queue_redraw()


func _refresh() -> void:
	var map: WorldMap = _view.sim.map
	var vision: Vision = _view.sim.vision[GameView.PLAYER]
	var all_known: bool = _view.textures.is_revealing_all()
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(map.grid.count * 3)
	for node: int in map.grid.count:
		var state: int = Vision.State.VISIBLE if all_known else vision.state_of(node)
		if state == Vision.State.UNKNOWN:
			continue
		var color: Color = _visuals.terrain_colors[map.terrain[node * 2]]
		var owner: int = map.owner[node]
		var kind: int = map.object_kind[node]
		if not all_known and state == Vision.State.EXPLORED:
			owner = vision.known_owner[node]
			if kind >= WorldMap.Obj.FLAG or vision.known_kind[node] != WorldMap.Obj.NONE:
				kind = vision.known_kind[node]
		match kind:
			WorldMap.Obj.TREE:
				color = color.darkened(0.28)
			WorldMap.Obj.ROCK:
				color = Color(0.72, 0.70, 0.66)
			WorldMap.Obj.ROAD:
				color = Color(0.72, 0.56, 0.36)
			WorldMap.Obj.FLAG, WorldMap.Obj.BUILDING, WorldMap.Obj.BUILDING_PART:
				color = _visuals.player_colors[owner].lightened(0.35)
		if map.terrain[node * 2] != WorldMap.Terrain.WATER:
			color = color * (0.80 + (map.heights[node] - 10) * 0.018)
			if owner != WorldMap.NO_OWNER:
				color = color.lerp(_visuals.player_colors[owner], 0.28)
		if state == Vision.State.EXPLORED:
			color = color.darkened(0.45)
		bytes[node * 3] = clampi(int(color.r * 255.0), 0, 255)
		bytes[node * 3 + 1] = clampi(int(color.g * 255.0), 0, 255)
		bytes[node * 3 + 2] = clampi(int(color.b * 255.0), 0, 255)
	var image: Image = Image.create_from_data(map.grid.width, map.grid.height, false, Image.FORMAT_RGB8, bytes)
	if _texture == null:
		_texture = ImageTexture.create_from_image(image)
	else:
		_texture.update(image)


func _draw() -> void:
	draw_texture_rect(_texture, Rect2(Vector2.ZERO, size), false)
	var extent: Vector2 = _view.space.size()
	var rig: CameraRig = _view.camera_rig
	var center: Vector2 = Vector2(rig.target.x, rig.target.z) / extent * size
	var reach: float = rig.distance * 0.52 / extent.x * size.x
	var corners: PackedVector2Array = PackedVector2Array()
	for corner: Vector2 in [Vector2(-0.75, 0.45), Vector2(-1.15, -0.75), Vector2(1.15, -0.75), Vector2(0.75, 0.45), Vector2(-0.75, 0.45)]:
		var point: Vector2 = center + (corner * reach).rotated(-rig.yaw)
		corners.append(point.clamp(Vector2.ZERO, size))
	draw_polyline(corners, UiTheme.PAPER, 2.0)
	for ship: Ship in _view.sim.shipping.ships.values():
		if ship.player == GameView.PLAYER or _view.sees(ship.node()):
			var place: Vector3 = _view.space.node_position(ship.node())
			var dot: Vector2 = Vector2(place.x, place.z) / extent * size
			draw_circle(dot, 3.5, UiTheme.PAPER)
			draw_circle(dot, 2.5, _visuals.player_colors[ship.player])
	draw_rect(Rect2(Vector2.ZERO, size), Color("7a5a36"), false, 2.0)


func _gui_input(event: InputEvent) -> void:
	var held: bool = event is InputEventMouseMotion and (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT
	var clicked: bool = event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
		and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
	if held or clicked:
		var point: Vector2 = (event as InputEventMouse).position / size * _view.space.size()
		_view.camera_rig.look_at_point(Vector3(point.x, 0.0, point.y))
		accept_event()
