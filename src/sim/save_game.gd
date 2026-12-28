class_name SaveGame
extends RefCounted
## Versionierte Spielstände: Kennung, Version, Prüfsumme, komprimierte Daten.

const MAGIC: String = "DREIREICHE"
const VERSION: int = 1
const QUICK_SLOT: String = "schnell"
const AUTO_SLOT: String = "auto"

## Tests lenken den Ordner um, damit sie nie echte Spielstände anfassen.
static var directory: String = "user://spielstaende"


class LoadResult:
	extends RefCounted
	var sim: GameSim = null
	var error: String = ""


static func path_for(slot: String) -> String:
	return "%s/%s.sav" % [directory, slot]


static func exists(slot: String) -> bool:
	return FileAccess.file_exists(path_for(slot))


static func encode(sim: GameSim) -> PackedByteArray:
	var raw: PackedByteArray = var_to_bytes(sim.to_dict())
	return var_to_bytes({
		"magic": MAGIC,
		"version": VERSION,
		"size": raw.size(),
		"sha256": _sha256(raw),
		"payload": raw.compress(FileAccess.COMPRESSION_ZSTD),
	})


static func decode(game_data: GameData, bytes: PackedByteArray) -> LoadResult:
	var result: LoadResult = LoadResult.new()
	# Mindestens Typkennung und Länge; verhindert Fehler bei leeren Dateien.
	if bytes.size() < 8 or bytes.decode_u32(0) != TYPE_DICTIONARY:
		result.error = "Die Datei ist kein Spielstand."
		return result
	var header: Variant = bytes_to_var(bytes)
	if not header is Dictionary or header.get("magic") != MAGIC:
		result.error = "Die Datei ist kein Spielstand."
		return result
	if header["version"] != VERSION:
		result.error = "Spielstand-Version %s wird nicht unterstützt (erwartet %d)." % [header["version"], VERSION]
		return result
	var payload: PackedByteArray = header["payload"]
	var raw: PackedByteArray = payload.decompress(header["size"], FileAccess.COMPRESSION_ZSTD)
	if _sha256(raw) != header["sha256"]:
		result.error = "Der Spielstand ist beschädigt."
		return result
	result.sim = GameSim.from_dict(game_data, bytes_to_var(raw))
	return result


## Schreibt erst eine Zwischendatei, damit ein Abbruch den alten Stand nicht zerstört.
static func save(sim: GameSim, slot: String) -> String:
	DirAccess.make_dir_recursive_absolute(directory)
	var target: String = path_for(slot)
	var file: FileAccess = FileAccess.open(target + ".neu", FileAccess.WRITE)
	if file == null:
		return "Speichern fehlgeschlagen: %s" % error_string(FileAccess.get_open_error())
	file.store_buffer(encode(sim))
	var write_error: int = file.get_error()
	file.close()
	if write_error == OK:
		write_error = DirAccess.rename_absolute(target + ".neu", target)
	return "" if write_error == OK else "Speichern fehlgeschlagen: %s" % error_string(write_error)


static func load_slot(game_data: GameData, slot: String) -> LoadResult:
	if not exists(slot):
		var missing: LoadResult = LoadResult.new()
		missing.error = "Kein Spielstand vorhanden."
		return missing
	return decode(game_data, FileAccess.get_file_as_bytes(path_for(slot)))


static func _sha256(bytes: PackedByteArray) -> PackedByteArray:
	var hashing: HashingContext = HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	if not bytes.is_empty():
		hashing.update(bytes)
	return hashing.finish()
