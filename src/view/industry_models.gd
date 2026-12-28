class_name IndustryModels
extends RefCounted
## Platzhalter für Nahrung, Bergbau und Metall: Betriebe, Waren, Berufe,
## Felder, Wild und Fundschilder. Grundformen kommen aus AssetLibrary.

const METAL: Color = Color(0.62, 0.65, 0.70, 0.0)
const GRAIN: Color = Color(0.88, 0.70, 0.30, 0.0)
const EARTH: Color = Color(0.40, 0.29, 0.19, 0.0)
const DARK: Color = Color(0.10, 0.10, 0.11, 0.0)
const PINK: Color = Color(0.90, 0.62, 0.55, 0.0)
const BREAD: Color = Color(0.74, 0.47, 0.22, 0.0)
const BRICK: Color = Color(0.72, 0.36, 0.23, 0.0)
const FUR: Color = Color(0.60, 0.40, 0.23, 0.0)
const SLATE: Color = Color(0.36, 0.39, 0.45, 0.0)
const WATER: Color = Color(0.25, 0.48, 0.62, 0.0)
## Farbe eines Vorkommens auf dem Schild, Reihenfolge wie WorldMap.Deposit.
const DEPOSIT_COLOR: PackedColorArray = [
	Color(0.62, 0.55, 0.45, 0.0), Color(0.12, 0.12, 0.13, 0.0), Color(0.68, 0.33, 0.18, 0.0),
	Color(0.98, 0.78, 0.20, 0.0), Color(0.62, 0.62, 0.64, 0.0),
]


## Baut das Modell; false, wenn die Kennung hier nicht bekannt ist.
static func build(key: String, b: MeshBuilder, base: AssetLibrary) -> bool:
	if key.begins_with("ware_"):
		return _ware(key.trim_prefix("ware_"), b, base)
	if key.begins_with("house_"):
		return _workshop(key.trim_prefix("house_"), b, base)
	if key.begins_with("person_"):
		return _worker(key.trim_prefix("person_"), b, base)
	if key.begins_with("field_"):
		_field(b, int(key[6]))
	elif key.begins_with("sign_"):
		_sign(b, int(key[5]), int(key[7]))
	elif key == "deer":
		_deer(b)
	else:
		return false
	return true


static func _worker(action: String, b: MeshBuilder, base: AssetLibrary) -> bool:
	match action:
		"fish":
			base._person(b, Color(0.24, 0.42, 0.52, 0.0), "")
			b.transform = Transform3D(Basis(Vector3.RIGHT, 0.7), Vector3(0.2, 0.42, 0.1))
			b.box(Vector3(0.0, 0.40, 0.0), Vector3(0.025, 0.95, 0.025), AssetLibrary.WOOD_LIGHT)
			b.transform = Transform3D.IDENTITY
		"hunt":
			base._person(b, Color(0.20, 0.33, 0.16, 0.0), "")
			_bow(b, Vector3(0.22, 0.46, 0.18), 0.5)
		"farm":
			base._person(b, GRAIN, "")
			b.box(Vector3(0.22, 0.46, 0.16), Vector3(0.035, 0.75, 0.035), AssetLibrary.WOOD_LIGHT)
			b.box(Vector3(0.10, 0.80, 0.16), Vector3(0.34, 0.03, 0.06), METAL)
		"mine":
			base._person(b, Color(0.30, 0.28, 0.27, 0.0), "pick")
		"geologist":
			base._person(b, Color(0.55, 0.42, 0.62, 0.0), "hammer")
		_:
			return false
	return true


static func _workshop(id: String, b: MeshBuilder, base: AssetLibrary) -> bool:
	var small: Vector3 = Vector3(1.25, 0.75, 1.05)
	var medium: Vector3 = Vector3(1.9, 1.05, 1.45)
	match id:
		"brunnen":
			b.cone(Vector3.ZERO, 0.48, 0.55, 0.52, 10, AssetLibrary.STONE, AssetLibrary.STONE)
			b.cone(Vector3(0.0, 0.44, 0.0), 0.06, 0.42, 0.42, 10, WATER, WATER)
			for x: float in [-0.55, 0.55]:
				b.box(Vector3(x, 0.62, 0.0), Vector3(0.10, 1.24, 0.10), AssetLibrary.WOOD)
			b.box(Vector3(0.0, 1.02, 0.0), Vector3(1.1, 0.08, 0.08), AssetLibrary.WOOD_LIGHT)
			b.box(Vector3(0.0, 0.76, 0.0), Vector3(0.02, 0.5, 0.02), GRAIN)
			b.roof(Vector3(0.0, 1.22, 0.0), Vector3(1.5, 0.45, 0.95), AssetLibrary.THATCH, AssetLibrary.WOOD)
			_bucket(b, Vector3(0.75, 0.0, 0.45), 1.5)
		"fischer":
			base._house(b, small, 0.65, SLATE, false)
			b.box(Vector3(-1.0, 0.45, 0.2), Vector3(0.05, 0.9, 0.05), AssetLibrary.WOOD)
			b.box(Vector3(-1.0, 0.45, -0.5), Vector3(0.05, 0.9, 0.05), AssetLibrary.WOOD)
			b.box(Vector3(-1.0, 0.85, -0.15), Vector3(0.04, 0.04, 0.8), AssetLibrary.WOOD_LIGHT)
			for i: int in 4:
				b.blob(Vector3(-1.0, 0.68, -0.42 + 0.18 * i), Vector3(0.03, 0.14, 0.05), 1, 0.0, 1, METAL, WATER, false)
		"jaeger":
			base._house(b, small, 0.75, Color(0.30, 0.36, 0.20, 0.0), false)
			b.box(Vector3(-1.0, 0.55, 0.1), Vector3(0.42, 0.42, 0.06), AssetLibrary.THATCH)
			b.box(Vector3(-1.0, 0.55, 0.14), Vector3(0.16, 0.16, 0.03), AssetLibrary.ROOF)
			b.box(Vector3(-1.0, 0.2, 0.06), Vector3(0.05, 0.4, 0.05), AssetLibrary.WOOD)
		"muehle":
			b.cone(Vector3.ZERO, 1.9, 0.82, 0.58, 10, AssetLibrary.STONE, AssetLibrary.PLASTER)
			b.cone(Vector3(0.0, 1.9, 0.0), 0.7, 0.72, 0.0, 10, AssetLibrary.ROOF, AssetLibrary.ROOF)
			b.box(Vector3(0.2, 0.36, 0.74), Vector3(0.34, 0.66, 0.12), AssetLibrary.WOOD)
			for i: int in 4:
				b.transform = Transform3D(Basis(Vector3.BACK, PI * 0.5 * i + 0.4), Vector3(0.0, 1.75, 0.80))
				b.box(Vector3(0.0, 0.62, 0.0), Vector3(0.06, 1.24, 0.05), AssetLibrary.WOOD)
				b.box(Vector3(0.14, 0.72, 0.0), Vector3(0.24, 0.92, 0.02), Color(0.93, 0.88, 0.76, 0.0))
			b.transform = Transform3D.IDENTITY
			_sack(b, Vector3(-0.95, 0.0, 0.35), 1.6)
		"baeckerei":
			base._house(b, medium, 0.95, Color(0.72, 0.42, 0.20, 0.0), false)
			b.blob(Vector3(-1.3, 0.25, 0.2), Vector3(0.42, 0.45, 0.42), 1, 0.05, 3, AssetLibrary.ROOF, BREAD, false)
			b.box(Vector3(-1.3, 0.22, 0.60), Vector3(0.24, 0.24, 0.05), DARK)
		"metzgerei":
			base._house(b, medium, 0.9, Color(0.55, 0.20, 0.17, 0.0), false)
			b.box(Vector3(-1.35, 0.95, 0.2), Vector3(0.06, 0.06, 1.0), AssetLibrary.WOOD)
			for z: float in [-0.25, 0.65]:
				b.box(Vector3(-1.35, 0.48, z), Vector3(0.06, 0.96, 0.06), AssetLibrary.WOOD)
			for i: int in 3:
				b.blob(Vector3(-1.35, 0.72, -0.08 + 0.26 * i), Vector3(0.08, 0.18, 0.08), 1, 0.1, 2, PINK, PINK, false)
		"brauerei":
			base._house(b, medium, 0.95, Color(0.50, 0.33, 0.17, 0.0), false)
			for place: Vector3 in [Vector3(-1.35, 0.0, 0.45), Vector3(-1.35, 0.0, -0.1), Vector3(-1.35, 0.42, 0.18)] as Array[Vector3]:
				_barrel(b, place, 1.8)
		"schweinezucht", "lasttierzucht":
			base._house(b, Vector3(1.7, 0.85, 1.2) if id == "schweinezucht" else medium, 0.8, AssetLibrary.THATCH, false)
			_pen(b, Vector3(-1.45, 0.0, 0.45))
			b.transform = Transform3D(Basis(Vector3.UP, 0.7), Vector3(-1.45, 0.02, 0.45))
			if id == "schweinezucht":
				_pig(b, 1.5)
			else:
				base._donkey(b)
			b.transform = Transform3D.IDENTITY
		"bauernhof":
			base._house(b, Vector3(2.5, 1.2, 1.7), 1.25, AssetLibrary.THATCH, false)
			for place: Vector3 in [Vector3(-1.7, 0.0, 0.2), Vector3(-1.7, 0.0, 0.85), Vector3(-1.7, 0.42, 0.5)] as Array[Vector3]:
				b.box(place + Vector3(0.0, 0.21, 0.0), Vector3(0.6, 0.42, 0.55), GRAIN)
		"eisenschmelze":
			base._house(b, medium, 0.8, SLATE, false)
			b.cone(Vector3(-1.35, 0.0, 0.1), 1.9, 0.48, 0.28, 8, AssetLibrary.STONE, SLATE)
			b.box(Vector3(-1.35, 0.28, 0.52), Vector3(0.28, 0.34, 0.12), Color(0.98, 0.45, 0.12, 0.0))
			_lump(b, Vector3(1.35, 0.0, 0.1), DARK, 2.2)
		"schlosserei":
			base._house(b, medium, 0.9, Color(0.35, 0.42, 0.40, 0.0), false)
			_anvil(b, Vector3(-1.35, 0.0, 0.5))
			b.box(Vector3(1.05, 0.7, 0.3), Vector3(0.05, 0.5, 0.05), AssetLibrary.WOOD_LIGHT)
			b.box(Vector3(1.05, 0.92, 0.3), Vector3(0.08, 0.10, 0.24), METAL)
		"waffenschmiede":
			base._house(b, medium, 0.9, Color(0.40, 0.17, 0.17, 0.0), false)
			_anvil(b, Vector3(-1.35, 0.0, 0.5))
			b.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-0.1, 0.95, 0.80))
			_shield(b, 1.4)
			b.transform = Transform3D.IDENTITY
		"muenzpraegerei":
			base._house(b, medium, 0.9, Color(0.56, 0.46, 0.20, 0.0), false)
			b.box(Vector3(-0.1, 1.0, 0.80), Vector3(0.34, 0.34, 0.05), Color(0.98, 0.78, 0.20, 0.0))
			base._crates(b, Vector3(-1.35, 0.0, 0.2))
		"koehlerei":
			base._house(b, small, 0.6, Color(0.33, 0.27, 0.22, 0.0), false)
			b.blob(Vector3(-1.05, 0.1, 0.35), Vector3(0.52, 0.55, 0.52), 1, 0.12, 9, DARK, EARTH, false)
			b.box(Vector3(-1.05, 0.14, 0.85), Vector3(0.16, 0.16, 0.06), Color(0.98, 0.45, 0.12, 0.0))
			base._log_pile(b, Vector3(1.0, 0.0, -0.1), 2)
		"imkerei":
			base._house(b, small, 0.65, GRAIN, false)
			for i: int in 3:
				var hive: Vector3 = Vector3(-1.05, 0.0, -0.35 + 0.45 * i)
				b.box(hive + Vector3(0.0, 0.14, 0.0), Vector3(0.34, 0.06, 0.34), AssetLibrary.WOOD)
				b.cone(hive + Vector3(0.0, 0.17, 0.0), 0.20, 0.16, 0.15, 9, GRAIN, AssetLibrary.THATCH)
				b.cone(hive + Vector3(0.0, 0.37, 0.0), 0.16, 0.15, 0.03, 9, AssetLibrary.THATCH, GRAIN)
				b.box(hive + Vector3(0.0, 0.22, 0.15), Vector3(0.06, 0.05, 0.03), DARK)
		"ziegelei":
			base._house(b, medium, 0.85, BRICK, false)
			b.cone(Vector3(-1.4, 0.0, -0.1), 0.9, 0.46, 0.30, 8, BRICK, AssetLibrary.CLAY)
			b.box(Vector3(-1.4, 0.18, 0.32), Vector3(0.24, 0.30, 0.10), Color(0.98, 0.45, 0.12, 0.0))
			for i: int in 6:
				b.box(Vector3(1.25 + 0.18 * (i % 2), 0.06 + 0.11 * (i / 2), 0.35), Vector3(0.16, 0.10, 0.34), BRICK * Color(1.0 - 0.05 * (i % 3), 1.0, 1.0, 0.0))
		"dattelhain":
			base._house(b, Vector3(1.3, 0.8, 1.0), 0.6, Color(0.42, 0.52, 0.22, 0.0), false)
			for place: Vector3 in [Vector3(-1.25, 0.0, 0.45), Vector3(-1.05, 0.0, -0.55), Vector3(1.15, 0.0, -0.45)] as Array[Vector3]:
				b.transform = Transform3D(Basis(Vector3.UP, place.x).scaled(Vector3.ONE * 0.72), place)
				palm(b, false)
			b.transform = Transform3D.IDENTITY
			_dates(b, Vector3(0.95, 0.0, 0.55), 2.2)
		"kohlemine", "eisenmine", "goldmine", "granitmine":
			base._mine(b)
			var kind: int = ["kohlemine", "eisenmine", "goldmine", "granitmine"].find(id) + 1
			_lump(b, Vector3(0.85, 0.0, 0.75), DEPOSIT_COLOR[kind], 2.0)
			b.box(Vector3(-0.8, 0.16, 0.85), Vector3(0.34, 0.22, 0.44), AssetLibrary.WOOD_LIGHT)
		_:
			return false
	return true


static func _ware(id: String, b: MeshBuilder, base: AssetLibrary) -> bool:
	match id:
		"wasser":
			_bucket(b, Vector3.ZERO, 1.0)
		"getreide":
			for i: int in 3:
				b.transform = Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0.18, 0.05 + 0.08 * (i / 2), -0.07 + 0.14 * (i % 2)))
				b.cone(Vector3.ZERO, 0.36, 0.05, 0.075, 6, GRAIN, Color(0.96, 0.82, 0.45, 0.0))
			b.transform = Transform3D.IDENTITY
		"mehl":
			_sack(b, Vector3.ZERO, 1.0)
		"brot":
			for z: float in [-0.08, 0.08]:
				b.blob(Vector3(0.0, 0.06, z), Vector3(0.16, 0.075, 0.075), 1, 0.05, 4, BREAD, Color(0.88, 0.64, 0.34, 0.0), false)
		"honig":
			b.cone(Vector3.ZERO, 0.16, 0.08, 0.10, 8, Color(0.62, 0.38, 0.20, 0.0), Color(0.72, 0.46, 0.24, 0.0))
			b.cone(Vector3(0.0, 0.155, 0.0), 0.03, 0.095, 0.07, 8, Color(0.98, 0.72, 0.18, 0.0), Color(1.0, 0.82, 0.30, 0.0))
		"met":
			_barrel(b, Vector3.ZERO, 0.72)
			b.cone(Vector3(0.0, 0.165, 0.0), 0.03, 0.068, 0.068, 8, Color(0.98, 0.76, 0.28, 0.0), Color(1.0, 0.86, 0.45, 0.0))
		"ziegel":
			for i: int in 4:
				b.box(Vector3(-0.09 + 0.18 * (i % 2), 0.045 + 0.085 * (i / 2), 0.0), Vector3(0.165, 0.08, 0.22), BRICK * Color(1.0 - 0.06 * (i % 3), 1.0, 1.0, 0.0))
		"datteln":
			_dates(b, Vector3.ZERO, 1.0)
		"schwein":
			_pig(b, 0.75)
		"fleisch":
			b.blob(Vector3(-0.03, 0.08, 0.0), Vector3(0.14, 0.09, 0.10), 1, 0.12, 6, Color(0.62, 0.22, 0.18, 0.0), Color(0.80, 0.38, 0.30, 0.0), false)
			b.box(Vector3(0.16, 0.08, 0.0), Vector3(0.13, 0.04, 0.04), Color(0.94, 0.90, 0.80, 0.0))
		"eisenerz":
			base._heap(b, Color(0.42, 0.20, 0.12, 0.0), Color(0.72, 0.42, 0.28, 0.0))
		"gold":
			base._heap(b, Color(0.72, 0.50, 0.10, 0.0), Color(1.0, 0.84, 0.32, 0.0))
		"bier":
			_barrel(b, Vector3.ZERO, 0.85)
		"schwert":
			b.box(Vector3(0.05, 0.03, 0.0), Vector3(0.38, 0.03, 0.06), Color(0.82, 0.85, 0.90, 0.0))
			b.box(Vector3(-0.15, 0.03, 0.0), Vector3(0.04, 0.05, 0.18), Color(0.80, 0.62, 0.24, 0.0))
			b.box(Vector3(-0.22, 0.03, 0.0), Vector3(0.12, 0.04, 0.04), AssetLibrary.WOOD)
		"schild":
			_shield(b, 0.8)
		"muenzen":
			for i: int in 7:
				var angle: float = 2.4 * i
				b.cone(Vector3(cos(angle), 0.0, sin(angle)) * 0.035 * i, 0.04 + 0.02 * (7 - i), 0.05, 0.05, 7, Color(0.85, 0.62, 0.15, 0.0), Color(1.0, 0.84, 0.32, 0.0))
		"axt":
			_handle(b)
			b.box(Vector3(0.14, 0.03, 0.05), Vector3(0.12, 0.03, 0.14), METAL)
		"beil":
			_handle(b)
			b.box(Vector3(0.10, 0.03, 0.06), Vector3(0.20, 0.03, 0.16), METAL)
		"saege":
			b.box(Vector3(0.05, 0.05, 0.0), Vector3(0.34, 0.10, 0.02), METAL)
			b.box(Vector3(-0.17, 0.05, 0.0), Vector3(0.10, 0.12, 0.04), AssetLibrary.WOOD)
		"spitzhacke":
			_handle(b)
			b.box(Vector3(0.17, 0.03, 0.0), Vector3(0.05, 0.04, 0.34), METAL)
		"schaufel":
			_handle(b)
			b.box(Vector3(0.20, 0.03, 0.0), Vector3(0.16, 0.03, 0.14), METAL)
		"hammer":
			_handle(b)
			b.box(Vector3(0.17, 0.05, 0.0), Vector3(0.08, 0.09, 0.19), METAL)
		"angel":
			_handle(b)
			b.box(Vector3(0.18, 0.02, 0.10), Vector3(0.015, 0.015, 0.22), Color(0.92, 0.90, 0.84, 0.0))
			b.box(Vector3(0.18, 0.04, 0.21), Vector3(0.05, 0.05, 0.05), AssetLibrary.ROOF)
		"sense":
			_handle(b)
			b.transform = Transform3D(Basis(Vector3.UP, 0.35), Vector3(0.17, 0.03, 0.12))
			b.box(Vector3.ZERO, Vector3(0.05, 0.02, 0.30), METAL)
			b.transform = Transform3D.IDENTITY
		"bogen":
			b.transform = Transform3D(Basis(Vector3.BACK, PI * 0.5) * Basis(Vector3.UP, PI * 0.5), Vector3(0.0, 0.03, 0.0))
			_bow(b, Vector3.ZERO, 0.42)
			b.transform = Transform3D.IDENTITY
		"zange":
			for side: float in [-1.0, 1.0]:
				b.transform = Transform3D(Basis(Vector3.UP, side * 0.22), Vector3(0.0, 0.03 + 0.012 * side, 0.0))
				b.box(Vector3.ZERO, Vector3(0.40, 0.024, 0.04), METAL)
			b.transform = Transform3D.IDENTITY
		"nudelholz":
			b.transform = Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0.0, 0.05, 0.0))
			b.cone(Vector3(0.0, -0.13, 0.0), 0.26, 0.05, 0.05, 8, GRAIN, GRAIN)
			b.cone(Vector3(0.0, -0.21, 0.0), 0.42, 0.02, 0.02, 6, AssetLibrary.WOOD, AssetLibrary.WOOD)
			b.transform = Transform3D.IDENTITY
		_:
			return false
	return true


## Korb voller Datteln.
static func _dates(b: MeshBuilder, at: Vector3, size: float) -> void:
	b.cone(at, 0.10 * size, 0.11 * size, 0.15 * size, 8, AssetLibrary.WOOD_LIGHT, AssetLibrary.THATCH)
	for i: int in 6:
		var angle: float = 1.05 * i
		var place: Vector3 = Vector3(cos(angle) * 0.07, 0.11, sin(angle) * 0.07) * size
		b.blob(at + place, Vector3(0.045, 0.035, 0.035) * size, 0, 0.0, 1, Color(0.36, 0.17, 0.08, 0.0), Color(0.60, 0.31, 0.14, 0.0), false)


## Palme mit gebogenem Stamm und hängenden Wedeln.
static func palm(b: MeshBuilder, far: bool) -> void:
	var bark: Color = Color(0.52, 0.38, 0.24, 0.0)
	var pieces: int = 2 if far else 6
	var top: Vector3 = Vector3.ZERO
	for i: int in pieces:
		var low: float = float(i) / pieces
		var high: float = float(i + 1) / pieces
		var from: Vector3 = Vector3(low * low * 0.35, low * 2.15, 0.0)
		top = Vector3(high * high * 0.35, high * 2.15, 0.0)
		b.cone(from.lerp(top, 0.0) - Vector3(0.0, 0.03, 0.0), (top - from).y + 0.05, 0.12 - 0.04 * low, 0.10 - 0.04 * high, 5 if far else 7, bark * Color(0.85, 0.85, 0.85, 0.0), bark)
	var fronds: int = 5 if far else 9
	for i: int in fronds:
		var angle: float = TAU * i / fronds
		var out: Vector3 = Vector3(cos(angle), 0.0, sin(angle))
		var side: Vector3 = Vector3(-sin(angle), 0.0, cos(angle)) * (0.22 if far else 0.15)
		var lift: float = 0.18 if i % 2 == 0 else 0.38
		var middle: Vector3 = top + out * 0.55 + Vector3(0.0, lift, 0.0)
		var tip: Vector3 = top + out * 1.12 + Vector3(0.0, lift - 0.55, 0.0)
		var dark: Color = Color(0.26, 0.42, 0.16, 0.45)
		var light: Color = Color(0.55, 0.68, 0.28, 0.9)
		for flip: float in [-1.0, 1.0]:
			var edge: Vector3 = side * flip
			var corners: PackedVector3Array = PackedVector3Array([top, middle + edge, middle, top, middle, middle + edge, middle, middle + edge, tip, middle, tip, middle + edge])
			for corner: Vector3 in corners:
				b.vertex(corner, Vector3.UP, dark if corner == top else light)
	if not far:
		b.blob(top + Vector3(0.0, -0.06, 0.0), Vector3(0.15, 0.13, 0.15), 1, 0.2, 4, Color(0.55, 0.28, 0.12, 0.3), Color(0.85, 0.52, 0.20, 0.3), false)


static func _handle(b: MeshBuilder) -> void:
	b.box(Vector3(0.0, 0.03, 0.0), Vector3(0.40, 0.035, 0.035), AssetLibrary.WOOD_LIGHT)


static func _bow(b: MeshBuilder, at: Vector3, length: float) -> void:
	for i: int in 5:
		var t: float = i / 4.0 - 0.5
		b.box(at + Vector3(0.0, t * length, 0.10 - t * t * 0.36), Vector3(0.03, length * 0.26, 0.035), AssetLibrary.WOOD)
	b.box(at, Vector3(0.01, length, 0.01), Color(0.92, 0.90, 0.84, 0.0))


static func _bucket(b: MeshBuilder, at: Vector3, size: float) -> void:
	b.cone(at, 0.17 * size, 0.09 * size, 0.12 * size, 8, AssetLibrary.WOOD, AssetLibrary.WOOD_LIGHT)
	b.cone(at + Vector3(0.0, 0.17, 0.0) * size, 0.008 * size, 0.10 * size, 0.10 * size, 8, WATER, WATER)


static func _sack(b: MeshBuilder, at: Vector3, size: float) -> void:
	var cloth: Color = Color(0.90, 0.85, 0.74, 0.0)
	b.blob(at + Vector3(0.0, 0.10, 0.0) * size, Vector3(0.13, 0.12, 0.11) * size, 1, 0.08, 3, cloth * Color(0.8, 0.8, 0.8, 0.0), cloth, false)
	b.cone(at + Vector3(0.0, 0.19, 0.0) * size, 0.07 * size, 0.035 * size, 0.06 * size, 6, cloth, cloth)


static func _barrel(b: MeshBuilder, at: Vector3, size: float) -> void:
	b.cone(at, 0.12 * size, 0.09 * size, 0.115 * size, 9, AssetLibrary.WOOD, AssetLibrary.WOOD_LIGHT)
	b.cone(at + Vector3(0.0, 0.12, 0.0) * size, 0.12 * size, 0.115 * size, 0.09 * size, 9, AssetLibrary.WOOD_LIGHT, AssetLibrary.WOOD)
	b.cone(at + Vector3(0.0, 0.105, 0.0) * size, 0.03 * size, 0.122 * size, 0.122 * size, 9, METAL, METAL)


static func _shield(b: MeshBuilder, size: float) -> void:
	b.cone(Vector3.ZERO, 0.035 * size, 0.20 * size, 0.19 * size, 10, METAL, METAL)
	b.team = true
	b.cone(Vector3(0.0, 0.034, 0.0) * size, 0.015 * size, 0.155 * size, 0.15 * size, 10, Color(1, 1, 1, 0), Color(1, 1, 1, 0))
	b.team = false
	b.blob(Vector3(0.0, 0.05, 0.0) * size, Vector3(0.05, 0.035, 0.05) * size, 1, 0.0, 1, METAL, METAL, false)


static func _pig(b: MeshBuilder, size: float) -> void:
	b.blob(Vector3(0.0, 0.17, 0.0) * size, Vector3(0.21, 0.12, 0.12) * size, 1, 0.0, 2, PINK, PINK, false)
	b.blob(Vector3(0.22, 0.20, 0.0) * size, Vector3(0.09, 0.08, 0.08) * size, 1, 0.0, 2, PINK, PINK, false)
	b.box(Vector3(0.31, 0.19, 0.0) * size, Vector3(0.05, 0.06, 0.07) * size, Color(0.80, 0.48, 0.43, 0.0))
	for x: float in [-0.12, 0.12]:
		for z: float in [-0.07, 0.07]:
			b.box(Vector3(x, 0.04, z) * size, Vector3(0.05, 0.10, 0.05) * size, PINK)


static func _pen(b: MeshBuilder, at: Vector3) -> void:
	for x: float in [-0.5, 0.5]:
		for z: float in [-0.5, 0.5]:
			b.box(at + Vector3(x, 0.22, z), Vector3(0.07, 0.44, 0.07), AssetLibrary.WOOD)
		b.box(at + Vector3(x, 0.32, 0.0), Vector3(0.04, 0.05, 1.0), AssetLibrary.WOOD_LIGHT)
	for z: float in [-0.5, 0.5]:
		b.box(at + Vector3(0.0, 0.32, z), Vector3(1.0, 0.05, 0.04), AssetLibrary.WOOD_LIGHT)


static func _anvil(b: MeshBuilder, at: Vector3) -> void:
	b.cone(at, 0.28, 0.17, 0.15, 8, AssetLibrary.WOOD, AssetLibrary.WOOD_LIGHT)
	b.box(at + Vector3(0.0, 0.33, 0.0), Vector3(0.16, 0.12, 0.14), SLATE)
	b.box(at + Vector3(0.03, 0.42, 0.0), Vector3(0.40, 0.09, 0.18), SLATE)


static func _lump(b: MeshBuilder, at: Vector3, color: Color, size: float) -> void:
	var low: Color = color * Color(0.7, 0.7, 0.7, 0.0)
	b.blob(at + Vector3(-0.07, 0.05, 0.0) * size, Vector3(0.13, 0.11, 0.12) * size, 1, 0.4, 5, low, color, true)
	b.blob(at + Vector3(0.09, 0.04, 0.04) * size, Vector3(0.11, 0.09, 0.10) * size, 1, 0.4, 8, low, color, true)


## Acker, 0 = frisch gesät bis 3 = reif.
static func _field(b: MeshBuilder, stage: int) -> void:
	b.blob(Vector3(0.0, -0.05, 0.0), Vector3(0.80, 0.12, 0.72), 1, 0.08, 11, EARTH * Color(0.8, 0.8, 0.8, 0.0), EARTH, false)
	if stage == 0:
		for i: int in 5:
			b.box(Vector3(0.0, 0.07, -0.44 + 0.22 * i), Vector3(1.15 - 0.16 * absf(i - 2.0), 0.05, 0.08), EARTH * Color(1.25, 1.25, 1.25, 0.0))
		return
	var low: Color = Color(0.36, 0.48, 0.17, 0.0).lerp(Color(0.72, 0.55, 0.22, 0.0), (stage - 1) * 0.5)
	var high: Color = Color(0.56, 0.68, 0.26, 0.6).lerp(Color(0.97, 0.80, 0.36, 0.8), (stage - 1) * 0.5)
	for i: int in 45:
		var root: Vector3 = Vector3(-0.56 + 0.14 * (i % 9), 0.02, -0.44 + 0.22 * (i / 9)) + Vector3(0.03 * (i % 4), 0.0, 0.025 * (i % 3))
		if Vector2(root.x, root.z).length() > 0.68:
			continue
		var height: float = 0.16 * stage + 0.03 * (i % 3)
		var tip: Vector3 = root + Vector3(0.05, height, 0.02)
		for side: Vector3 in [Vector3(0.05, 0.0, 0.0), Vector3(0.0, 0.0, 0.05)] as Array[Vector3]:
			for corners: Array in [[root - side, tip, root + side], [root + side, tip, root - side]]:
				for corner: Vector3 in corners:
					b.vertex(corner, Vector3.UP, high if corner == tip else low)


## Pfahl mit Tafel; je reicher der Fund, desto mehr Brocken liegen davor.
static func _sign(b: MeshBuilder, kind: int, level: int) -> void:
	b.box(Vector3(0.0, 0.32, 0.0), Vector3(0.06, 0.72, 0.06), AssetLibrary.WOOD)
	b.box(Vector3(0.0, 0.62, 0.04), Vector3(0.46, 0.30, 0.04), AssetLibrary.WOOD_LIGHT)
	if level == 0:
		for angle: float in [0.55, -0.55]:
			b.transform = Transform3D(Basis(Vector3.BACK, angle), Vector3(0.0, 0.62, 0.07))
			b.box(Vector3.ZERO, Vector3(0.36, 0.05, 0.02), Color(0.45, 0.20, 0.14, 0.0))
		b.transform = Transform3D.IDENTITY
		return
	b.box(Vector3(0.0, 0.62, 0.07), Vector3(0.36, 0.20, 0.03), DEPOSIT_COLOR[kind])
	for i: int in level:
		_lump(b, Vector3(-0.28 + 0.28 * i, 0.0, 0.26), DEPOSIT_COLOR[kind], 0.85)


## Reh mit Blick in Richtung +Z.
static func _deer(b: MeshBuilder) -> void:
	for x: float in [-0.07, 0.07]:
		for z: float in [-0.20, 0.18]:
			b.box(Vector3(x, 0.17, z), Vector3(0.045, 0.36, 0.05), FUR)
	b.blob(Vector3(0.0, 0.43, 0.0), Vector3(0.13, 0.13, 0.30), 1, 0.0, 2, Color(0.78, 0.62, 0.42, 0.0), FUR, false)
	b.box(Vector3(0.0, 0.60, 0.27), Vector3(0.08, 0.30, 0.10), FUR)
	b.box(Vector3(0.0, 0.76, 0.35), Vector3(0.09, 0.10, 0.20), FUR)
	b.box(Vector3(0.0, 0.47, -0.30), Vector3(0.06, 0.09, 0.04), Color(0.95, 0.92, 0.86, 0.0))
	for x: float in [-0.05, 0.05]:
		b.box(Vector3(x * 1.4, 0.94, 0.28), Vector3(0.02, 0.26, 0.02), AssetLibrary.WOOD_LIGHT)
		b.box(Vector3(x * 2.0, 0.98, 0.32), Vector3(0.02, 0.02, 0.12), AssetLibrary.WOOD_LIGHT)
