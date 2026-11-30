extends Node
## Player settings, saved to user://settings.cfg
## (on Linux: ~/.local/share/godot/app_userdata/Desert Fortress/settings.cfg).

signal changed

const PATH := "user://settings.cfg"
const FpsCounter = preload("res://scripts/fps_counter.gd")

var mouse_sensitivity := 1.0  # multiplier, 0.25 .. 3.0
var fov := 75.0
var volume := 0.8             # 0 .. 1
var fullscreen := false
## Graphics preset: 0 low (for weaker laptops), 1 medium, 2 high, 3 ultra (v2.22.1).
var quality := 2
## v2.22.1: how sharp the 3D picture is drawn (0.5 .. 1.0 of the window); the HUD and
## menus are always sharp. Picking a preset sets it to the preset's own value.
var render_scale := 1.0
## v2.22.1: small frames-per-second counter in the top right corner.
var show_fps := false
## What each quality level changes: sun shadows (and how far), anti-aliasing, render scale,
## view distance, and (v2.11) glow round bright lights, low fog in the dune hollows and
## SSAO (soft shadows in corners; Forward+ only); (v2.14) the ground detail is on from Medium
## up (GroundLook.detail_for). "about" is shown under the buttons. "fx" (v2.22.1) is the
## level the effects (particles, rubble, smoke, patterns) use: Ultra keeps High's effects
## and spends the rest on shadows, edges and view distance.
const QUALITY := [
	{"name": "Low", "fx": 0, "shadows": false, "shadow_dist": 0.0, "msaa": 0, "scale": 0.75, "far": 450.0,
		"glow": false, "height_fog": false, "ssao": false, "ssao_half": true,
		"about": "No shadows, glow or haze, plain sand, walls, rocks and still water, only a few grains where bullets hit, no smoke, plain rubble, shorter view, lower resolution: for weak laptops."},
	{"name": "Medium", "fx": 1, "shadows": true, "shadow_dist": 90.0, "msaa": 0, "scale": 1.0, "far": 650.0,
		"glow": true, "height_fog": true, "ssao": true, "ssao_half": true,
		"about": "Shadows, glow round fires and lamps, haze, soft corners, rippled sand and water, planked walls, weathered rocks, dust, chips and sparks where bullets hit, smoke and embers from fires, rolling dust in storms, rubble per material."},
	{"name": "High", "fx": 2, "shadows": true, "shadow_dist": 160.0, "msaa": 2, "scale": 1.0, "far": 900.0,
		"glow": true, "height_fog": true, "ssao": true, "ssao_half": false,
		"about": "Everything on: longer shadows and view, smoother edges, full-detail corner shading, more bits, rubble and bullet marks, thicker smoke and storms."},
	{"name": "Ultra", "fx": 2, "shadows": true, "shadow_dist": 260.0, "msaa": 4, "scale": 1.0, "far": 1200.0,
		"glow": true, "height_fog": true, "ssao": true, "ssao_half": false, "ssao_ultra": true,
		"about": "High, plus shadows and view out to the far dunes, the smoothest edges and the finest corner shading: for strong graphics cards."},
]
## v2.22.1: render scale limits (the slider and hand-edited settings files).
const SCALE_MIN := 0.5
const SCALE_MAX := 1.0
var hints := true             # first-time hints
var hints_seen: Array = []    # ids of hints already shown
## v2.9.12: show the floating orange ! over the piece the compass guide points to.
var guide_marker := true
## v2.9.13: beep when the compass guide moves on, chime when all is fixed.
var guide_beep := true
## v2.20.3: how much the view shakes (blasts, blows, hard landings, guns): 0 off .. 1 full.
var screen_shake := 1.0
## v2.22.1: the FPS counter (shown when show_fps is on).
var fps_counter: CanvasLayer


func _ready() -> void:
	fps_counter = FpsCounter.new()
	add_child(fps_counter)
	load_settings()
	apply()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	mouse_sensitivity = clampf(read_float(cfg, "controls", "mouse_sensitivity", mouse_sensitivity), 0.25, 3.0)
	fov = clampf(read_float(cfg, "video", "fov", fov), 60.0, 100.0)
	fullscreen = read_bool(cfg, "video", "fullscreen", fullscreen)
	volume = clampf(read_float(cfg, "audio", "volume", volume), 0.0, 1.0)
	hints = read_bool(cfg, "game", "hints", hints)
	guide_marker = read_bool(cfg, "game", "guide_marker", guide_marker)
	guide_beep = read_bool(cfg, "game", "guide_beep", guide_beep)
	screen_shake = clampf(read_float(cfg, "video", "screen_shake", screen_shake), 0.0, 1.0)
	quality = clampi(int(read_float(cfg, "video", "quality", quality)), 0, QUALITY.size() - 1)
	# Settings from before v2.22.1 have no render scale: use the preset's.
	render_scale = clampf(read_float(cfg, "video", "render_scale", QUALITY[quality].scale), SCALE_MIN, SCALE_MAX)
	show_fps = read_bool(cfg, "video", "show_fps", show_fps)
	var seen: Variant = cfg.get_value("game", "hints_seen", hints_seen)
	hints_seen = seen if seen is Array else []


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("controls", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("video", "fov", fov)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("audio", "volume", volume)
	cfg.set_value("game", "hints", hints)
	cfg.set_value("video", "quality", quality)
	cfg.set_value("game", "hints_seen", hints_seen)
	cfg.set_value("game", "guide_marker", guide_marker)
	cfg.set_value("game", "guide_beep", guide_beep)
	cfg.set_value("video", "screen_shake", screen_shake)
	cfg.set_value("video", "render_scale", render_scale)
	cfg.set_value("video", "show_fps", show_fps)
	cfg.save(PATH)


## A true/false value from the settings file; a missing or hand-edited
## (wrong type) value gives `fallback`.
static func read_bool(cfg: ConfigFile, section: String, key: String, fallback: bool) -> bool:
	var v: Variant = cfg.get_value(section, key, fallback)
	return v if v is bool else fallback


## A number from the settings file; a missing or non-number value gives `fallback`.
static func read_float(cfg: ConfigFile, section: String, key: String, fallback: float) -> float:
	var v: Variant = cfg.get_value(section, key, fallback)
	return float(v) if (v is float or v is int) else fallback


## The effects level (0 Low, 1 Medium, 2 High) for a preset: what the particle, rubble,
## smoke and pattern code reads, so Ultra needs no fourth column anywhere.
static func fx_for(preset: int) -> int:
	return int(QUALITY[clampi(preset, 0, QUALITY.size() - 1)].fx)


## The effects level of the preset in use.
func fx_level() -> int:
	return fx_for(quality)


## v2.22.1: how the lowered resolution is scaled up: AMD FSR 1 (sharper) on Forward+,
## plain bilinear on Compatibility (which has no FSR) or at full scale.
static func upscaler_for(scale: float, method: String) -> int:
	if scale < 0.999 and method == "forward_plus":
		return Viewport.SCALING_3D_MODE_FSR
	return Viewport.SCALING_3D_MODE_BILINEAR


## The renderer in use: "forward_plus", "gl_compatibility" or "mobile".
static func renderer() -> String:
	return str(RenderingServer.get_current_rendering_method())


## Short text for the render scale line in Settings.
func upscaler_name() -> String:
	if render_scale >= 0.999:
		return "full resolution"
	if upscaler_for(render_scale, renderer()) == Viewport.SCALING_3D_MODE_FSR:
		return "FSR upscaling"
	return "plain upscaling"


func apply() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
	quality = clampi(quality, 0, QUALITY.size() - 1)
	render_scale = clampf(render_scale, SCALE_MIN, SCALE_MAX)
	var q: Dictionary = QUALITY[quality]
	var vp := get_viewport()
	if vp:
		match int(q.msaa):
			4: vp.msaa_3d = Viewport.MSAA_4X
			2: vp.msaa_3d = Viewport.MSAA_2X
			_: vp.msaa_3d = Viewport.MSAA_DISABLED
		vp.scaling_3d_mode = upscaler_for(render_scale, renderer()) as Viewport.Scaling3DMode
		vp.fsr_sharpness = 0.2
		vp.scaling_3d_scale = render_scale
	if fps_counter:
		fps_counter.visible = show_fps
	if DisplayServer.get_name() != "headless":
		var want := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != want:
			DisplayServer.window_set_mode(want)
	changed.emit()


func set_value(key: String, value: Variant) -> void:
	set(key, value)
	if key == "quality":  # a preset also sets its own render scale (the slider can change it after)
		render_scale = float(QUALITY[clampi(int(value), 0, QUALITY.size() - 1)].scale)
	apply()
	save_settings()
