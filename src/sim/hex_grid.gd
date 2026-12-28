class_name HexGrid
extends RefCounted
## Topologie des Dreiecksnetzes: Jeder innere Knoten hat genau 6 Nachbarn.
## Ungerade Reihen sind um eine halbe Kantenlänge nach Osten versetzt.
## Jeder Knoten besitzt zwei Dreiecke:
##   2n     = (n, SO, SW)   Spitze zeigt nach Norden
##   2n + 1 = (n, O, SO)    Spitze zeigt nach Süden

enum Dir { E, SE, SW, W, NW, NE }

const DIR_COUNT: int = 6
const NONE: int = -1

var width: int
var height: int
var count: int
## Flache Nachbartabelle: neighbors[n * 6 + dir], -1 außerhalb der Karte.
var neighbors: PackedInt32Array


func _init(grid_width: int, grid_height: int) -> void:
	assert(grid_width > 2 and grid_height > 2)
	width = grid_width
	height = grid_height
	count = width * height
	neighbors = PackedInt32Array()
	neighbors.resize(count * DIR_COUNT)
	for y: int in height:
		var odd: int = y & 1
		for x: int in width:
			var base: int = (y * width + x) * DIR_COUNT
			neighbors[base + Dir.E] = index(x + 1, y)
			neighbors[base + Dir.SE] = index(x + odd, y + 1)
			neighbors[base + Dir.SW] = index(x + odd - 1, y + 1)
			neighbors[base + Dir.W] = index(x - 1, y)
			neighbors[base + Dir.NW] = index(x + odd - 1, y - 1)
			neighbors[base + Dir.NE] = index(x + odd, y - 1)


func index(x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= width or y >= height:
		return NONE
	return y * width + x


func is_valid(node: int) -> bool:
	return node >= 0 and node < count


func neighbor(node: int, dir: int) -> int:
	return neighbors[node * DIR_COUNT + dir]


## Randknoten haben weniger als 6 Nachbarn und sind nie bebaubar.
func is_edge(node: int) -> bool:
	var x: int = node % width
	var y: int = node / width
	return x == 0 or y == 0 or x == width - 1 or y == height - 1


func distance(a: int, b: int) -> int:
	var ay: int = a / width
	var by: int = b / width
	var aq: int = a % width - (ay >> 1)
	var bq: int = b % width - (by >> 1)
	var dq: int = bq - aq
	var dr: int = by - ay
	return maxi(maxi(absi(dq), absi(dr)), absi(dq + dr))


## Alle Knoten mit Abstand <= radius, zeilenweise in fester Reihenfolge.
func nodes_in_radius(center: int, radius: int) -> PackedInt32Array:
	var result: PackedInt32Array = PackedInt32Array()
	var cy: int = center / width
	var cq: int = center % width - (cy >> 1)
	for dr: int in range(-radius, radius + 1):
		var y: int = cy + dr
		if y < 0 or y >= height:
			continue
		var x_offset: int = cq + (y >> 1)
		var from_x: int = maxi(0, x_offset + maxi(-radius, -radius - dr))
		var to_x: int = mini(width - 1, x_offset + mini(radius, radius - dr))
		for x: int in range(from_x, to_x + 1):
			result.append(y * width + x)
	return result


## Knoten mit exakt diesem Abstand.
func ring(center: int, radius: int) -> PackedInt32Array:
	var result: PackedInt32Array = PackedInt32Array()
	for node: int in nodes_in_radius(center, radius):
		if distance(center, node) == radius:
			result.append(node)
	return result


## Die 6 Dreiecke rund um einen Knoten; leer am Kartenrand.
func triangles_around(node: int) -> PackedInt32Array:
	if is_edge(node):
		return PackedInt32Array()
	var nw: int = neighbor(node, Dir.NW)
	var ne: int = neighbor(node, Dir.NE)
	var w: int = neighbor(node, Dir.W)
	return PackedInt32Array([node * 2, node * 2 + 1, nw * 2, nw * 2 + 1, ne * 2, w * 2 + 1])


## Eckknoten eines Dreiecks; leer, wenn es über den Kartenrand ragt.
func triangle_nodes(triangle: int) -> PackedInt32Array:
	var node: int = triangle >> 1
	var se: int = neighbor(node, Dir.SE)
	var third: int = neighbor(node, Dir.E if (triangle & 1) == 1 else Dir.SW)
	if se == NONE or third == NONE:
		return PackedInt32Array()
	return PackedInt32Array([node, se, third])
