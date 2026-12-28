extends TestCase


func test_quality_drops_only_below_target_and_stops_at_lowest() -> void:
	check_eq(QualityGovernor.next_level(0, 60.0), 0, "60 FPS bleiben unverändert")
	check_eq(QualityGovernor.next_level(0, 40.0), 1, "Zu langsam: eine Stufe tiefer")
	var last: int = QualityGovernor.LEVELS.size() - 1
	check_eq(QualityGovernor.next_level(last, 10.0), last, "Tiefste Stufe ist das Ende")
	for i: int in last:
		check(QualityGovernor.LEVELS[i + 1][0] <= QualityGovernor.LEVELS[i][0], "Auflösung steigt nie")
		check(QualityGovernor.LEVELS[i + 1][2] <= QualityGovernor.LEVELS[i][2], "Schatten steigen nie")
