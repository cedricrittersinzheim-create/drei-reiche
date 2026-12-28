class_name IntHeap
extends RefCounted
## Kleinste-zuerst-Warteschlange für Wegsuchen. Kosten und Knoten teilen sich
## eine Zahl; bei gleichen Kosten gewinnt der kleinere Knoten, damit jede
## Suche auf jeder Plattform gleich verläuft.

const NODE_BITS: int = 24
const NODE_MASK: int = (1 << NODE_BITS) - 1

var _items: PackedInt64Array = PackedInt64Array()


func is_empty() -> bool:
	return _items.is_empty()


func push(cost: int, node: int) -> void:
	var item: int = cost << NODE_BITS | node
	var at: int = _items.size()
	_items.append(item)
	while at > 0:
		var parent: int = (at - 1) >> 1
		if _items[parent] <= item:
			break
		_items[at] = _items[parent]
		at = parent
	_items[at] = item


## Liefert x = Kosten, y = Knoten.
func pop() -> Vector2i:
	var top: int = _items[0]
	var last: int = _items[_items.size() - 1]
	_items.resize(_items.size() - 1)
	var size: int = _items.size()
	if size > 0:
		var at: int = 0
		while true:
			var child: int = at * 2 + 1
			if child >= size:
				break
			if child + 1 < size and _items[child + 1] < _items[child]:
				child += 1
			if _items[child] >= last:
				break
			_items[at] = _items[child]
			at = child
		_items[at] = last
	return Vector2i(top >> NODE_BITS, top & NODE_MASK)
