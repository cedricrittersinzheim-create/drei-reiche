class_name SimRng
extends RefCounted
## Eigener ganzzahliger Zufallsgenerator (Mulberry32).
## Unabhängig von Engine-Version und Plattform, damit Partien reproduzierbar sind.

const MASK: int = 0xFFFFFFFF

var state: int


func _init(seed_value: int = 1) -> void:
	state = seed_value & MASK


## 32-Bit-Multiplikation ohne Überlauf des 64-Bit-Typs.
static func mul32(a: int, b: int) -> int:
	return (a * (b & 0xFFFF) + (((a * (b >> 16)) & 0xFFFF) << 16)) & MASK


static func hash3(a: int, b: int, c: int) -> int:
	var h: int = mul32(a & MASK, 0x9E3779B1) ^ mul32(b & MASK, 0x85EBCA77) ^ mul32(c & MASK, 0xC2B2AE3D)
	h = mul32(h ^ (h >> 15), 0x2C1B3C6D)
	h = mul32(h ^ (h >> 12), 0x297A2D39)
	return h ^ (h >> 15)


func next() -> int:
	state = (state + 0x6D2B79F5) & MASK
	var t: int = state
	t = mul32(t ^ (t >> 15), t | 1)
	t = t ^ ((t + mul32(t ^ (t >> 7), t | 61)) & MASK)
	return (t ^ (t >> 14)) & MASK


## Ganzzahl im Bereich [0, limit).
func below(limit: int) -> int:
	assert(limit > 0)
	return next() % limit


func between(low: int, high: int) -> int:
	return low + below(high - low + 1)


func percent(chance: int) -> bool:
	return below(100) < chance
