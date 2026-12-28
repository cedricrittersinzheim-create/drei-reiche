class_name CameraRig
extends Node3D
## Schräge Aufbauspiel-Kamera: Schwenken, Drehen, Zoom zum Mauszeiger.

const MIN_DISTANCE: float = 9.0
const MAX_DISTANCE: float = 85.0
const PITCH_NEAR: float = 38.0
const PITCH_FAR: float = 58.0
const SMOOTHING: float = 11.0
const EDGE_MARGIN: float = 6.0

var camera: Camera3D = Camera3D.new()
var target: Vector3 = Vector3.ZERO
var yaw: float = 0.0
var distance: float = 30.0
var edge_scrolling: bool = true

var _space: MapSpace
var _shown_target: Vector3
var _shown_yaw: float
var _shown_distance: float


func setup(space: MapSpace, start: Vector3) -> void:
	_space = space
	camera.fov = 38.0
	camera.near = 0.5
	camera.far = 420.0
	add_child(camera)
	camera.make_current()
	target = start
	snap()


## Übernimmt die Zielwerte ohne Übergang.
func snap() -> void:
	_clamp_target()
	_shown_target = target
	_shown_yaw = yaw
	_shown_distance = distance
	_apply()


func look_at_point(point: Vector3) -> void:
	target = point


func rotate_by(radians: float) -> void:
	yaw += radians


func pan_pixels(relative: Vector2) -> void:
	var scale_factor: float = distance * 0.0011
	target += Basis(Vector3.UP, yaw) * Vector3(-relative.x, 0.0, -relative.y * 1.3) * scale_factor


## Zoomt so, dass der Punkt unter dem Mauszeiger möglichst stehen bleibt.
func zoom(factor: float, anchor: Vector3) -> void:
	var before: float = distance
	distance = clampf(distance * factor, MIN_DISTANCE, MAX_DISTANCE)
	if anchor.is_finite():
		target = target.lerp(Vector3(anchor.x, target.y, anchor.z), 1.0 - distance / before if distance < before else 0.0)


func ray_origin(screen: Vector2) -> Vector3:
	return camera.project_ray_origin(screen)


func ray_direction(screen: Vector2) -> Vector3:
	return camera.project_ray_normal(screen)


func _process(delta: float) -> void:
	var move: Vector2 = Input.get_vector("kamera_links", "kamera_rechts", "kamera_vor", "kamera_zurueck")
	if edge_scrolling and move == Vector2.ZERO and get_window().has_focus():
		move = _edge_push()
	if move != Vector2.ZERO:
		target += Basis(Vector3.UP, yaw) * Vector3(move.x, 0.0, move.y) * distance * 0.9 * delta
	yaw += Input.get_axis("kamera_drehen_links", "kamera_drehen_rechts") * 1.7 * delta
	_clamp_target()
	var blend: float = 1.0 - exp(-SMOOTHING * delta)
	_shown_target = _shown_target.lerp(target, blend)
	_shown_yaw = lerpf(_shown_yaw, yaw, blend)
	_shown_distance = lerpf(_shown_distance, distance, blend)
	_apply()


func _edge_push() -> Vector2:
	var mouse: Vector2 = get_viewport().get_mouse_position()
	var extent: Vector2 = get_viewport().get_visible_rect().size
	if not Rect2(Vector2.ZERO, extent).has_point(mouse):
		return Vector2.ZERO
	var push: Vector2 = Vector2.ZERO
	if mouse.x < EDGE_MARGIN:
		push.x = -1.0
	elif mouse.x > extent.x - EDGE_MARGIN:
		push.x = 1.0
	if mouse.y < EDGE_MARGIN:
		push.y = -1.0
	elif mouse.y > extent.y - EDGE_MARGIN:
		push.y = 1.0
	return push


func _clamp_target() -> void:
	var extent: Vector2 = _space.size()
	target.x = clampf(target.x, 0.0, extent.x)
	target.z = clampf(target.z, 0.0, extent.y)
	target.y = maxf(_space.height_at(target.x, target.z), _space.sea_y)


func _apply() -> void:
	var t: float = inverse_lerp(MIN_DISTANCE, MAX_DISTANCE, _shown_distance)
	var pitch: float = deg_to_rad(lerpf(PITCH_NEAR, PITCH_FAR, sqrt(clampf(t, 0.0, 1.0))))
	var offset: Vector3 = Basis(Vector3.UP, _shown_yaw) * Vector3(0.0, sin(pitch), cos(pitch)) * _shown_distance
	var place: Vector3 = _shown_target + offset
	# Die Kamera taucht nie in einen Berg ein.
	place.y = maxf(place.y, _space.height_at(place.x, place.z) + 1.5)
	camera.position = place
	camera.look_at(_shown_target, Vector3.UP)
