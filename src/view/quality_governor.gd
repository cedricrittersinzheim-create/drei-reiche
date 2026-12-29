class_name QualityGovernor
extends Node
## Hält das Spiel auf schwächeren Rechnern bei 60 Bildern je Sekunde, indem
## es die Bildqualität stufenweise senkt. Die Simulation bleibt unberührt.

const MINIMUM_FPS: float = 55.0
const WARMUP_SECONDS: float = 4.0
const WINDOW_SECONDS: float = 2.0
## Je Stufe: 3D-Auflösung, Kantenglättung, Größe der Schattenkarte (0 = aus).
const LEVELS: Array[Array] = [
	[1.0, Viewport.MSAA_4X, 4096],
	[1.0, Viewport.MSAA_2X, 2048],
	[0.85, Viewport.MSAA_DISABLED, 2048],
	[0.7, Viewport.MSAA_DISABLED, 1024],
	[0.55, Viewport.MSAA_DISABLED, 0],
]

## Ohne Schatten rechnet der Browser-Renderer die Sonne im selben Durchgang wie
## das Umgebungslicht und mischt sie schwächer; gemessen an gleichen Bildern.
const SHADOWLESS_BOOST: float = 3.2

var level: int = 0

var _sun: DirectionalLight3D
var _sun_energy: float
var _warmup: float = WARMUP_SECONDS
var _elapsed: float = 0.0
var _frames: int = 0
var _last_usec: int = 0


func setup(sun: DirectionalLight3D) -> void:
	_sun = sun
	_sun_energy = sun.light_energy
	_last_usec = Time.get_ticks_usec()
	_apply()


static func next_level(current: int, fps: float) -> int:
	return mini(current + 1, LEVELS.size() - 1) if fps < MINIMUM_FPS else current


func _process(_delta: float) -> void:
	# Echte Uhrzeit: Bei sehr niedriger Bildrate begrenzt die Engine delta.
	var now: int = Time.get_ticks_usec()
	var delta: float = (now - _last_usec) / 1000000.0
	_last_usec = now
	# Im Hintergrund drosseln System und Browser die Bildrate absichtlich.
	if not get_window().has_focus():
		_warmup = 1.0
		_elapsed = 0.0
		_frames = 0
		return
	if _warmup > 0.0:
		_warmup -= delta
		return
	_elapsed += delta
	_frames += 1
	if _elapsed < WINDOW_SECONDS:
		return
	var wanted: int = next_level(level, _frames / _elapsed)
	_elapsed = 0.0
	_frames = 0
	if wanted != level:
		level = wanted
		_apply()
		_warmup = 1.0


func _apply() -> void:
	var viewport: Viewport = get_viewport()
	viewport.scaling_3d_scale = LEVELS[level][0]
	viewport.msaa_3d = LEVELS[level][1]
	var shadow_size: int = LEVELS[level][2]
	_sun.shadow_enabled = shadow_size > 0
	var is_dimmed: bool = shadow_size == 0 and RenderingServer.get_current_rendering_method() == "gl_compatibility"
	_sun.light_energy = _sun_energy * (SHADOWLESS_BOOST if is_dimmed else 1.0)
	if shadow_size > 0:
		RenderingServer.directional_shadow_atlas_set_size(shadow_size, true)
