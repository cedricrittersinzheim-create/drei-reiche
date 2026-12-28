extends TestCase


func test_heights_terrain_and_objects_are_consistent() -> void:
	var data: GameData = GameData.load_default()
	for seed_value: int in 6:
		var map: WorldMap = MapGenerator.generate(data, seed_value, 64, 2)
		var seen: Dictionary[int, int] = {}
		for triangle: int in map.grid.count * 2:
			seen[map.terrain[triangle]] = seen.get(map.terrain[triangle], 0) + 1
		for node: int in map.grid.count:
			for dir: int in HexGrid.DIR_COUNT:
				var near: int = map.grid.neighbor(node, dir)
				if near != HexGrid.NONE:
					check(absi(map.heights[node] - map.heights[near]) <= 4, "Steigung an %d" % node)
			var under_water: bool = map.heights[node] < data.sea_level
			for triangle: int in map.grid.triangles_around(node):
				if under_water:
					check_eq(map.terrain[triangle], WorldMap.Terrain.WATER, "Unter Wasser")
			if under_water:
				check_eq(map.object_kind[node], WorldMap.Obj.NONE, "Kein Objekt im Wasser")
		for kind: int in [WorldMap.Terrain.MEADOW, WorldMap.Terrain.FOREST, WorldMap.Terrain.MOUNTAIN,
				WorldMap.Terrain.SAND, WorldMap.Terrain.WATER]:
			check(seen.get(kind, 0) > 50, "Karte %d enthält %s" % [seed_value, GameData.TERRAIN_IDS[kind]])
