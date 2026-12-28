class_name MilitaryModels
extends RefCounted
## Platzhalter für Militärgebäude, ihre Banner und Soldaten.

const STEEL: Color = Color(0.66, 0.69, 0.74, 0.0)
const GOLD: Color = Color(0.95, 0.74, 0.25, 0.0)
const LEATHER: Color = Color(0.45, 0.30, 0.18, 0.0)
const TEAM: Color = Color(1, 1, 1, 0)
const SLIT: Color = Color(0.10, 0.09, 0.09, 0.0)
## Fuß der Fahnenstange je Gebäude.
const BANNER_FOOT: PackedVector3Array = [
	Vector3(0.0, 1.95, -0.1), Vector3(-0.35, 2.1, -0.15), Vector3(0.0, 3.0, 0.0), Vector3(-0.95, 3.25, -0.6),
]


## Baut das Modell; false, wenn die Kennung hier nicht bekannt ist.
static func build(key: String, b: MeshBuilder, base: AssetLibrary) -> bool:
	match key:
		"house_militaer_1":
			_hut(b, base)
		"house_militaer_2":
			_guardhouse(b, base)
		"house_militaer_3":
			_tower(b, Vector3.ZERO, 0.85, 2.7)
			_door(b, Vector3(0.0, 0.0, 0.84))
			_wall(b, Vector3(0.95, 0.35, 0.35), Vector3(0.7, 0.7, 0.5))
		"house_militaer_4":
			_fortress(b)
		"banner_militaer_1", "banner_militaer_2", "banner_militaer_3", "banner_militaer_4":
			_banner(b, BANNER_FOOT[int(key[16]) - 1])
		"person_soldier_0", "person_soldier_1", "person_soldier_2", "person_soldier_3":
			_soldier(b, base, int(key[15]))
		"pip":
			b.team = true
			b.box(Vector3.ZERO, Vector3(0.10, 0.10, 0.10), TEAM)
			b.team = false
		_:
			return false
	return true


## Hölzerner Ausguck mit Palisade.
static func _hut(b: MeshBuilder, base: AssetLibrary) -> void:
	base._house(b, Vector3(1.05, 1.15, 0.95), 0.55, AssetLibrary.WOOD_LIGHT, false)
	for i: int in 7:
		var angle: float = PI * 0.62 + PI * 0.125 * i * 1.25
		b.cone(Vector3(cos(angle) * 1.0, -0.1, -sin(angle) * 0.85 + 0.1), 0.85, 0.07, 0.0, 5, AssetLibrary.WOOD, AssetLibrary.WOOD_LIGHT)


static func _guardhouse(b: MeshBuilder, base: AssetLibrary) -> void:
	base._house(b, Vector3(1.0, 0.9, 1.0), 0.6, AssetLibrary.ROOF, false)
	_tower(b, Vector3(-0.35, 0.0, -0.15), 0.45, 1.8)
	_wall(b, Vector3(0.75, 0.25, 0.45), Vector3(0.3, 0.5, 0.35))


static func _fortress(b: MeshBuilder) -> void:
	_wall(b, Vector3(0.0, 0.65, 0.0), Vector3(2.2, 1.5, 1.6))
	for corner: Vector3 in [Vector3(-0.95, 0.0, -0.6), Vector3(1.05, 0.0, -0.6), Vector3(-1.1, 0.0, 0.75), Vector3(1.1, 0.0, 0.75)]:
		_tower(b, corner, 0.46, 2.9 if corner.x < 0.0 and corner.z < 0.0 else 1.9)
	b.roof(Vector3(0.1, 1.45, -0.1), Vector3(1.3, 0.75, 1.0), AssetLibrary.ROOF, AssetLibrary.PLASTER)
	_door(b, Vector3(0.0, 0.0, 0.82))
	b.team = true
	for x: float in [-0.48, 0.48]:
		b.box(Vector3(x, 0.85, 0.83), Vector3(0.24, 0.7, 0.04), TEAM)
	b.team = false


## Runder Steinturm mit Zinnen und Schießscharten.
static func _tower(b: MeshBuilder, at: Vector3, radius: float, height: float) -> void:
	var low: Color = AssetLibrary.STONE * Color(0.85, 0.85, 0.85, 0.0)
	b.cone(at - Vector3(0.0, 0.1, 0.0), 0.35, radius * 1.12, radius * 1.05, 10, low, low)
	b.cone(at, height, radius, radius * 0.86, 10, low, AssetLibrary.STONE)
	b.cone(at + Vector3(0.0, height - 0.12, 0.0), 0.2, radius * 0.88, radius * 1.02, 10, AssetLibrary.STONE, AssetLibrary.STONE)
	for i: int in 8:
		var angle: float = TAU * i / 8.0
		b.box(at + Vector3(cos(angle) * radius * 0.88, height + 0.14, sin(angle) * radius * 0.88), Vector3.ONE * radius * 0.30, AssetLibrary.STONE)
	for i: int in 3:
		var angle: float = PI * 0.25 * (i + 1)
		b.box(at + Vector3(cos(angle) * radius * 0.93, height * 0.62, sin(angle) * radius * 0.93), Vector3(0.09, 0.28, 0.09), SLIT)


static func _wall(b: MeshBuilder, center: Vector3, size: Vector3) -> void:
	b.box(center, size, AssetLibrary.STONE)
	var teeth: int = maxi(1, int(size.x / 0.35))
	for i: int in teeth:
		var x: float = center.x + ((i + 0.5) / teeth - 0.5) * size.x
		for side: float in [-0.5, 0.5]:
			b.box(Vector3(x, center.y + size.y * 0.5 + 0.08, center.z + side * (size.z - 0.12)), Vector3(0.17, 0.18, 0.12), AssetLibrary.STONE)


static func _door(b: MeshBuilder, at: Vector3) -> void:
	b.box(at + Vector3(0.0, 0.42, 0.0), Vector3(0.46, 0.84, 0.12), AssetLibrary.WOOD)
	b.box(at + Vector3(0.0, 0.88, 0.0), Vector3(0.62, 0.12, 0.16), AssetLibrary.STONE)


static func _banner(b: MeshBuilder, foot: Vector3) -> void:
	b.box(foot + Vector3(0.0, 0.30, 0.0), Vector3(0.05, 1.7, 0.05), AssetLibrary.WOOD)
	b.team = true
	b.box(foot + Vector3(0.28, 0.92, 0.0), Vector3(0.52, 0.36, 0.035), TEAM)
	b.team = false


## Rang 0 trägt Leder, danach Stahl, Umhang und goldenen Helmbusch.
static func _soldier(b: MeshBuilder, base: AssetLibrary, rank: int) -> void:
	base._carrier(b)
	var helmet: Color = LEATHER if rank == 0 else STEEL
	b.cone(Vector3(0.0, 0.62, 0.0), 0.10, 0.135, 0.125, 9, helmet, helmet)
	b.cone(Vector3(0.0, 0.72, 0.0), 0.12, 0.125, 0.02, 9, helmet, helmet)
	b.cone(Vector3(0.0, 0.665, 0.0), 0.06, 0.20, 0.17, 9, helmet, helmet)
	if rank >= 1:
		b.cone(Vector3(0.0, 0.36, 0.0), 0.14, 0.155, 0.13, 8, STEEL, STEEL)
	if rank >= 2:
		b.team = true
		b.box(Vector3(0.0, 0.40, -0.16), Vector3(0.28, 0.42, 0.03), TEAM)
		b.team = false
	if rank >= 3:
		b.box(Vector3(0.0, 0.88, -0.02), Vector3(0.04, 0.14, 0.22), GOLD)
	# Schwert in der Rechten, Schild in der Linken
	b.transform = Transform3D(Basis(Vector3.RIGHT, 0.45), Vector3(-0.19, 0.46, 0.17))
	b.box(Vector3(0.0, 0.22, 0.0), Vector3(0.035, 0.42, 0.055), STEEL)
	b.box(Vector3.ZERO, Vector3(0.05, 0.04, 0.16), GOLD if rank >= 2 else LEATHER)
	b.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.18, 0.42, 0.18))
	IndustryModels._shield(b, 0.95)
	b.transform = Transform3D.IDENTITY
