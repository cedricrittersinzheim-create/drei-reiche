class_name MeshBuilder
extends RefCounted
## Baut einfache, eigenständige Formen mit Vertexfarben.
## Alpha der Farbe steuert die Bewegung im Wind, UV.x = 1 die Spielerfarbe.

var transform: Transform3D = Transform3D.IDENTITY
var team: bool = false
## Baustil: Kennung eines Volkes oder leer für den gemeinsamen Stil.
var style: StringName = &""
## Farben, die dieser Stil durch andere ersetzt.
var swap: Dictionary[Color, Color] = {}

var _positions: PackedVector3Array = PackedVector3Array()
var _normals: PackedVector3Array = PackedVector3Array()
var _colors: PackedColorArray = PackedColorArray()
var _uvs: PackedVector2Array = PackedVector2Array()


func build() -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _positions
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Eckpunkte im Uhrzeigersinn von außen gesehen.
func triangle(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var normal: Vector3 = (transform.basis * (c - a).cross(b - a)).normalized()
	vertex(a, normal, color)
	vertex(b, normal, color)
	vertex(c, normal, color)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	triangle(a, b, c, color)
	triangle(a, c, d, color)


func vertex(place: Vector3, normal: Vector3, color: Color) -> void:
	_positions.append(transform * place)
	_normals.append(normal)
	_colors.append(swap.get(color, color))
	_uvs.append(Vector2(1.0 if team else 0.0, 0.0))


func box(center: Vector3, size: Vector3, color: Color) -> void:
	var h: Vector3 = size * 0.5
	var p: PackedVector3Array = PackedVector3Array()
	for i: int in 8:
		p.append(center + Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z))
	quad(p[4], p[6], p[7], p[5], color)
	quad(p[1], p[3], p[2], p[0], color)
	quad(p[5], p[7], p[3], p[1], color)
	quad(p[0], p[2], p[6], p[4], color)
	quad(p[6], p[2], p[3], p[7], color)
	quad(p[0], p[4], p[5], p[1], color)


## Kegelstumpf; bei radius_top = 0 ein Kegel.
func cone(base: Vector3, height: float, radius_bottom: float, radius_top: float, sides: int, color: Color, top_color: Color) -> void:
	for i: int in sides:
		var a: float = TAU * i / sides
		var b: float = TAU * (i + 1) / sides
		var a0: Vector3 = base + Vector3(cos(a), 0.0, sin(a)) * radius_bottom
		var b0: Vector3 = base + Vector3(cos(b), 0.0, sin(b)) * radius_bottom
		var a1: Vector3 = base + Vector3(cos(a) * radius_top, height, sin(a) * radius_top)
		var b1: Vector3 = base + Vector3(cos(b) * radius_top, height, sin(b) * radius_top)
		var lift: float = (radius_bottom - radius_top) / maxf(height, 0.01)
		var na: Vector3 = (transform.basis * Vector3(cos(a), lift, sin(a))).normalized()
		var nb: Vector3 = (transform.basis * Vector3(cos(b), lift, sin(b))).normalized()
		vertex(a0, na, color)
		vertex(b0, nb, color)
		vertex(a1, na, top_color)
		if radius_top > 0.0:
			vertex(b0, nb, color)
			vertex(b1, nb, top_color)
			vertex(a1, na, top_color)
			triangle(base + Vector3.UP * height, a1, b1, top_color)
		triangle(base, b0, a0, color)


## Satteldach entlang der X-Achse mit Giebelflächen.
func roof(center: Vector3, size: Vector3, color: Color, gable: Color) -> void:
	var h: Vector3 = size * 0.5
	var a: Vector3 = center + Vector3(-h.x, 0.0, h.z)
	var b: Vector3 = center + Vector3(h.x, 0.0, h.z)
	var c: Vector3 = center + Vector3(h.x, 0.0, -h.z)
	var d: Vector3 = center + Vector3(-h.x, 0.0, -h.z)
	var r0: Vector3 = center + Vector3(-h.x, size.y, 0.0)
	var r1: Vector3 = center + Vector3(h.x, size.y, 0.0)
	quad(a, r0, r1, b, color)
	quad(c, r1, r0, d, color)
	triangle(d, r0, a, gable)
	triangle(b, r1, c, gable)
	quad(a, b, c, d, gable)


## Satteldach aus überlappenden Reihen, jede etwas anders getönt, mit Firstbalken.
func shingled_roof(center: Vector3, size: Vector3, rows: int, color: Color, gable: Color, ridge: Color) -> void:
	roof(center, size, color, gable)
	var h: Vector3 = size * 0.5
	var out: Vector3 = Vector3(0.0, h.z, size.y).normalized() * 0.045
	for side: float in [-1.0, 1.0]:
		var lift: Vector3 = Vector3(0.0, out.y, out.z * side)
		for i: int in rows:
			var low: float = float(i) / rows
			var high: float = float(i + 1) / rows
			var tone: float = 0.90 + 0.13 * (SimRng.hash3(i, int(side), rows) % 100) / 100.0 + 0.05 * (i % 2)
			var shade: Color = Color(color.r * tone, color.g * tone, color.b * tone, color.a)
			var bottom: Vector3 = center + Vector3(0.0, size.y * low, h.z * (1.0 - low) * side)
			var top: Vector3 = center + Vector3(0.0, size.y * high, h.z * (1.0 - high) * side)
			var left: Vector3 = Vector3(-(h.x + 0.02) * side, 0.0, 0.0)
			quad(bottom + left + lift, top + left + lift * 0.3, top - left + lift * 0.3, bottom - left + lift, shade)
			# Stirnkante der Reihe
			quad(bottom + left, bottom + left + lift, bottom - left + lift, bottom - left, shade * Color(0.7, 0.7, 0.7, 1.0))
	box(center + Vector3(0.0, size.y + 0.01, 0.0), Vector3(size.x + 0.08, 0.09, 0.12), ridge)


## Unregelmäßige Kugel für Laub und Felsen. Kantige Körper erhalten
## Flächennormalen, weiche Körper radiale Normalen.
func blob(center: Vector3, radius: Vector3, detail: int, roughness: float, seed_value: int, low: Color, high: Color, faceted: bool) -> void:
	for face: PackedVector3Array in _sphere_faces(detail):
		var corners: PackedVector3Array = PackedVector3Array()
		for direction: Vector3 in face:
			var key: Vector3i = Vector3i((direction * 1000.0).round())
			var bump: float = SimRng.hash3(key.x * 31 + key.y, key.z, seed_value) % 1000 / 1000.0 - 0.5
			corners.append(center + direction * radius * (1.0 + bump * roughness))
		if faceted:
			var tone: float = clampf(face[0].y * 0.5 + 0.5 + (SimRng.hash3(seed_value, _positions.size(), 3) % 100 - 50) / 350.0, 0.0, 1.0)
			triangle(corners[0], corners[1], corners[2], low.lerp(high, tone))
		else:
			for i: int in 3:
				vertex(corners[i], (transform.basis * face[i]).normalized(), low.lerp(high, face[i].y * 0.5 + 0.5))


static var _sphere_cache: Dictionary[int, Array] = {}


static func _sphere_faces(detail: int) -> Array:
	if _sphere_cache.has(detail):
		return _sphere_cache[detail]
	var t: float = (1.0 + sqrt(5.0)) / 2.0
	var v: PackedVector3Array = PackedVector3Array([
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)])
	var index: PackedInt32Array = PackedInt32Array([
		0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
		3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1])
	var faces: Array = []
	for i: int in range(0, index.size(), 3):
		# Reihenfolge gedreht: Godot erwartet Vorderseiten im Uhrzeigersinn.
		faces.append(PackedVector3Array([v[index[i]].normalized(), v[index[i + 2]].normalized(), v[index[i + 1]].normalized()]))
	for level: int in detail:
		var finer: Array = []
		for face: PackedVector3Array in faces:
			var ab: Vector3 = (face[0] + face[1]).normalized()
			var bc: Vector3 = (face[1] + face[2]).normalized()
			var ca: Vector3 = (face[2] + face[0]).normalized()
			finer.append(PackedVector3Array([face[0], ab, ca]))
			finer.append(PackedVector3Array([ab, face[1], bc]))
			finer.append(PackedVector3Array([ca, bc, face[2]]))
			finer.append(PackedVector3Array([ab, bc, ca]))
		faces = finer
	_sphere_cache[detail] = faces
	return faces
