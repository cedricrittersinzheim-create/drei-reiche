class_name AssetLibrary
extends RefCounted
## Liefert Meshes zu logischen Kennungen. Liegt unter assets/models eine Datei
## gleichen Namens (.res, .tres, .glb oder .tscn), ersetzt sie den
## prozeduralen Platzhalter, ohne dass Simulation oder Ansicht sich ändern.
## Hinter einem @ steht das Volk, in dessen Stil gebaut wird.

const FOLDER: String = "res://assets/models/"
const WOOD: Color = Color(0.36, 0.23, 0.13, 0.0)
const WOOD_LIGHT: Color = Color(0.62, 0.44, 0.25, 0.0)
const STONE: Color = Color(0.56, 0.53, 0.48, 0.0)
const PLASTER: Color = Color(0.86, 0.78, 0.62, 0.0)
const ROOF: Color = Color(0.63, 0.27, 0.16, 0.0)
const THATCH: Color = Color(0.70, 0.55, 0.28, 0.0)

const CLAY: Color = Color(0.84, 0.66, 0.44, 0.0)
const CLAY_LIGHT: Color = Color(0.93, 0.80, 0.60, 0.0)
const LOG: Color = Color(0.46, 0.31, 0.19, 0.0)
const LOG_DARK: Color = Color(0.37, 0.25, 0.16, 0.0)
const TURF: Color = Color(0.36, 0.43, 0.24, 0.0)

## Grundmaße der Rohbauten je Baugröße, passend zu den fertigen Häusern.
const FRAME_SIZE: Dictionary[int, Vector3] = {
	2: Vector3(1.25, 0.75, 1.05), 3: Vector3(1.9, 1.05, 1.45), 4: Vector3(2.5, 1.35, 1.8),
	5: Vector3(1.1, 0.75, 0.9), 6: Vector3(2.3, 1.15, 1.5),
}

var _cache: Dictionary[String, Mesh] = {}


func mesh(key: String) -> Mesh:
	if not _cache.has(key):
		var parts: PackedStringArray = key.split("@")
		var replacement: Mesh = _load_file(key)
		if replacement == null and parts.size() > 1:
			replacement = _load_file(parts[0])
		_cache[key] = replacement if replacement != null else _placeholder(parts[0], StringName(parts[1]) if parts.size() > 1 else &"")
	return _cache[key]


## Eigenes Modell des Gebäudes, sonst das allgemeine seiner Baugröße.
static func house_key(def: GameData.BuildingDef, people: StringName) -> String:
	if def.work != null or def.storage or def.military != null:
		return styled("house_%s" % def.id, people)
	return styled("ghost_%d" % def.size, people)


static func styled(key: String, people: StringName) -> String:
	return "%s@%s" % [key, people]


static func _swaps(style: StringName) -> Dictionary[Color, Color]:
	var dim: Color = Color(0.85, 0.85, 0.85, 0.0)
	match style:
		&"nebelfjord":
			return {PLASTER: LOG, WOOD_LIGHT: Color(0.55, 0.42, 0.29, 0.0), STONE: Color(0.46, 0.46, 0.47, 0.0), STONE * dim: Color(0.38, 0.38, 0.40, 0.0),
				ROOF: Color(0.38, 0.33, 0.22, 0.0)}
		&"sonnenau":
			return {PLASTER: CLAY_LIGHT, STONE: CLAY, STONE * dim: Color(0.72, 0.54, 0.35, 0.0), WOOD: Color(0.48, 0.32, 0.18, 0.0)}
	return {}


func _load_file(key: String) -> Mesh:
	for extension: String in ["res", "tres", "glb", "tscn"]:
		var path: String = FOLDER + key + "." + extension
		if not ResourceLoader.exists(path):
			continue
		var resource: Resource = load(path)
		if resource is Mesh:
			return resource
		if resource is PackedScene:
			var scene: Node = (resource as PackedScene).instantiate()
			var found: Array[Node] = scene.find_children("*", "MeshInstance3D", true, false)
			if scene is MeshInstance3D:
				found.push_front(scene)
			var result: Mesh = (found[0] as MeshInstance3D).mesh if not found.is_empty() else null
			scene.free()
			return result
	return null


func _placeholder(key: String, style: StringName = &"") -> Mesh:
	var builder: MeshBuilder = MeshBuilder.new()
	builder.style = style
	builder.swap = _swaps(style)
	var far: bool = key.ends_with("_far")
	match key.trim_suffix("_far"):
		"tree_0":
			_fir(builder, far)
		"tree_1":
			_leaf_tree(builder, far, 5, 0.95, Color(0.27, 0.40, 0.16), Color(0.52, 0.66, 0.28), WOOD)
		"tree_2":
			_leaf_tree(builder, far, 3, 0.72, Color(0.42, 0.52, 0.22), Color(0.73, 0.78, 0.38), Color(0.82, 0.80, 0.74, 0.0))
		"tree_3":
			_leaf_tree(builder, far, 4, 0.85, Color(0.62, 0.34, 0.13), Color(0.92, 0.62, 0.24), WOOD)
		"tree_4":
			IndustryModels.palm(builder, far)
		"rock_0":
			_rocks(builder, 1)
		"rock_1":
			_rocks(builder, 2)
		"rock_2":
			_rocks(builder, 3)
		"grass":
			_grass(builder)
		"flowers":
			_flowers(builder)
		"reed":
			_reed(builder)
		"flag":
			_flag(builder)
		"border":
			_border_stone(builder)
		"carrier":
			_carrier(builder)
		"donkey":
			_donkey(builder)
		"smoke":
			_smoke(builder)
		"source":
			_source(builder)
		"sink":
			_sink(builder)
		"ware_staemme":
			_logs(builder)
		"ware_bretter":
			_planks(builder)
		"ware_steine":
			_stone_block(builder)
		"ware_fisch":
			_fish(builder)
		"ware_kohle":
			_heap(builder, Color(0.10, 0.10, 0.11, 0.0), Color(0.24, 0.24, 0.26, 0.0))
		"ware_eisen":
			_bars(builder, Color(0.55, 0.60, 0.68, 0.0))
		"site_2":
			_site(builder, 0.72)
		"site_3":
			_site(builder, 1.05)
		"site_4", "site_6":
			_site(builder, 1.55)
		"site_5":
			_site(builder, 0.80)
		"ghost_2":
			_house(builder, Vector3(1.25, 0.75, 1.05), 0.70, THATCH, false)
		"ghost_3":
			_house(builder, Vector3(1.9, 1.05, 1.45), 0.95, ROOF, false)
		"ghost_4":
			_house(builder, Vector3(2.5, 1.35, 1.8), 1.15, ROOF, true)
		"house_holzfaeller":
			_house(builder, Vector3(1.25, 0.75, 1.05), 0.70, THATCH, false)
			_log_pile(builder, Vector3(-0.95, 0.0, 0.15), 3)
			_chopping_block(builder, Vector3(0.95, 0.0, 0.55))
		"house_foerster":
			_house(builder, Vector3(1.2, 0.75, 1.0), 0.80, Color(0.33, 0.46, 0.22, 0.0), false)
			_seedbed(builder, Vector3(-1.0, 0.0, 0.2))
		"house_steinmetz":
			_house(builder, Vector3(1.2, 0.7, 1.0), 0.60, Color(0.48, 0.47, 0.50, 0.0), false)
			_block_pile(builder, Vector3(-0.98, 0.0, 0.25))
		"house_saegewerk":
			_house(builder, Vector3(1.9, 1.05, 1.45), 0.95, ROOF, false)
			_saw_bench(builder, Vector3(-1.35, 0.0, 0.55))
			_log_pile(builder, Vector3(1.35, 0.0, -0.25), 3)
		"house_lagerhaus":
			_house(builder, Vector3(2.1, 1.25, 1.5), 0.80, WOOD_LIGHT, false)
			_crates(builder, Vector3(-1.4, 0.0, 0.45))
		"house_hauptquartier":
			_headquarters(builder)
		"person_level":
			_person(builder, WOOD, "shovel")
		"person_build":
			_person(builder, Color(0.80, 0.66, 0.30, 0.0), "hammer")
		"person_fell":
			_person(builder, Color(0.62, 0.20, 0.13, 0.0), "axe")
		"person_plant":
			_person(builder, Color(0.25, 0.42, 0.20, 0.0), "shovel")
		"person_quarry":
			_person(builder, Color(0.46, 0.46, 0.50, 0.0), "pick")
		"person_craft":
			_person(builder, Color(0.30, 0.36, 0.48, 0.0), "")
		"ghost_5":
			_mine(builder)
		"ghost_6":
			ShipModels.build("house_hafen", builder, self)
		"frame_2_1", "frame_2_2", "frame_2_3", "frame_3_1", "frame_3_2", "frame_3_3", "frame_4_1", "frame_4_2", "frame_4_3", \
		"frame_5_1", "frame_5_2", "frame_5_3", "frame_6_1", "frame_6_2", "frame_6_3":
			_frame(builder, FRAME_SIZE[int(key[6])], int(key[8]))
		_:
			if not ShipModels.build(key, builder, self) and not IndustryModels.build(key, builder, self) and not MilitaryModels.build(key, builder, self):
				push_error("Unbekannte Modellkennung: " + key)
	return builder.build()


static func _bend(color: Color, amount: float) -> Color:
	return Color(color.r, color.g, color.b, amount)


func _fir(b: MeshBuilder, far: bool) -> void:
	b.cone(Vector3.ZERO, 0.7, 0.13, 0.09, 5, WOOD, WOOD)
	var layers: int = 3 if far else 4
	var sides: int = 6 if far else 11
	for i: int in layers:
		var t: float = float(i) / layers
		var low: Color = _bend(Color(0.16, 0.29, 0.19).lerp(Color(0.21, 0.37, 0.22), t), 0.15 + t * 0.5)
		var high: Color = _bend(Color(0.28, 0.46, 0.27).lerp(Color(0.42, 0.58, 0.32), t), 0.4 + t * 0.6)
		b.cone(Vector3(0.0, 0.42 + t * 2.0, 0.0), 1.15 - t * 0.25 + (0.25 if far else 0.0), 0.88 * (1.0 - t * 0.72), 0.0, sides, low, high)


func _leaf_tree(b: MeshBuilder, far: bool, clumps: int, size: float, low: Color, high: Color, bark: Color) -> void:
	b.cone(Vector3(0.0, -0.05, 0.0), 1.25, 0.14 * size, 0.08, 5 if far else 7, bark, bark)
	low = _bend(low, 0.35)
	high = _bend(high, 0.9)
	if far:
		# Aus der Ferne genügt ein grober Umriss, aber derselbe wie von Nahem.
		b.blob(Vector3(0.0, 1.95, 0.0), Vector3(0.74, 0.72, 0.74) * size, 0, 0.2, 9, low, high, false)
		for i: int in 3:
			var turn: float = TAU * i / 3 + 0.4
			b.blob(Vector3(cos(turn) * 0.45 * size, 1.45, sin(turn) * 0.45 * size), Vector3(0.62, 0.52, 0.62) * size, 0, 0.2, 20 + i, low, high, false)
		return
	b.blob(Vector3(0.0, 1.95, 0.0), Vector3(0.74, 0.72, 0.74) * size, 1, 0.28, 9, low, high, false)
	for i: int in clumps:
		var angle: float = TAU * i / clumps + 0.4
		var center: Vector3 = Vector3(cos(angle) * 0.50, 1.38 + 0.16 * (i % 3), sin(angle) * 0.50)
		b.blob(center * Vector3(size, 1.0, size), Vector3(0.52, 0.44, 0.52) * size, 1, 0.3, 20 + i, low, high, false)


## Rauchballen; die Farbe gibt die Ansicht vor.
func _smoke(b: MeshBuilder) -> void:
	b.team = true
	b.blob(Vector3.ZERO, Vector3.ONE, 1, 0.25, 11, Color(0.80, 0.80, 0.80, 0.0), Color(1.0, 1.0, 1.0, 0.0), false)
	b.team = false


func _rocks(b: MeshBuilder, count: int) -> void:
	var low: Color = Color(0.50, 0.47, 0.45, 0.0)
	var high: Color = Color(0.83, 0.79, 0.72, 0.0)
	b.blob(Vector3(0.0, 0.28, 0.0), Vector3(0.66, 0.60, 0.55), 1, 0.34, 40 + count, low, high, true)
	for i: int in count:
		var angle: float = 2.1 * i + count
		b.blob(Vector3(cos(angle) * 0.62, 0.12, sin(angle) * 0.52), Vector3(0.34, 0.30, 0.30), 1, 0.4, 60 + i * 7 + count, low, high, true)


func _grass(b: MeshBuilder) -> void:
	for i: int in 7:
		var angle: float = 2.4 * i
		var root: Vector3 = Vector3(cos(angle), 0.0, sin(angle)) * 0.055 * i
		var side: Vector3 = Vector3(-sin(angle), 0.0, cos(angle)) * 0.035
		var tip: Vector3 = root * 1.7 + Vector3(0.0, 0.26 + 0.03 * (i % 4), 0.0)
		_blade(b, root - side, root + side, tip, Color(0.33, 0.46, 0.16, 0.0), Color(0.60, 0.71, 0.27, 0.35))


## Halm mit nach oben zeigenden Normalen, damit er wie die Wiese beleuchtet wird.
func _blade(b: MeshBuilder, left: Vector3, right: Vector3, tip: Vector3, low: Color, high: Color) -> void:
	for corners: Array in [[left, tip, right], [right, tip, left]]:
		for corner: Vector3 in corners:
			b.vertex(corner, Vector3.UP, high if corner == tip else low)


func _flowers(b: MeshBuilder) -> void:
	_grass(b)
	var petals: PackedColorArray = PackedColorArray([Color(0.95, 0.80, 0.25), Color(0.92, 0.90, 0.85), Color(0.78, 0.34, 0.38)])
	for i: int in 5:
		var angle: float = 1.9 * i + 0.5
		var place: Vector3 = Vector3(cos(angle) * 0.25, 0.27 + 0.03 * (i % 3), sin(angle) * 0.22)
		b.blob(place, Vector3(0.045, 0.035, 0.045), 0, 0.0, i, _bend(petals[i % 3], 0.3), _bend(petals[i % 3], 0.3), false)


func _reed(b: MeshBuilder) -> void:
	for i: int in 8:
		var angle: float = 2.4 * i
		var root: Vector3 = Vector3(cos(angle), 0.0, sin(angle)) * 0.05 * i
		var tip: Vector3 = root * 1.3 + Vector3(0.0, 0.62 + 0.09 * (i % 3), 0.0)
		_blade(b, root - Vector3(0.03, 0.0, 0.0), root + Vector3(0.03, 0.0, 0.0), tip, Color(0.26, 0.33, 0.13, 0.0), Color(0.55, 0.56, 0.25, 0.7))
		if i % 2 == 0:
			b.box(tip - Vector3(0.0, 0.08, 0.0), Vector3(0.05, 0.17, 0.05), Color(0.33, 0.19, 0.09, 0.6))


func _flag(b: MeshBuilder) -> void:
	b.cone(Vector3(0.0, -0.05, 0.0), 0.14, 0.17, 0.10, 6, STONE, STONE)
	b.cone(Vector3.ZERO, 1.35, 0.035, 0.028, 5, WOOD, WOOD_LIGHT)
	b.team = true
	var cloth: Color = Color(1.0, 1.0, 1.0)
	var steps: int = 4
	for i: int in steps:
		var x0: float = 0.03 + 0.13 * i
		var x1: float = x0 + 0.13
		var z0: float = sin(i * 1.4) * 0.03
		var z1: float = sin((i + 1) * 1.4) * 0.03
		var near: Color = _bend(cloth * (0.92 + 0.08 * (i % 2)), 0.18 * i)
		b.quad(Vector3(x0, 0.95, z0), Vector3(x0, 1.31, z0), Vector3(x1, 1.29, z1), Vector3(x1, 0.97, z1), near)
		b.quad(Vector3(x1, 0.97, z1), Vector3(x1, 1.29, z1), Vector3(x0, 1.31, z0), Vector3(x0, 0.95, z0), near)
	b.team = false


## Figur mit Blick in Richtung +Z, Kittel in Spielerfarbe.
func _carrier(b: MeshBuilder) -> void:
	var skin: Color = Color(0.86, 0.63, 0.46, 0.0)
	var hose: Color = Color(0.33, 0.25, 0.19, 0.0)
	for x: float in [-0.065, 0.065]:
		b.box(Vector3(x, 0.11, 0.0), Vector3(0.09, 0.24, 0.11), hose)
		b.box(Vector3(x, 0.02, 0.03), Vector3(0.10, 0.06, 0.17), WOOD)
	b.team = true
	b.cone(Vector3(0.0, 0.20, 0.0), 0.32, 0.17, 0.11, 8, Color(0.92, 0.92, 0.92, 0.0), Color(1, 1, 1, 0))
	b.team = false
	for x: float in [-0.17, 0.17]:
		b.box(Vector3(x, 0.45, 0.05), Vector3(0.07, 0.08, 0.22), skin)
	b.cone(Vector3(0.0, 0.27, 0.0), 0.05, 0.165, 0.16, 8, WOOD, WOOD)
	b.blob(Vector3(0.0, 0.62, 0.0), Vector3(0.105, 0.115, 0.105), 1, 0.0, 1, skin, skin, false)
	match b.style:
		&"nebelfjord":
			_hat(b, Color(0.45, 0.33, 0.24, 0.0))
			b.box(Vector3(0.0, 0.55, 0.09), Vector3(0.13, 0.10, 0.06), Color(0.72, 0.48, 0.25, 0.0))
		&"sonnenau":
			_hat(b, Color(0.95, 0.92, 0.84, 0.0))
		_:
			_hat(b, THATCH)


## Strohhut, Fellmütze oder gewickeltes Tuch, je nach Volk.
func _hat(b: MeshBuilder, color: Color) -> void:
	match b.style:
		&"nebelfjord":
			b.cone(Vector3(0.0, 0.655, 0.0), 0.08, 0.135, 0.13, 8, color, color)
			b.cone(Vector3(0.0, 0.735, 0.0), 0.07, 0.115, 0.06, 8, color, color)
		&"sonnenau":
			b.cone(Vector3(0.0, 0.655, 0.0), 0.10, 0.125, 0.145, 8, color, color)
			b.cone(Vector3(0.0, 0.755, 0.0), 0.05, 0.13, 0.05, 8, color, color)
			b.box(Vector3(0.0, 0.58, -0.10), Vector3(0.14, 0.20, 0.04), color)
		_:
			b.cone(Vector3(0.0, 0.67, 0.0), 0.05, 0.19, 0.17, 8, color, color)
			b.cone(Vector3(0.0, 0.71, 0.0), 0.10, 0.11, 0.05, 8, color, color)


## Handwerker: Kittel in Spielerfarbe, Hut und Werkzeug je Beruf.
func _person(b: MeshBuilder, hat: Color, tool: String) -> void:
	_carrier(b)
	if b.style == &"nebelfjord" or b.style == &"sonnenau":
		b.transform = Transform3D(Basis.from_scale(Vector3(1.1, 1.02, 1.1)), Vector3.ZERO)
		_hat(b, hat)
		b.transform = Transform3D.IDENTITY
	else:
		b.cone(Vector3(0.0, 0.665, 0.0), 0.055, 0.21, 0.18, 8, hat, hat)
		b.cone(Vector3(0.0, 0.715, 0.0), 0.13, 0.13, 0.06, 8, hat, hat)
	if tool.is_empty():
		return
	var metal: Color = Color(0.62, 0.65, 0.70, 0.0)
	b.box(Vector3(0.22, 0.46, 0.16), Vector3(0.035, 0.62, 0.035), WOOD_LIGHT)
	match tool:
		"axe":
			b.box(Vector3(0.22, 0.72, 0.21), Vector3(0.035, 0.14, 0.13), metal)
		"hammer":
			b.box(Vector3(0.22, 0.76, 0.16), Vector3(0.09, 0.09, 0.19), metal)
		"pick":
			b.box(Vector3(0.22, 0.75, 0.16), Vector3(0.04, 0.05, 0.36), metal)
		"shovel":
			b.box(Vector3(0.22, 0.12, 0.16), Vector3(0.14, 0.17, 0.03), metal)


## Rohbau: 1 Fundament, 2 Fachwerk mit halben Wänden, 3 Wände und Dachstuhl.
func _frame(b: MeshBuilder, size: Vector3, stage: int) -> void:
	b.box(Vector3.ZERO, Vector3(size.x + 0.14, 0.42, size.z + 0.14), STONE)
	if stage == 1:
		return
	for x: float in [-0.5, 0.0, 0.5]:
		for z: float in [-0.5, 0.5]:
			b.box(Vector3(x * size.x, size.y * 0.5 + 0.2, z * size.z), Vector3(0.09, size.y, 0.09), WOOD)
	for z: float in [-0.5, 0.5]:
		b.box(Vector3(0.0, size.y + 0.2, z * size.z), Vector3(size.x + 0.1, 0.09, 0.09), WOOD_LIGHT)
	var wall: float = size.y * (0.45 if stage == 2 else 1.0)
	b.box(Vector3(0.0, wall * 0.5 + 0.2, 0.0), Vector3(size.x * 0.97, wall, size.z * 0.97), PLASTER)
	# Gerüst an der Seite
	for z: float in [-0.35, 0.35]:
		b.box(Vector3(-size.x * 0.5 - 0.32, size.y * 0.5 + 0.2, z * size.z), Vector3(0.06, size.y + 0.5, 0.06), WOOD_LIGHT)
	b.box(Vector3(-size.x * 0.5 - 0.2, size.y * 0.75, 0.0), Vector3(0.34, 0.05, size.z * 0.9), WOOD_LIGHT)
	if stage == 3:
		var rise: float = size.z * 0.42
		for i: int in 4:
			var x: float = (i / 3.0 - 0.5) * size.x
			for side: float in [-1.0, 1.0]:
				var lean: Basis = Basis(Vector3.RIGHT, side * atan2(rise, size.z * 0.5))
				b.transform = Transform3D(lean, Vector3(x, size.y + 0.22 + rise * 0.5, side * size.z * 0.25))
				b.box(Vector3.ZERO, Vector3(0.08, 0.08, Vector2(rise, size.z * 0.5).length()), WOOD)
		b.transform = Transform3D.IDENTITY
		b.box(Vector3(0.0, size.y + 0.22 + rise, 0.0), Vector3(size.x + 0.1, 0.09, 0.09), WOOD_LIGHT)


func _headquarters(b: MeshBuilder) -> void:
	_house(b, Vector3(2.6, 1.55, 1.9), 1.25, ROOF, true)
	_crates(b, Vector3(1.75, 0.0, 0.55))
	# Banner in Spielerfarbe am Turm und über dem Tor
	b.box(Vector3(-1.3, 3.75, 0.2), Vector3(0.06, 1.1, 0.06), WOOD)
	b.team = true
	b.box(Vector3(-0.98, 4.05, 0.2), Vector3(0.60, 0.40, 0.04), Color(1, 1, 1, 0))
	b.box(Vector3(-0.35, 1.05, 1.02), Vector3(0.36, 0.72, 0.04), Color(1, 1, 1, 0))
	b.team = false


func _log_pile(b: MeshBuilder, at: Vector3, rows: int) -> void:
	for row: int in rows:
		for i: int in rows - row:
			var z: float = (i - (rows - row - 1) * 0.5) * 0.21
			b.transform = Transform3D(Basis(Vector3.BACK, PI * 0.5), at + Vector3(0.38, 0.10 + row * 0.18, z))
			b.cone(Vector3.ZERO, 0.76, 0.10, 0.095, 7, WOOD, WOOD_LIGHT)
	b.transform = Transform3D.IDENTITY


func _chopping_block(b: MeshBuilder, at: Vector3) -> void:
	b.cone(at, 0.24, 0.17, 0.16, 8, WOOD, WOOD_LIGHT)
	b.box(at + Vector3(0.03, 0.42, 0.0), Vector3(0.035, 0.40, 0.035), WOOD_LIGHT)
	b.box(at + Vector3(0.03, 0.27, 0.05), Vector3(0.035, 0.12, 0.14), Color(0.62, 0.65, 0.70, 0.0))


func _seedbed(b: MeshBuilder, at: Vector3) -> void:
	b.box(at + Vector3(0.0, 0.03, 0.0), Vector3(0.62, 0.14, 0.95), Color(0.36, 0.26, 0.17, 0.0))
	for i: int in 6:
		var place: Vector3 = at + Vector3(-0.16 + 0.32 * (i % 2), 0.08, -0.32 + 0.32 * (i / 2))
		b.cone(place, 0.28, 0.09, 0.0, 6, Color(0.23, 0.40, 0.20, 0.0), Color(0.42, 0.60, 0.32, 0.4))


func _block_pile(b: MeshBuilder, at: Vector3) -> void:
	var light: Color = Color(0.72, 0.70, 0.66, 0.0)
	for i: int in 3:
		b.box(at + Vector3(0.0, 0.14, -0.36 + 0.36 * i), Vector3(0.42, 0.28, 0.30), light * (1.0 - 0.06 * i))
	b.box(at + Vector3(0.0, 0.40, -0.16), Vector3(0.40, 0.24, 0.30), light)


func _saw_bench(b: MeshBuilder, at: Vector3) -> void:
	for x: float in [-0.35, 0.35]:
		b.box(at + Vector3(x, 0.20, 0.0), Vector3(0.07, 0.40, 0.42), WOOD)
	b.box(at + Vector3(0.0, 0.42, 0.0), Vector3(0.95, 0.06, 0.40), WOOD_LIGHT)
	b.box(at + Vector3(0.05, 0.58, 0.0), Vector3(0.50, 0.26, 0.02), Color(0.62, 0.65, 0.70, 0.0))
	for i: int in 3:
		b.box(at + Vector3(0.05, 0.05 + 0.07 * i, 0.62), Vector3(0.95, 0.05, 0.36), Color(0.80, 0.61, 0.36, 0.0) * (1.0 - 0.06 * i))


func _crates(b: MeshBuilder, at: Vector3) -> void:
	b.box(at + Vector3(0.0, 0.22, 0.0), Vector3(0.46, 0.44, 0.46), WOOD_LIGHT)
	b.box(at + Vector3(0.05, 0.17, 0.50), Vector3(0.36, 0.34, 0.36), WOOD_LIGHT)
	b.box(at + Vector3(0.0, 0.58, 0.0), Vector3(0.32, 0.28, 0.32), WOOD_LIGHT)
	b.box(at + Vector3(0.0, 0.22, 0.0), Vector3(0.49, 0.06, 0.49), WOOD)


func _donkey(b: MeshBuilder) -> void:
	var fur: Color = Color(0.47, 0.41, 0.36, 0.0)
	var light: Color = Color(0.70, 0.64, 0.57, 0.0)
	for x: float in [-0.10, 0.10]:
		for z: float in [-0.24, 0.22]:
			b.box(Vector3(x, 0.15, z), Vector3(0.07, 0.32, 0.08), fur)
	b.blob(Vector3(0.0, 0.42, -0.01), Vector3(0.19, 0.18, 0.38), 1, 0.0, 2, light, fur, false)
	b.box(Vector3(0.0, 0.60, 0.37), Vector3(0.13, 0.32, 0.16), fur)
	b.box(Vector3(0.0, 0.73, 0.50), Vector3(0.14, 0.15, 0.28), fur)
	b.box(Vector3(0.0, 0.71, 0.64), Vector3(0.12, 0.11, 0.08), light)
	for x: float in [-0.05, 0.05]:
		b.box(Vector3(x, 0.90, 0.40), Vector3(0.045, 0.22, 0.05), fur)
	b.box(Vector3(0.0, 0.38, -0.40), Vector3(0.04, 0.26, 0.04), WOOD)
	b.team = true
	b.box(Vector3(0.0, 0.58, -0.02), Vector3(0.36, 0.05, 0.34), Color(1, 1, 1, 0))
	b.team = false


## Testquelle: Kistenstapel mit Wimpel.
func _source(b: MeshBuilder) -> void:
	b.box(Vector3(0.0, 0.20, 0.0), Vector3(0.44, 0.40, 0.44), WOOD_LIGHT)
	b.box(Vector3(0.40, 0.15, 0.10), Vector3(0.30, 0.30, 0.30), WOOD_LIGHT)
	b.box(Vector3(0.04, 0.54, 0.0), Vector3(0.30, 0.28, 0.30), WOOD_LIGHT)
	for y: float in [0.06, 0.34]:
		b.box(Vector3(0.0, y, 0.0), Vector3(0.47, 0.05, 0.47), WOOD)


## Testabnehmer: offener Trog.
func _sink(b: MeshBuilder) -> void:
	b.box(Vector3(0.0, 0.05, 0.0), Vector3(0.80, 0.10, 0.60), WOOD)
	for x: float in [-0.38, 0.38]:
		b.box(Vector3(x, 0.20, 0.0), Vector3(0.06, 0.34, 0.60), WOOD_LIGHT)
	for z: float in [-0.28, 0.28]:
		b.box(Vector3(0.0, 0.20, z), Vector3(0.80, 0.34, 0.06), WOOD_LIGHT)
	b.box(Vector3(0.0, 0.38, 0.0), Vector3(0.86, 0.04, 0.10), STONE)


## Waren: etwa 0,35 Einheiten breit, liegen auf dem Boden, Längsachse X.
func _logs(b: MeshBuilder) -> void:
	b.transform = Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3.ZERO)
	for place: Vector2 in [Vector2(0.055, -0.06), Vector2(0.055, 0.06), Vector2(0.155, 0.0)]:
		b.cone(Vector3(place.x, -0.22, place.y), 0.44, 0.058, 0.055, 7, WOOD, WOOD_LIGHT)
	b.transform = Transform3D.IDENTITY


func _planks(b: MeshBuilder) -> void:
	for i: int in 4:
		b.box(Vector3(0.0, 0.025 + 0.05 * (i / 2), -0.075 + 0.15 * (i % 2)), Vector3(0.46, 0.042, 0.135), Color(0.80, 0.61, 0.36, 0.0) * (1.0 - 0.07 * (i % 3)))


func _stone_block(b: MeshBuilder) -> void:
	b.box(Vector3(-0.09, 0.08, 0.0), Vector3(0.18, 0.16, 0.20), Color(0.72, 0.70, 0.66, 0.0))
	b.box(Vector3(0.10, 0.07, 0.03), Vector3(0.17, 0.14, 0.18), Color(0.64, 0.62, 0.59, 0.0))


func _fish(b: MeshBuilder) -> void:
	for i: int in 2:
		var z: float = -0.07 + 0.14 * i
		b.blob(Vector3(0.0, 0.06, z), Vector3(0.17, 0.055, 0.055), 1, 0.0, 1, Color(0.78, 0.84, 0.88, 0.0), Color(0.36, 0.52, 0.62, 0.0), false)
		b.box(Vector3(-0.19, 0.06, z), Vector3(0.07, 0.10, 0.02), Color(0.36, 0.52, 0.62, 0.0))


func _heap(b: MeshBuilder, low: Color, high: Color) -> void:
	b.blob(Vector3(-0.07, 0.06, 0.0), Vector3(0.13, 0.11, 0.12), 1, 0.4, 5, low, high, true)
	b.blob(Vector3(0.09, 0.05, 0.04), Vector3(0.11, 0.09, 0.10), 1, 0.4, 8, low, high, true)


func _bars(b: MeshBuilder, color: Color) -> void:
	for place: Vector2 in [Vector2(0.035, -0.07), Vector2(0.035, 0.07), Vector2(0.10, 0.0)]:
		b.box(Vector3(0.0, place.x, place.y), Vector3(0.36, 0.06, 0.10), color * (1.15 if place.y == 0.0 else 1.0))


func _border_stone(b: MeshBuilder) -> void:
	b.cone(Vector3(0.0, -0.1, 0.0), 0.48, 0.13, 0.10, 6, STONE * Color(0.8, 0.8, 0.8, 0.0), STONE)
	b.team = true
	b.cone(Vector3(0.0, 0.38, 0.0), 0.13, 0.125, 0.06, 6, Color(1, 1, 1, 0), Color(1, 1, 1, 0))
	b.team = false


## Abgesteckter Bauplatz: Pflöcke, Schnur, aufgeschüttete Erde und Schild.
func _site(b: MeshBuilder, half: float) -> void:
	var earth: Color = Color(0.60, 0.46, 0.31, 0.0)
	b.blob(Vector3(0.0, -0.06, 0.0), Vector3(half * 1.0, 0.13, half * 0.82), 2, 0.22, 3, earth * Color(0.8, 0.8, 0.8, 0.0), earth, false)
	var corners: PackedVector3Array = PackedVector3Array([
		Vector3(-half, 0.0, -half * 0.8), Vector3(half, 0.0, -half * 0.8),
		Vector3(half, 0.0, half * 0.8), Vector3(-half, 0.0, half * 0.8)])
	for i: int in 4:
		var here: Vector3 = corners[i]
		var there: Vector3 = corners[(i + 1) % 4]
		b.cone(here - Vector3(0.0, 0.25, 0.0), 0.75, 0.05, 0.035, 5, WOOD, WOOD_LIGHT)
		var middle: Vector3 = (here + there) * 0.5 + Vector3(0.0, 0.38, 0.0)
		var span: Vector3 = there - here
		b.box(middle, Vector3(maxf(absf(span.x), 0.025), 0.025, maxf(absf(span.z), 0.025)), Color(0.88, 0.80, 0.60, 0.0))
	b.box(Vector3(half * 0.55, 0.30, half * 0.55), Vector3(0.05, 0.6, 0.05), WOOD)
	b.team = true
	b.box(Vector3(half * 0.55, 0.62, half * 0.58), Vector3(0.42, 0.26, 0.04), Color(1, 1, 1, 0))
	b.team = false


func _house(b: MeshBuilder, size: Vector3, roof_height: float, roof_color: Color, tower: bool) -> void:
	match b.style:
		&"nebelfjord":
			_log_house(b, size, roof_height * 1.35, roof_color.lerp(TURF, 0.55), tower)
			return
		&"sonnenau":
			_clay_house(b, size, roof_color, tower)
			return
	b.box(Vector3(0.0, 0.0, 0.0), Vector3(size.x + 0.14, 0.42, size.z + 0.14), STONE)
	b.box(Vector3(0.0, size.y * 0.5 + 0.2, 0.0), size, PLASTER)
	for x: float in [-0.5, 0.0, 0.5]:
		for side: float in [-0.5, 0.5]:
			b.box(Vector3(x * size.x, size.y * 0.5 + 0.2, size.z * side), Vector3(0.09, size.y, 0.07), WOOD)
	_timber_frame(b, size)
	b.shingled_roof(Vector3(0.0, size.y + 0.2, 0.0), Vector3(size.x + 0.36, roof_height, size.z + 0.42), 5, roof_color, PLASTER * Color(0.85, 0.82, 0.78, 0.0), WOOD)
	b.box(Vector3(size.x * 0.25, 0.5, size.z * 0.5 + 0.02), Vector3(0.34, 0.64, 0.08), WOOD)
	b.box(Vector3(size.x * 0.25, 0.845, size.z * 0.5 + 0.03), Vector3(0.44, 0.07, 0.10), WOOD_LIGHT)
	_window(b, Vector3(-size.x * 0.25, size.y * 0.62 + 0.2, size.z * 0.5 + 0.02), WOOD_LIGHT)
	b.box(Vector3(-size.x * 0.28, size.y + roof_height * 0.85, -size.z * 0.18), Vector3(0.24, 0.62, 0.24), STONE)
	b.box(Vector3(-size.x * 0.28, size.y + roof_height * 0.85 + 0.31, -size.z * 0.18), Vector3(0.31, 0.07, 0.31), STONE * Color(0.85, 0.85, 0.85, 0.0))
	if tower:
		b.box(Vector3(-size.x * 0.5, 1.25, 0.2), Vector3(0.95, 2.5, 0.95), STONE)
		b.cone(Vector3(-size.x * 0.5, 2.5, 0.2), 0.95, 0.82, 0.0, 8, roof_color, roof_color)


## Riegel und Streben des Fachwerks an Giebeln und Längsseiten.
static func _timber_frame(b: MeshBuilder, size: Vector3) -> void:
	for side: float in [-0.5, 0.5]:
		b.box(Vector3(0.0, size.y + 0.16, size.z * side), Vector3(size.x + 0.04, 0.09, 0.08), WOOD)
		for z: float in [-0.5, 0.5]:
			b.box(Vector3(size.x * side, size.y * 0.5 + 0.2, size.z * z), Vector3(0.08, size.y, 0.08), WOOD)
		b.box(Vector3(size.x * side, size.y * 0.58 + 0.2, 0.0), Vector3(0.05, 0.07, size.z), WOOD)
		b.box(Vector3(size.x * side, size.y + 0.16, 0.0), Vector3(0.06, 0.09, size.z), WOOD)


## Fenster mit Rahmen, Sprosse und Läden, Blick nach +Z.
static func _window(b: MeshBuilder, center: Vector3, shutter: Color) -> void:
	b.box(center, Vector3(0.30, 0.30, 0.05), WOOD)
	b.box(center + Vector3(0.0, 0.0, 0.02), Vector3(0.23, 0.23, 0.05), Color(0.98, 0.80, 0.45, 0.0))
	b.box(center + Vector3(0.0, 0.0, 0.03), Vector3(0.03, 0.23, 0.05), WOOD)
	for x: float in [-0.21, 0.21]:
		b.box(center + Vector3(x, 0.0, 0.01), Vector3(0.11, 0.31, 0.05), shutter)


## Wo bei einem Betrieb Rauch aufsteigt, in Hauskoordinaten; Vector3.INF = nirgends.
static func smoke_spot(id: StringName, people: StringName) -> Vector3:
	match id:
		&"eisenschmelze":
			return Vector3(-1.35, 1.95, 0.1)
		&"ziegelei":
			return Vector3(-1.4, 0.95, -0.1)
		&"koehlerei":
			return Vector3(-1.05, 0.65, 0.35)
		&"baeckerei", &"metzgerei", &"brauerei", &"schlosserei", &"waffenschmiede", &"muenzpraegerei":
			# Alle stehen auf demselben mittleren Grundriss; der Schornstein hängt vom Baustil ab.
			match people:
				&"nebelfjord":
					return Vector3(-0.53, 2.30, -0.26)
				&"sonnenau":
					return Vector3(-0.42, 1.80, -0.22)
			return Vector3(-0.53, 2.22, -0.26)
	return Vector3.INF


## Blockhaus: waagrechte Stämme, steiles Grasdach mit gekreuzten Giebelbrettern.
func _log_house(b: MeshBuilder, size: Vector3, roof_height: float, roof_color: Color, tower: bool) -> void:
	b.box(Vector3.ZERO, Vector3(size.x + 0.10, 0.34, size.z + 0.10), STONE)
	var layers: int = maxi(3, int(size.y / 0.19))
	var step: float = size.y / layers
	for i: int in layers:
		var y: float = 0.2 + (i + 0.5) * step
		var color: Color = LOG if i % 2 == 0 else LOG_DARK
		b.box(Vector3(0.0, y, 0.0), Vector3(size.x + 0.20 * (i % 2), step * 0.98, size.z), color)
		b.box(Vector3(0.0, y, 0.0), Vector3(size.x * 0.99, step * 0.98, size.z + 0.20 * (1 - i % 2)), color)
	b.shingled_roof(Vector3(0.0, size.y + 0.2, 0.0), Vector3(size.x + 0.42, roof_height, size.z + 0.50), 4, roof_color, LOG, LOG_DARK)
	var half: float = size.z * 0.5 + 0.25
	var length: float = Vector2(half, roof_height).length()
	for x: float in [-size.x * 0.5 - 0.22, size.x * 0.5 + 0.22]:
		for side: float in [-1.0, 1.0]:
			var lean: float = side * atan2(half, roof_height)
			b.transform = Transform3D(Basis(Vector3.RIGHT, -lean), Vector3(x, size.y + 0.2 + roof_height * 0.5, side * half * 0.5))
			b.box(Vector3(0.0, 0.16, 0.0), Vector3(0.06, length + 0.42, 0.10), WOOD_LIGHT)
	b.transform = Transform3D.IDENTITY
	b.box(Vector3(size.x * 0.25, 0.5, size.z * 0.5 + 0.10), Vector3(0.38, 0.66, 0.08), WOOD)
	_window(b, Vector3(-size.x * 0.25, size.y * 0.62 + 0.2, size.z * 0.5 + 0.10), LOG_DARK)
	b.box(Vector3(-size.x * 0.28, size.y + roof_height * 0.75, -size.z * 0.18), Vector3(0.26, 0.60, 0.26), STONE)
	if tower:
		b.box(Vector3(-size.x * 0.5, 1.25, 0.2), Vector3(0.95, 2.5, 0.95), LOG)
		for y: float in [0.6, 1.3, 2.0]:
			b.box(Vector3(-size.x * 0.5, y, 0.2), Vector3(1.05, 0.12, 1.05), LOG_DARK)
		b.cone(Vector3(-size.x * 0.5, 2.5, 0.2), 1.35, 0.80, 0.0, 4, roof_color, roof_color)


## Lehmhaus: flaches Dach mit Brüstung, Balkenköpfen und Sonnensegel.
func _clay_house(b: MeshBuilder, size: Vector3, accent: Color, tower: bool) -> void:
	var top: float = size.y + 0.22
	b.box(Vector3(0.0, top * 0.5 - 0.05, 0.0), Vector3(size.x + 0.08, top + 0.1, size.z + 0.08), CLAY_LIGHT)
	b.box(Vector3(0.0, 0.02, 0.0), Vector3(size.x + 0.16, 0.34, size.z + 0.16), CLAY)
	for x: float in [-0.5, 0.5]:
		b.box(Vector3(x * size.x, top + 0.07, 0.0), Vector3(0.14, 0.24, size.z + 0.20), CLAY)
	for z: float in [-0.5, 0.5]:
		b.box(Vector3(0.0, top + 0.07, z * size.z), Vector3(size.x + 0.20, 0.24, 0.14), CLAY)
	for i: int in 4:
		b.box(Vector3((i / 3.0 - 0.5) * size.x * 0.8, top - 0.16, size.z * 0.5 + 0.12), Vector3(0.07, 0.07, 0.20), WOOD)
	# Aufbau auf dem Dach
	b.box(Vector3(-size.x * 0.22, top + 0.22, -size.z * 0.15), Vector3(size.x * 0.40, 0.46, size.z * 0.48), CLAY_LIGHT)
	b.box(Vector3(-size.x * 0.22, top + 0.46, -size.z * 0.15), Vector3(size.x * 0.46, 0.08, size.z * 0.54), CLAY)
	b.box(Vector3(size.x * 0.25, 0.48, size.z * 0.5 + 0.03), Vector3(0.34, 0.70, 0.08), Color(0.25, 0.17, 0.11, 0.0))
	for x: float in [-0.36, -0.14]:
		b.box(Vector3(size.x * x, size.y * 0.62 + 0.2, size.z * 0.5 + 0.03), Vector3(0.20, 0.32, 0.05), CLAY)
		b.box(Vector3(size.x * x, size.y * 0.62 + 0.2, size.z * 0.5 + 0.045), Vector3(0.13, 0.25, 0.05), Color(0.25, 0.17, 0.11, 0.0))
	# Sonnensegel in der Farbe des Gewerbes
	b.transform = Transform3D(Basis(Vector3.RIGHT, 0.30), Vector3(size.x * 0.25, 1.02, size.z * 0.5 + 0.30))
	b.box(Vector3.ZERO, Vector3(0.72, 0.04, 0.58), accent)
	b.box(Vector3(0.0, 0.025, 0.0), Vector3(0.24, 0.02, 0.58), CLAY_LIGHT)
	b.transform = Transform3D.IDENTITY
	for x: float in [-0.32, 0.32]:
		b.box(Vector3(size.x * 0.25 + x, 0.46, size.z * 0.5 + 0.55), Vector3(0.04, 0.92, 0.04), WOOD)
	if tower:
		b.box(Vector3(-size.x * 0.5, 1.25, 0.2), Vector3(0.95, 2.5, 0.95), CLAY_LIGHT)
		b.box(Vector3(-size.x * 0.5, 2.5, 0.2), Vector3(1.08, 0.16, 1.08), CLAY)
		b.blob(Vector3(-size.x * 0.5, 2.55, 0.2), Vector3(0.46, 0.55, 0.46), 2, 0.0, 1, accent, accent, false)


func _mine(b: MeshBuilder) -> void:
	b.blob(Vector3(0.0, 0.25, -0.35), Vector3(1.0, 0.95, 0.75), 1, 0.25, 71, Color(0.38, 0.35, 0.33, 0.0), Color(0.68, 0.63, 0.57, 0.0), true)
	for x: float in [-0.38, 0.38]:
		b.box(Vector3(x, 0.45, 0.5), Vector3(0.14, 0.95, 0.14), WOOD)
	b.box(Vector3(0.0, 0.95, 0.5), Vector3(1.05, 0.15, 0.2), WOOD_LIGHT)
	b.box(Vector3(0.0, 0.42, 0.44), Vector3(0.62, 0.86, 0.06), Color(0.07, 0.06, 0.06, 0.0))
	b.roof(Vector3(0.0, 1.03, 0.42), Vector3(1.3, 0.35, 0.75), WOOD_LIGHT, WOOD)
