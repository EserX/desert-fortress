extends Node
## Player settings, saved to user://settings.cfg
## (on Linux: ~/.local/share/godot/app_userdata/Desert Fortress/settings.cfg).

signal changed

const PATH := "user://settings.cfg"

var mouse_sensitivity := 1.0  # multiplier, 0.25 .. 3.0
var fov := 75.0
var volume := 0.8             # 0 .. 1
var fullscreen := false
## Graphics quality: 2 high, 1 medium, 0 low (for weaker laptops).
var quality := 2
## What each quality level changes: sun shadows (and how far), anti-aliasing, render scale,
## view distance, and (v2.11) glow round bright lights, low fog in the dune hollows and
## SSAO (soft shadows in corners; Forward+ only); (v2.14) the ground detail is on from Medium
## up (GroundLook.detail_for). "about" is shown under the buttons.
const QUALITY := [
	{"name": "Low", "shadows": false, "shadow_dist": 0.0, "msaa": 0, "scale": 0.75, "far": 450.0,
		"glow": false, "height_fog": false, "ssao": false, "ssao_half": true,
		"about": "No shadows, glow or haze, plain sand, walls, rocks and still water, only a few grains where bullets hit, no smoke, plain rubble, shorter view, lower resolution: for weak laptops."},
	{"name": "Medium", "shadows": true, "shadow_dist": 90.0, "msaa": 0, "scale": 1.0, "far": 650.0,
		"glow": true, "height_fog": true, "ssao": true, "ssao_half": true,
		"about": "Shadows, glow round fires and lamps, haze, soft corners, rippled sand and water, planked walls, weathered rocks, dust, chips and sparks where bullets hit, smoke and embers from fires, rolling dust in storms, rubble per material."},
	{"name": "High", "shadows": true, "shadow_dist": 160.0, "msaa": 2, "scale": 1.0, "far": 900.0,
		"glow": true, "height_fog": true, "ssao": true, "ssao_half": false,
		"about": "Everything on: longer shadows and view, smoother edges, full-detail corner shading, more bits, rubble and bullet marks, thicker smoke and storms."},
]
var hints := true             # first-time hints
var hints_seen: Array = []    # ids of hints already shown
## v2.9.12: show the floating orange ! over the piece the compass guide points to.
var guide_marker := true
## v2.9.13: beep when the compass guide moves on, chime when all is fixed.
var guide_beep := true
## v2.20.3: how much the view shakes (blasts, blows, hard landings, guns): 0 off .. 1 full.
var screen_shake := 1.0


func _ready() -> void:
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
	quality = clampi(int(read_float(cfg, "video", "quality", quality)), 0, 2)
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


func apply() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
	var q: Dictionary = QUALITY[quality]
	var vp := get_viewport()
	if vp:
		vp.msaa_3d = Viewport.MSAA_2X if q.msaa == 2 else Viewport.MSAA_DISABLED
		vp.scaling_3d_scale = q.scale
	if DisplayServer.get_name() != "headless":
		var want := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != want:
			DisplayServer.window_set_mode(want)
	changed.emit()


func set_value(key: String, value: Variant) -> void:
	set(key, value)
	apply()
	save_settings()
