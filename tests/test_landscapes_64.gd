extends MapStartChecks


func test_river_and_islands() -> void:
	check_starts(64, [1, 2], WorldMap.Landscape.RIVER)
	check_starts(64, [1, 2], WorldMap.Landscape.ISLANDS)
