class_name SoundSettings
extends VBoxContainer
## Zwei Regler für die Lautstärke von Geräuschen und Musik.

var effects: HSlider
var music: HSlider

var _settings: UserSettings


func setup(settings: UserSettings) -> void:
	_settings = settings
	effects = _slider("Geräusche", settings.effects, func(value: float) -> void: _settings.effects = roundi(value))
	music = _slider("Musik", settings.music, func(value: float) -> void: _settings.music = roundi(value))


func _slider(caption: String, value: int, action: Callable) -> HSlider:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	add_child(row)
	var label: Label = UiTheme.label(caption)
	label.custom_minimum_size.x = 150.0
	row.add_child(label)
	var slider: HSlider = HSlider.new()
	slider.max_value = 100.0
	slider.step = 5.0
	slider.value = value
	slider.focus_mode = Control.FOCUS_NONE
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var shown: Label = UiTheme.label("%d %%" % value, 14, UiTheme.PAPER_DIM)
	shown.custom_minimum_size.x = 50.0
	shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(shown)
	slider.value_changed.connect(func(new_value: float) -> void:
		action.call(new_value)
		shown.text = "%d %%" % roundi(new_value)
		_settings.save())
	return slider
