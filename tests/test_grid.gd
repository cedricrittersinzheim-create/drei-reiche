extends TestCase


func test_inner_nodes_have_six_distinct_symmetric_neighbors() -> void:
	var grid: HexGrid = HexGrid.new(12, 11)
	for node: int in grid.count:
		var seen: Dictionary[int, bool] = {}
		for dir: int in HexGrid.DIR_COUNT:
			var near: int = grid.neighbor(node, dir)
			if near == HexGrid.NONE:
				continue
			seen[near] = true
			check_eq(grid.neighbor(near, (dir + 3) % 6), node, "Rückweg von %d" % near)
			check_eq(grid.distance(node, near), 1, "Abstand der Nachbarn %d-%d" % [node, near])
		if not grid.is_edge(node):
			check_eq(seen.size(), 6, "Nachbarn von %d" % node)


## Vergleicht die Abstandsformel mit einer echten Breitensuche.
func test_distance_matches_breadth_first_search() -> void:
	var grid: HexGrid = HexGrid.new(15, 14)
	for start: int in [0, 7 * 15 + 7, 6 * 15 + 3, grid.count - 1]:
		var steps: Dictionary[int, int] = {start: 0}
		var open: Array[int] = [start]
		while not open.is_empty():
			var node: int = open.pop_front()
			for dir: int in HexGrid.DIR_COUNT:
				var near: int = grid.neighbor(node, dir)
				if near != HexGrid.NONE and not steps.has(near):
					steps[near] = steps[node] + 1
					open.append(near)
		for node: int in grid.count:
			check_eq(grid.distance(start, node), steps[node], "Abstand %d-%d" % [start, node])


func test_radius_contains_exactly_near_nodes() -> void:
	var grid: HexGrid = HexGrid.new(16, 16)
	for center: int in [8 * 16 + 8, 7 * 16 + 1, 0, grid.count - 1]:
		for radius: int in 6:
			var found: Dictionary[int, bool] = {}
			for node: int in grid.nodes_in_radius(center, radius):
				check(not found.has(node), "Knoten %d doppelt" % node)
				found[node] = true
			for node: int in grid.count:
				check_eq(found.has(node), grid.distance(center, node) <= radius, "Radius %d um %d" % [radius, center])


func test_triangles_around_touch_the_node() -> void:
	var grid: HexGrid = HexGrid.new(9, 9)
	for node: int in grid.count:
		var triangles: PackedInt32Array = grid.triangles_around(node)
		check_eq(triangles.size(), 0 if grid.is_edge(node) else 6, "Anzahl Dreiecke an %d" % node)
		var corners: Dictionary[int, bool] = {}
		for triangle: int in triangles:
			check(grid.triangle_nodes(triangle).has(node), "Dreieck %d berührt %d" % [triangle, node])
			for corner: int in grid.triangle_nodes(triangle):
				corners[corner] = true
		if not triangles.is_empty():
			check_eq(corners.size(), 7, "Dreiecke umschließen %d vollständig" % node)
