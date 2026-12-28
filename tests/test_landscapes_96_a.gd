extends MapStartChecks


func test_river() -> void:
	check_starts(96, [2, 3, 4], WorldMap.Landscape.RIVER)
