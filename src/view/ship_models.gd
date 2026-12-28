class_name ShipModels
extends RefCounted
## Platzhalter für die Seefahrt: Schiffe je Volk, Rohbau, Steg, Hafen und Werft.
## Der Bug zeigt nach +Z, die Wasserlinie liegt bei y = 0.

const SAIL: Color = Color(0.93, 0.88, 0.76, 0.0)
const TAR: Color = Color(0.22, 0.16, 0.12, 0.0)
const ROPE: Color = Color(0.70, 0.60, 0.42, 0.0)
const SECTIONS: int = 8


## Rumpfform eines Volkes.
class Shape:
	extends RefCounted
	var length: float = 3.2
	var width: float = 0.62
	var side: float = 0.42
	## So hoch steigen Bug und Heck über die Bordwand.
	var bow: float = 0.35
	var stern: float = 0.40
	var hull: Color = AssetLibrary.WOOD
	var deck: Color = AssetLibrary.WOOD_LIGHT


static func build(key: String, b: MeshBuilder, base: AssetLibrary) -> bool:
	match key:
		"ship_sail":
			_ship(b, true)
		"ship_rest":
			_ship(b, false)
		"hull_1", "hull_2", "hull_3":
			_unfinished(b, int(key[5]))
		"pier":
			_pier(b)
		"house_hafen":
			_harbor(b, base)
		"house_werft":
			_shipyard(b, base)
		_:
			return false
	return true


static func _shape(style: StringName) -> Shape:
	var shape: Shape = Shape.new()
	match style:
		&"nebelfjord":
			shape.length = 3.8
			shape.width = 0.46
			shape.side = 0.30
			shape.bow = 0.85
			shape.stern = 0.75
			shape.hull = TAR
		&"sonnenau":
			shape.length = 3.1
			shape.width = 0.56
			shape.bow = 0.50
			shape.stern = 0.62
			shape.hull = Color(0.60, 0.40, 0.22, 0.0)
			shape.deck = Color(0.78, 0.60, 0.38, 0.0)
	return shape


static func _ship(b: MeshBuilder, under_sail: bool) -> void:
	var shape: Shape = _shape(b.style)
	_hull(b, shape)
	match b.style:
		&"nebelfjord":
			_mast(b, 0.1, 1.9)
			_square_sail(b, Vector3(0.0, 0.0, 0.1), Vector2(1.45, 0.95), 1.75, under_sail)
			for i: int in 5:
				for side: float in [-1.0, 1.0]:
					b.team = i % 2 == 0
					b.transform = Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(side * 0.44 + 0.04, 0.34, -0.8 + 0.4 * i))
					b.cone(Vector3.ZERO, 0.07, 0.15, 0.13, 8, AssetLibrary.ROOF, AssetLibrary.ROOF)
			b.transform = Transform3D.IDENTITY
			b.team = false
		&"sonnenau":
			_mast(b, 0.35, 1.7)
			_mast(b, -0.75, 1.3)
			_lateen_sail(b, 0.35, 1.0, under_sail)
			_lateen_sail(b, -0.75, 0.72, under_sail)
			b.box(Vector3(0.0, 0.62, -1.15), Vector3(0.62, 0.34, 0.55), shape.deck)
		_:
			_mast(b, 0.15, 2.1)
			_square_sail(b, Vector3(0.0, 0.0, 0.15), Vector2(1.35, 1.15), 1.95, under_sail)
			b.box(Vector3(0.0, 0.66, -1.12), Vector3(0.72, 0.42, 0.62), shape.hull)
			b.box(Vector3(0.0, 0.89, -1.12), Vector3(0.82, 0.05, 0.72), shape.deck)


## Halbe Breite und Höhe der Bordwand entlang des Schiffs, t von 0 (Heck) bis 1 (Bug).
static func _rib(shape: Shape, t: float) -> Vector3:
	var along: float = t * 2.0 - 1.0
	var ends: float = pow(absf(along), 3.0)
	var width: float = shape.width * (1.0 - (ends if along > 0.0 else ends * 0.55)) + 0.03
	var rise: float = shape.side + ends * (shape.bow if along > 0.0 else shape.stern)
	return Vector3(width, rise, along * shape.length * 0.5)


static func _hull(b: MeshBuilder, shape: Shape) -> void:
	for i: int in SECTIONS:
		var back: Vector3 = _rib(shape, float(i) / SECTIONS)
		var front: Vector3 = _rib(shape, float(i + 1) / SECTIONS)
		for side: float in [1.0, -1.0]:
			var low_back: Vector3 = Vector3(side * back.x * 0.45, -0.28, back.z)
			var low_front: Vector3 = Vector3(side * front.x * 0.45, -0.28, front.z)
			var top_back: Vector3 = Vector3(side * back.x, back.y, back.z)
			var top_front: Vector3 = Vector3(side * front.x, front.y, front.z)
			if side > 0.0:
				b.quad(low_front, top_front, top_back, low_back, shape.hull)
				b.quad(top_back, top_front, top_front + Vector3(0.05, 0.05, 0.0), top_back + Vector3(0.05, 0.05, 0.0), shape.deck)
			else:
				b.quad(low_back, top_back, top_front, low_front, shape.hull)
				b.quad(top_front, top_back, top_back + Vector3(-0.05, 0.05, 0.0), top_front + Vector3(-0.05, 0.05, 0.0), shape.deck)
		var deck_back: float = minf(back.y, shape.side + 0.12)
		var deck_front: float = minf(front.y, shape.side + 0.12)
		b.quad(Vector3(-back.x, deck_back, back.z), Vector3(back.x, deck_back, back.z), Vector3(front.x, deck_front, front.z), Vector3(-front.x, deck_front, front.z), shape.deck)
		# Hochgezogene Enden brauchen auch innen eine Wand.
		b.quad(Vector3(back.x, deck_back, back.z), Vector3(back.x, back.y, back.z), Vector3(front.x, front.y, front.z), Vector3(front.x, deck_front, front.z), shape.deck)
		b.quad(Vector3(-front.x, deck_front, front.z), Vector3(-front.x, front.y, front.z), Vector3(-back.x, back.y, back.z), Vector3(-back.x, deck_back, back.z), shape.deck)
	var stern: Vector3 = _rib(shape, 0.0)
	b.quad(Vector3(stern.x * 0.45, -0.28, stern.z), Vector3(stern.x, stern.y, stern.z), Vector3(-stern.x, stern.y, stern.z), Vector3(-stern.x * 0.45, -0.28, stern.z), shape.hull)


static func _mast(b: MeshBuilder, z: float, height: float) -> void:
	b.cone(Vector3(0.0, 0.3, z), height, 0.055, 0.035, 6, AssetLibrary.WOOD, AssetLibrary.WOOD)


## Rahsegel; gerefft bleibt nur die Rolle an der Rah.
static func _square_sail(b: MeshBuilder, at: Vector3, size: Vector2, yard: float, spread: bool) -> void:
	b.box(at + Vector3(0.0, yard + 0.2, 0.06), Vector3(size.x + 0.15, 0.06, 0.06), AssetLibrary.WOOD)
	if not spread:
		b.box(at + Vector3(0.0, yard + 0.12, 0.06), Vector3(size.x, 0.13, 0.13), SAIL)
		return
	const STRIPS: int = 3
	for i: int in STRIPS:
		b.team = i == 1
		var left: float = size.x * (float(i) / STRIPS - 0.5)
		var right: float = size.x * (float(i + 1) / STRIPS - 0.5)
		for row: int in 3:
			var high: Vector2 = Vector2(yard + 0.18 - size.y * row / 3.0, 0.10 + sin(PI * row / 3.0) * 0.26)
			var low: Vector2 = Vector2(yard + 0.18 - size.y * (row + 1) / 3.0, 0.10 + sin(PI * (row + 1) / 3.0) * 0.26)
			_cloth(b, at + Vector3(left, high.x, high.y), at + Vector3(right, high.x, high.y),
				at + Vector3(right, low.x, low.y), at + Vector3(left, low.x, low.y))
	b.team = false


static func _lateen_sail(b: MeshBuilder, z: float, size: float, spread: bool) -> void:
	var top: Vector3 = Vector3(0.05, 0.75 + 1.65 * size, z - 0.35 * size)
	var front: Vector3 = Vector3(0.05, 0.72, z + 0.95 * size)
	var back: Vector3 = Vector3(0.38 * size, 0.78, z - 0.85 * size)
	var middle: Vector3 = (top + front) * 0.5
	b.transform = Transform3D(Basis(Quaternion(Vector3.UP, (top - front).normalized())), middle)
	b.box(Vector3.ZERO, Vector3(0.05, top.distance_to(front) + 0.15, 0.05), AssetLibrary.WOOD)
	if not spread:
		b.box(Vector3(0.05, 0.0, 0.0), Vector3(0.12, top.distance_to(front) * 0.9, 0.12), SAIL)
	b.transform = Transform3D.IDENTITY
	if spread:
		var low: Vector3 = front.lerp(back, 0.5)
		_cloth(b, top, middle, low, back)
		b.team = true
		_cloth(b, middle, front, front, low)
		b.team = false


## Tuch ist von beiden Seiten zu sehen.
static func _cloth(b: MeshBuilder, c0: Vector3, c1: Vector3, c2: Vector3, c3: Vector3) -> void:
	b.quad(c0, c1, c2, c3, SAIL)
	b.quad(c3, c2, c1, c0, SAIL)


## Rohbau auf der Helling: Kiel, dann Spanten, dann Planken.
static func _unfinished(b: MeshBuilder, stage: int) -> void:
	var shape: Shape = _shape(b.style)
	b.box(Vector3(0.0, -0.24, 0.0), Vector3(0.12, 0.12, shape.length * 0.92), AssetLibrary.WOOD)
	for z: float in [-0.8, 0.0, 0.8]:
		b.box(Vector3(0.0, -0.38, z), Vector3(1.2, 0.12, 0.12), AssetLibrary.WOOD_LIGHT)
	if stage == 3:
		_hull(b, shape)
	elif stage == 2:
		for i: int in SECTIONS + 1:
			var rib: Vector3 = _rib(shape, float(i) / SECTIONS)
			for side: float in [-1.0, 1.0]:
				b.transform = Transform3D(Basis(Vector3.BACK, -side * 0.35), Vector3(side * rib.x * 0.72, (rib.y - 0.28) * 0.5, rib.z))
				b.box(Vector3.ZERO, Vector3(0.07, rib.y + 0.28, 0.07), AssetLibrary.WOOD_LIGHT)
	b.transform = Transform3D.IDENTITY


## Ein Stück Steg von einer Einheit Länge entlang Z; oben bei y = 0.
static func _pier(b: MeshBuilder) -> void:
	for i: int in 4:
		b.box(Vector3(0.0, -0.04, -0.375 + 0.25 * i), Vector3(0.80, 0.06, 0.21), AssetLibrary.WOOD_LIGHT)
	for x: float in [-0.36, 0.36]:
		b.box(Vector3(x, -0.45, 0.0), Vector3(0.10, 0.95, 0.10), AssetLibrary.WOOD)


static func _harbor(b: MeshBuilder, base: AssetLibrary) -> void:
	base._house(b, Vector3(2.3, 1.15, 1.5), 1.0, AssetLibrary.ROOF, false)
	b.box(Vector3(-1.45, 1.35, 0.55), Vector3(0.14, 2.7, 0.14), AssetLibrary.WOOD)
	b.box(Vector3(-1.45, 2.6, 1.05), Vector3(0.12, 0.12, 1.5), AssetLibrary.WOOD_LIGHT)
	b.box(Vector3(-1.45, 2.05, 1.7), Vector3(0.03, 1.05, 0.03), ROPE)
	b.box(Vector3(-1.45, 1.45, 1.7), Vector3(0.34, 0.28, 0.34), AssetLibrary.WOOD_LIGHT)
	base._crates(b, Vector3(1.5, 0.0, 0.35))


static func _shipyard(b: MeshBuilder, base: AssetLibrary) -> void:
	base._house(b, Vector3(1.9, 1.05, 1.45), 0.95, AssetLibrary.WOOD_LIGHT, false)
	base._log_pile(b, Vector3(1.35, 0.0, -0.2), 3)
	# Vor dem Haus lehnen Spanten für das nächste Schiff.
	for i: int in 4:
		for side: float in [-1.0, 1.0]:
			b.transform = Transform3D(Basis(Vector3.BACK, side * 0.45), Vector3(-1.4 + side * 0.24, 0.36, -0.35 + 0.32 * i))
			b.box(Vector3.ZERO, Vector3(0.07, 0.75, 0.07), AssetLibrary.WOOD_LIGHT)
	b.transform = Transform3D.IDENTITY
	b.box(Vector3(-1.4, 0.06, 0.13), Vector3(0.12, 0.12, 1.5), AssetLibrary.WOOD)
