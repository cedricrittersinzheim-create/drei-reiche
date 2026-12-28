class_name InputSetup
extends RefCounted
## Registriert alle Tastenbelegungen an einer Stelle.

const KEYS: Dictionary[StringName, Array] = {
	&"kamera_links": [KEY_A, KEY_LEFT],
	&"kamera_rechts": [KEY_D, KEY_RIGHT],
	&"kamera_vor": [KEY_W, KEY_UP],
	&"kamera_zurueck": [KEY_S, KEY_DOWN],
	&"kamera_drehen_links": [KEY_Q],
	&"kamera_drehen_rechts": [KEY_E],
	&"kamera_start": [KEY_H],
	&"baumodus": [KEY_SPACE, KEY_B],
	&"werkzeug_flagge": [KEY_F],
	&"werkzeug_strasse": [KEY_R],
	&"werkzeug_geologe": [KEY_G],
	&"warenliste": [KEY_T],
	&"werkzeug_abriss": [KEY_X],
	&"abbrechen": [KEY_ESCAPE],
	&"pause": [KEY_P],
	&"tempo_1": [KEY_1],
	&"tempo_2": [KEY_2],
	&"tempo_4": [KEY_3],
	&"speichern": [KEY_F5],
	&"laden": [KEY_F9],
	&"leistung": [KEY_F3],
	&"entwickler": [KEY_F4],
}


static func register() -> void:
	for action: StringName in KEYS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for key: Key in KEYS[action]:
			var event: InputEventKey = InputEventKey.new()
			event.physical_keycode = key
			InputMap.action_add_event(action, event)
