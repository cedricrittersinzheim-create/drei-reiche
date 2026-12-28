class_name MapSpace
extends RefCounted
## Umrechnung zwischen Knoten und 3D-Welt. Liest die Karte nur.

const EDGE: float = 2.0
const ROW: float = 1.7320508
const HEIGHT_STEP: float = 0.25

var map: WorldMap
var grid: HexGrid
var sea_y: float
var _max_y: float


func _init(world: WorldMap, data: GameData) -> void:
	map = world
	grid = world.grid
	# Knapp unter den tiefsten Landknoten, damit Ufer trocken bleiben.
	sea_y = (data.sea_level - 0.35) * HEIGHT_STEP
	_max_y = data.max_height * HEIGHT_STEP


func node_position(node: int) -> Vector3:
	var y: int = node / grid.width
	return Vector3((node % grid.width + 0.5 * (y & 1)) * EDGE, map.heights[node] * HEIGHT_STEP, y * ROW)


## Steigung an einem Knoten in eine der Richtungen O, SO oder SW.
func slope(node: int, dir: int) -> float:
	var ahead: int = grid.neighbor(node, dir)
	var behind: int = grid.neighbor(node, dir + 3)
	var a: int = map.heights[ahead if ahead != HexGrid.NONE else node]
	var b: int = map.heights[behind if behind != HexGrid.NONE else node]
	return (a - b) * 0.5 * HEIGHT_STEP


## Mitte einer Kante, wie das Gelände sie zeichnet: auf einer weichen Kurve.
func edge_middle(node: int, dir: int) -> Vector3:
	if dir >= 3:
		return edge_middle(grid.neighbor(node, dir), dir - 3)
	var near: int = grid.neighbor(node, dir)
	var middle: Vector3 = (node_position(node) + node_position(near)) * 0.5
	middle.y += (slope(node, dir) - slope(near, dir)) / 8.0
	return middle


## Punkt auf der Kante zwischen zwei Nachbarn, t von 0 bis 1.
func edge_point(from: int, to: int, t: float) -> Vector3:
	var middle: Vector3 = (node_position(from) + node_position(to)) * 0.5
	for dir: int in HexGrid.DIR_COUNT:
		if grid.neighbor(from, dir) == to:
			middle = edge_middle(from, dir)
			break
	if t < 0.5:
		return node_position(from).lerp(middle, t * 2.0)
	return middle.lerp(node_position(to), t * 2.0 - 1.0)


func size() -> Vector2:
	return Vector2((grid.width - 0.5) * EDGE, (grid.height - 1) * ROW)


## Höhe der Geländeoberfläche, linear im jeweiligen Dreieck.
func height_at(x: float, z: float) -> float:
	var r: float = clampf(z / ROW, 0.0, grid.height - 1.001)
	var q: float = x / EDGE - 0.5 * r
	var r0: int = int(r)
	var q0: int = floori(q)
	var fr: float = r - r0
	var fq: float = q - q0
	var east: float = _axial_height(q0 + 1, r0)
	var south_east: float = _axial_height(q0, r0 + 1)
	if fq + fr < 1.0:
		var origin: float = _axial_height(q0, r0)
		return origin + (east - origin) * fq + (south_east - origin) * fr
	var far: float = _axial_height(q0 + 1, r0 + 1)
	return far + (south_east - far) * (1.0 - fq) + (east - far) * (1.0 - fr)


func nearest_node(x: float, z: float) -> int:
	var best: int = HexGrid.NONE
	var best_distance: float = INF
	var row: int = roundi(z / ROW)
	for y: int in range(row - 1, row + 2):
		var column: int = roundi(x / EDGE - 0.5 * (y & 1))
		var node: int = grid.index(column, y)
		if node == HexGrid.NONE:
			continue
		var place: Vector3 = node_position(node)
		var away: float = Vector2(place.x - x, place.z - z).length_squared()
		if away < best_distance:
			best_distance = away
			best = node
	return best


## Schnittpunkt eines Strahls mit Gelände oder Wasseroberfläche.
## Liefert Vector3.INF, wenn der Strahl die Karte verfehlt.
func raycast(from: Vector3, direction: Vector3) -> Vector3:
	if direction.y >= -0.01:
		return Vector3.INF
	var t: float = maxf(0.0, (from.y - _max_y) / -direction.y)
	var last: float = t
	var end: float = from.y / -direction.y
	while t <= end:
		var point: Vector3 = from + direction * t
		if point.y <= _surface(point):
			for i: int in 12:
				var middle: float = (last + t) * 0.5
				var probe: Vector3 = from + direction * middle
				if probe.y <= _surface(probe):
					t = middle
				else:
					last = middle
			var hit: Vector3 = from + direction * t
			var extent: Vector2 = size()
			if hit.x < -EDGE or hit.z < -ROW or hit.x > extent.x + EDGE or hit.z > extent.y + ROW:
				return Vector3.INF
			return hit
		last = t
		t += 0.4
	return Vector3.INF


func _surface(point: Vector3) -> float:
	return maxf(height_at(point.x, point.z), sea_y)


func _axial_height(q: int, r: int) -> float:
	var x: int = clampi(q + (r >> 1), 0, grid.width - 1)
	return map.heights[r * grid.width + x] * HEIGHT_STEP
