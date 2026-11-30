extends Node
## Day/night cycle. Day (06:00-20:00) lasts DAY_SECONDS of real time and
## night (20:00-06:00) lasts NIGHT_SECONDS. Drives the sun, moon, sky, fog
## and ambient light, and announces dusk/night/dawn for the future wave system.

signal hour_changed(day: int, hour: int)
signal dusk_started(day: int)   # 18:30: warning before night
signal night_started(day: int)  # 20:00
signal day_started(day: int)    # 06:00

const DAY_SECONDS := 600.0
const NIGHT_SECONDS := 240.0
const SUNRISE := 6.0
const SUNSET := 20.0
const DUSK_WARNING := 18.5

## Look keyframes: hour -> sky top, horizon, sun colour, sun energy, ambient, fog colour, haze.
## v2.11: more stops (pink dawn, golden hour, blue hour), a deeper midday blue and
## a darker night sky; "haze" (0..1) is how thick the low fog in the dune hollows is.
const KEYS := [
	[0.0, Color(0.012, 0.018, 0.05), Color(0.05, 0.07, 0.14), Color(0.6, 0.7, 1.0), 0.0, 0.14, Color(0.06, 0.08, 0.15), 0.55],
	[4.5, Color(0.015, 0.02, 0.06), Color(0.07, 0.08, 0.16), Color(0.6, 0.7, 1.0), 0.0, 0.14, Color(0.08, 0.09, 0.17), 0.8],
	[5.5, Color(0.07, 0.09, 0.22), Color(0.48, 0.32, 0.38), Color(1.0, 0.5, 0.35), 0.0, 0.2, Color(0.36, 0.28, 0.34), 1.0],
	[6.2, Color(0.2, 0.3, 0.52), Color(1.0, 0.58, 0.36), Color(1.0, 0.56, 0.32), 0.5, 0.28, Color(0.82, 0.56, 0.42), 1.0],
	[7.5, Color(0.22, 0.42, 0.74), Color(0.96, 0.8, 0.64), Color(1.0, 0.82, 0.62), 0.85, 0.32, Color(0.9, 0.76, 0.62), 0.55],
	[10.0, Color(0.16, 0.4, 0.78), Color(0.82, 0.8, 0.74), Color(1.0, 0.94, 0.82), 1.0, 0.34, Color(0.86, 0.8, 0.7), 0.2],
	[13.0, Color(0.14, 0.38, 0.8), Color(0.8, 0.8, 0.76), Color(1.0, 0.96, 0.88), 1.05, 0.35, Color(0.86, 0.8, 0.7), 0.12],
	[16.5, Color(0.17, 0.4, 0.76), Color(0.88, 0.78, 0.64), Color(1.0, 0.9, 0.72), 0.98, 0.34, Color(0.9, 0.78, 0.62), 0.2],
	[18.3, Color(0.24, 0.38, 0.66), Color(1.0, 0.7, 0.42), Color(1.0, 0.72, 0.42), 0.85, 0.31, Color(0.94, 0.66, 0.44), 0.35],
	[19.5, Color(0.2, 0.18, 0.4), Color(1.0, 0.42, 0.2), Color(1.0, 0.42, 0.2), 0.45, 0.27, Color(0.72, 0.38, 0.28), 0.5],
	[20.3, Color(0.06, 0.07, 0.2), Color(0.32, 0.18, 0.26), Color(0.6, 0.7, 1.0), 0.0, 0.18, Color(0.16, 0.12, 0.2), 0.55],
	[21.5, Color(0.02, 0.03, 0.09), Color(0.08, 0.09, 0.18), Color(0.6, 0.7, 1.0), 0.0, 0.14, Color(0.08, 0.09, 0.17), 0.55],
	[24.0, Color(0.012, 0.018, 0.05), Color(0.05, 0.07, 0.14), Color(0.6, 0.7, 1.0), 0.0, 0.14, Color(0.06, 0.08, 0.15), 0.55],
]
## v2.11: moonlight and the blue night ambient.
const MOON_ENERGY := 0.42
const NIGHT_AMBIENT := Color(0.32, 0.42, 0.72)
## Low fog that gathers in the dune hollows (height fog, Medium quality and up).
const HAZE_TOP := 7.0        # world height where it starts (the flat base is at 2 m)
const HAZE_DENSITY := 0.05   # extra density per metre below HAZE_TOP at haze 1.0

var day := 1
var hour := 9.0            # 0..24
var time_scale := 1.0      # for testing / debugging
## Cloud cover 0..1 (rain, v1.19): a greyer sky and a weaker sun. Set by weather.gd.
var overcast := 0.0
## v2.3: a sandstorm's strength (0..1, set by events.gd): the sky and fog turn
## sandy brown and the sun dims.
var dust := 0.0
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var stars: MultiMeshInstance3D
var _star_mat: StandardMaterial3D
## The moon's disc in the sky (v2.11) and its halo, moved with the camera like the stars.
var moon_disc: MeshInstance3D
var _moon_mat: ShaderMaterial
## Height fog in the hollows (v2.11), switched by apply_quality.
var height_fog := true
var _last_hour := -1
var _dusk_fired := false


func setup(sun_light: DirectionalLight3D, moon_light: DirectionalLight3D, environment: Environment, sky: ProceduralSkyMaterial) -> void:
	sun = sun_light
	moon = moon_light
	env = environment
	sky_mat = sky
	_build_stars()
	_build_moon()
	_apply()


## v2.22.2: SSAO only where it draws (Forward+); asking for it on Compatibility
## only printed a warning each time the preset changed.
static func ssao_for(q: Dictionary, method: String) -> bool:
	return bool(q.get("ssao", false)) and method == "forward_plus"


## Graphics quality (v2.11): glow round bright lights, height fog and SSAO
## (SSAO only draws on Forward+; gl_compatibility ignores it). Low turns all off.
func apply_quality(q: Dictionary) -> void:
	if env == null:
		return
	env.glow_enabled = bool(q.get("glow", false))
	env.ssao_enabled = ssao_for(q, str(RenderingServer.get_current_rendering_method()))
	height_fog = bool(q.get("height_fog", false))
	var half := bool(q.get("ssao_half", true))
	var ssao_q := RenderingServer.ENV_SSAO_QUALITY_LOW if half else RenderingServer.ENV_SSAO_QUALITY_MEDIUM
	if bool(q.get("ssao_ultra", false)):  # v2.22.1: Ultra
		ssao_q = RenderingServer.ENV_SSAO_QUALITY_HIGH
	RenderingServer.environment_set_ssao_quality(ssao_q, half, 0.5, 2, 50.0, 300.0)
	_apply()


## A round, softly lit moon with a faint halo: one quad with a small shader
## (unshaded, no fog), facing the camera.
func _build_moon() -> void:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
uniform float strength = 0.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p) * 4.0;
	float disc = 1.0 - smoothstep(0.92, 1.0, r);
	// A few darker 'seas' so it reads as the moon, not a lamp.
	float seas = 0.18 * smoothstep(0.42, 0.0, length(p * 4.0 - vec2(-0.3, 0.25)))
		+ 0.14 * smoothstep(0.34, 0.0, length(p * 4.0 - vec2(0.32, -0.12)))
		+ 0.1 * smoothstep(0.26, 0.0, length(p * 4.0 - vec2(0.05, -0.5)));
	float halo = pow(max(1.0 - length(p), 0.0), 3.0) * 0.35;
	vec3 col = vec3(0.92, 0.95, 1.0) * disc * (1.0 - seas) + vec3(0.45, 0.55, 0.85) * halo * (1.0 - disc);
	ALBEDO = col * strength;
}
"""
	_moon_mat = ShaderMaterial.new()
	_moon_mat.shader = sh
	var quad := QuadMesh.new()
	quad.size = Vector2(220, 220)  # the disc is the middle quarter: ~4 degrees at 800 m (drawn big, like the eye sees it)
	moon_disc = MeshInstance3D.new()
	moon_disc.name = "MoonDisc"
	moon_disc.mesh = quad
	moon_disc.material_override = _moon_mat
	moon_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	moon_disc.extra_cull_margin = 2000.0
	moon_disc.visible = false
	add_child(moon_disc)


## A dome of small unshaded quads that fades in at night and follows the camera.
func _build_stars() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var quad := QuadMesh.new()
	quad.size = Vector2(1.6, 1.6)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = 700
	for i in mm.instance_count:
		# Random direction on the upper hemisphere.
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.05, 1), rng.randf_range(-1, 1)).normalized()
		var pos := dir * 700.0
		var s := rng.randf_range(0.4, 1.3)
		var up := Vector3.UP if absf(dir.y) < 0.98 else Vector3.FORWARD
		var basis := Basis.looking_at(dir, up).scaled(Vector3.ONE * s)
		mm.set_instance_transform(i, Transform3D(basis, pos))
	_star_mat = StandardMaterial3D.new()
	_star_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_star_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_star_mat.disable_fog = true
	_star_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_star_mat.albedo_color = Color(1, 1, 1, 0)
	stars = MultiMeshInstance3D.new()
	stars.name = "Stars"
	stars.multimesh = mm
	stars.material_override = _star_mat
	stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stars.extra_cull_margin = 2000.0
	add_child(stars)


## Jump to a saved time without firing dusk/night/day events.
func restore(saved_day: int, saved_hour: float) -> void:
	day = saved_day
	hour = fposmod(saved_hour, 24.0)
	_dusk_fired = hour >= DUSK_WARNING and hour < SUNSET
	_last_hour = int(hour)
	_apply()


func is_night() -> bool:
	return hour >= SUNSET or hour < SUNRISE


## Game hours that pass per real second right now.
func hours_per_second() -> float:
	if is_night():
		return (24.0 - SUNSET + SUNRISE) / NIGHT_SECONDS
	return (SUNSET - SUNRISE) / DAY_SECONDS


func clock_text() -> String:
	var h := int(hour)
	var m := int((hour - h) * 60.0)
	return "%02d:%02d" % [h, m]


## Real seconds until night starts (0 while it is night).
func seconds_until_night() -> float:
	if is_night():
		return 0.0
	return (SUNSET - hour) / hours_per_second()


func _process(delta: float) -> void:
	var was_night := is_night()
	hour += hours_per_second() * delta * time_scale
	if hour >= 24.0:
		hour -= 24.0
	if not was_night and is_night():
		night_started.emit(day)
	elif was_night and not is_night():
		day += 1
		_dusk_fired = false
		day_started.emit(day)
	if not _dusk_fired and hour >= DUSK_WARNING and hour < SUNSET:
		_dusk_fired = true
		dusk_started.emit(day)
	if int(hour) != _last_hour:
		_last_hour = int(hour)
		hour_changed.emit(day, _last_hour)
	_apply()


func _apply() -> void:
	if sun == null:
		return
	# Interpolate the look keyframes.
	var a: Array = KEYS[0]
	var b: Array = KEYS[1]
	for i in KEYS.size() - 1:
		if hour >= KEYS[i][0] and hour <= KEYS[i + 1][0]:
			a = KEYS[i]
			b = KEYS[i + 1]
			break
	var t := inverse_lerp(a[0], b[0], hour)
	sky_mat.sky_top_color = (a[1] as Color).lerp(b[1], t)
	sky_mat.sky_horizon_color = (a[2] as Color).lerp(b[2], t)
	sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
	sky_mat.ground_bottom_color = sky_mat.sky_horizon_color.darkened(0.5)
	sun.light_color = (a[3] as Color).lerp(b[3], t)
	sun.light_energy = lerpf(a[4], b[4], t)
	env.ambient_light_energy = lerpf(a[5], b[5], t)
	env.fog_light_color = (a[6] as Color).lerp(b[6], t)
	var haze := lerpf(a[7], b[7], t)
	if overcast > 0.0:
		var grey := Color(0.45, 0.47, 0.5)
		sky_mat.sky_top_color = sky_mat.sky_top_color.lerp(grey * sky_mat.sky_top_color.get_luminance() * 2.0, overcast * 0.8)
		sky_mat.sky_horizon_color = sky_mat.sky_horizon_color.lerp(grey, overcast * 0.6)
		sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
		sun.light_energy *= 1.0 - overcast * 0.6
		env.fog_light_color = env.fog_light_color.lerp(grey, overcast * 0.6)
	if dust > 0.0:
		var sand := Color(0.72, 0.55, 0.36) * clampf(sun.light_energy, 0.25, 1.0)
		sky_mat.sky_top_color = sky_mat.sky_top_color.lerp(sand * 0.8, dust * 0.9)
		sky_mat.sky_horizon_color = sky_mat.sky_horizon_color.lerp(sand, dust * 0.95)
		sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
		sun.light_energy *= 1.0 - dust * 0.55
		env.fog_light_color = env.fog_light_color.lerp(sand, dust * 0.9)

	# Sun arc: rises in the east (+X), peaks at ~70 degrees, sets in the west.
	var day_frac := (hour - SUNRISE) / (SUNSET - SUNRISE)
	var elevation := sin(day_frac * PI) * 70.0
	sun.rotation_degrees = Vector3(-elevation, 90.0 - day_frac * 180.0, 0.0)
	sun.visible = elevation > -2.0 and sun.light_energy > 0.01

	# Moon: opposite arc, soft blue light, no shadows.
	var night_len := 24.0 - SUNSET + SUNRISE
	var night_frac := fposmod(hour - SUNSET, 24.0) / night_len
	var moon_elev := sin(clampf(night_frac, 0.0, 1.0) * PI) * 55.0
	moon.rotation_degrees = Vector3(-maxf(moon_elev, 5.0), 90.0 - night_frac * 180.0, 0.0)
	var moon_strength := clampf(moon_elev / 15.0, 0.0, 1.0) if is_night() else 0.0
	moon.light_energy = MOON_ENERGY * moon_strength * (1.0 - overcast * 0.7) * (1.0 - dust * 0.6)
	moon.visible = moon_strength > 0.01

	# Night: part of the ambient light is a cool moonlit blue, so shapes stay
	# readable while the sky itself goes dark.
	var night := 1.0 - clampf(sun.light_energy / 0.3, 0.0, 1.0) if sun.visible else 1.0
	env.ambient_light_color = NIGHT_AMBIENT
	env.ambient_light_sky_contribution = 1.0 - 0.5 * night

	# Low haze in the dune hollows: thickest at dawn, thin at midday, more in
	# rain or a sandstorm.
	env.fog_height = HAZE_TOP
	var haze_amt := clampf(haze + overcast * 0.4 + dust * 0.8, 0.0, 1.5)
	env.fog_height_density = HAZE_DENSITY * haze_amt if height_fog else 0.0

	# Stars fade in after sunset and out before sunrise.
	var dark := 1.0 - clampf(sky_mat.sky_top_color.get_luminance() / 0.12, 0.0, 1.0)
	_star_mat.albedo_color.a = dark * 0.9
	stars.visible = dark > 0.01
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam:
		stars.global_position = cam.global_position
	# The moon's disc sits where its light comes from (+Z of the light).
	if moon_disc:
		var mdir := moon.global_transform.basis.z.normalized() if moon.is_inside_tree() else Vector3.UP
		var show := is_night() and moon_elev > -1.0 and dark > 0.05
		moon_disc.visible = show
		if show:
			_moon_mat.set_shader_parameter("strength", dark * clampf((moon_elev + 1.0) / 4.0, 0.0, 1.0) * (1.0 - overcast * 0.8) * (1.0 - dust * 0.9))
			var origin := cam.global_position if cam else Vector3.ZERO
			moon_disc.global_position = origin + mdir * 800.0
