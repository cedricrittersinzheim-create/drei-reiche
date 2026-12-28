extends SceneTree
## Testläufer: godot --headless --path . -s tests/run_tests.gd [-- Datei [Methode]]
## Beendet sich mit Code 1, wenn ein Test oder die Engine einen Fehler meldet.


class ErrorCounter:
	extends Logger
	var messages: PackedStringArray = PackedStringArray()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_WARNING:
			messages.append("%s:%d %s: %s %s" % [file, line, function, code, rationale])


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var counter: ErrorCounter = ErrorCounter.new()
	OS.add_logger(counter)
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	var file_filter: String = arguments[0] if arguments.size() > 0 else ""
	# Ein Filter, der schon auf die Datei passt, wählt alle ihre Methoden.
	var filter: String = arguments[1] if arguments.size() > 1 and not file_filter.contains(arguments[1]) else ""
	var total: int = 0
	var failed: int = 0
	var checks: int = 0
	var started: int = Time.get_ticks_msec()
	for file: String in DirAccess.get_files_at("res://tests"):
		if not file.begins_with("test_") or not file.ends_with(".gd") or file == "test_case.gd":
			continue
		if not file_filter.is_empty() and file != file_filter + ".gd":
			continue
		var script: GDScript = load("res://tests/" + file)
		if script == null or not script.can_instantiate():
			print("FEHLER  %s lässt sich nicht laden" % file)
			failed += 1
			continue
		for method: Dictionary in script.get_script_method_list():
			var name: String = method["name"]
			if not name.begins_with("test_") or not (filter.is_empty() or name.contains(filter)):
				continue
			total += 1
			var case: TestCase = script.new()
			var errors_before: int = counter.messages.size()
			var before: int = Time.get_ticks_msec()
			@warning_ignore("redundant_await")
			await case.call(name)
			for i: int in range(errors_before, counter.messages.size()):
				case.failures.append("Engine-Fehler: " + counter.messages[i])
			if case.checks == 0:
				case.failures.append("Test enthält keine Prüfung")
			checks += case.checks
			var label: String = "%s.%s" % [file.trim_suffix(".gd"), name]
			if case.failures.is_empty():
				print("ok      %s (%d Prüfungen, %d ms)" % [label, case.checks, Time.get_ticks_msec() - before])
			else:
				failed += 1
				print("FEHLER  %s" % label)
				for failure: String in case.failures.slice(0, 10):
					print("          " + failure)
	print("\n%d Tests, %d Prüfungen, %d fehlgeschlagen, %.1f s" % [
		total, checks, failed, (Time.get_ticks_msec() - started) / 1000.0])
	quit(1 if failed > 0 or total == 0 else 0)
