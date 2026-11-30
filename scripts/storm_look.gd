extends Node3D
## v2.20.2: the sandstorm you can see blowing. Three layers that follow you round,
## all moving with the storm's wind (events.gd sets `wind` and `strength`):
## - "Streaks": thin streaks of sand flying past (the pre-v2.20.2 look; on every level),
## - "Clouds": big soft billows of dust rolling by, so the air itself moves (Medium and up),
## - "Skim": sand snaking along the ground round your feet (Medium and up).
## The layers fade in and out with the storm instead of popping on. Medium uses
## about 60% of the particles of High.

const STREAKS := 700
const CLOUDS := [0, 26, 44]   # by quality (Low, Medium, High)
const SKIM := [0, 160, 280]
## The storm is drawn from this strength up (lighter, the fog does the work).
const SHOW_FROM := 0.15

var wind := Vector3(-1, 0, 0)   # the way the sand blows (flat, unit length)
var strength := 0.0
var quality := -1               # -1: read Settings (tests set it)

var streaks: CPUParticles3D
var clouds: CPUParticles3D
var skim: CPUParticles3D
var _cloud_mat: StandardMaterial3D
var _skim_mat: StandardMaterial3D
var _streak_mat: StandardMaterial3D
var _q := -2                    # quality the layers were last set up for


func _ready() -> void:
	name = "Sandstorm"
	top_level = true
	streaks = _make_streaks()
	clouds = _make_clouds()
	skim = _make_skim()
	for p in [streaks, clouds, skim]:
		add_child(p)


func level() -> int:
	if quality >= 0:
		return quality
	var s := get_node_or_null("/root/Settings")
	return int(s.fx_level()) if s else 2


## Sets how strong the storm is (0..1): turns layers on and off and fades them.
func set_strength(s: float) -> void:
	strength = clampf(s, 0.0, 1.0)
	var q := clampi(level(), 0, 2)
	if q != _q:
		_q = q
		if CLOUDS[q] > 0:
			clouds.amount = CLOUDS[q]
			skim.amount = SKIM[q]
	var on := strength > SHOW_FROM
	# Ease in: thin at the edge of the storm, thick in the middle of it.
	var k := clampf((strength - SHOW_FROM) / (1.0 - SHOW_FROM), 0.0, 1.0)
	_set_on(streaks, on)
	_set_on(clouds, on and CLOUDS[q] > 0)
	_set_on(skim, on and SKIM[q] > 0)
	clouds.visible = CLOUDS[q] > 0
	skim.visible = SKIM[q] > 0
	_streak_mat.albedo_color.a = lerpf(0.25, 0.55, k)
	_cloud_mat.albedo_color.a = lerpf(0.2, 0.62, k)
	_skim_mat.albedo_color.a = lerpf(0.2, 0.7, k)


func _set_on(p: CPUParticles3D, on: bool) -> void:
	if p.emitting != on:
		p.emitting = on


## True if any layer is blowing.
func blowing() -> bool:
	return streaks.emitting or clouds.emitting or skim.emitting


## Keeps the layers round the player (upwind of them, so the sand blows past),
## every frame while the storm shows (events.gd calls it).
func follow(at: Vector3) -> void:
	var w := wind
	w.y = 0.0
	if w.length_squared() < 0.01:
		w = Vector3(-1, 0, 0)
	w = w.normalized()
	streaks.direction = w
	streaks.global_position = at + Vector3(0, 1.5, 0) - w * 12.0
	clouds.direction = (w + Vector3(0, 0.04, 0)).normalized()
	clouds.global_position = at + Vector3(0, 2.0, 0) - w * 22.0
	skim.direction = w
	skim.global_position = at + Vector3(0, 0.05, 0) - w * 9.0


func _make_streaks() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "Streaks"
	p.amount = STREAKS
	p.lifetime = 1.6
	p.preprocess = 1.6
	p.emitting = false
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(18, 3.5, 18)
	p.spread = 8.0
	p.initial_velocity_min = 12.0
	p.initial_velocity_max = 18.0
	p.gravity = Vector3(0, -0.5, 0)
	var streak := BoxMesh.new()
	streak.size = Vector3(0.03, 0.6, 0.03)
	_streak_mat = StandardMaterial3D.new()
	_streak_mat.albedo_color = Color(0.85, 0.68, 0.45, 0.5)
	_streak_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_streak_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	streak.material = _streak_mat
	p.mesh = streak
	p.particle_flag_align_y = true  # streaks point along the wind
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## Big, slow-turning billows of dust that roll past (soft dots, a few metres wide).
func _make_clouds() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "Clouds"
	p.amount = CLOUDS[2]
	p.lifetime = 3.2
	p.preprocess = 3.2
	p.emitting = false
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(26, 3.0, 26)
	p.spread = 10.0
	p.initial_velocity_min = 9.0
	p.initial_velocity_max = 14.0
	p.gravity = Vector3.ZERO
	p.angle_min = 0.0
	p.angle_max = 360.0
	p.angular_velocity_min = -40.0
	p.angular_velocity_max = 40.0
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.5
	p.scale_amount_curve = _curve(0.6, 1.0, 1.4)
	p.color_ramp = _ramp(0.0, 1.0, 0.0)
	# Each billow its own shade, from dark brown to pale, so they read against the fog.
	var shades := Gradient.new()
	shades.set_color(0, Color(0.62, 0.46, 0.30))
	shades.set_color(1, Color(1.05, 0.95, 0.80))
	p.color_initial_ramp = shades
	_cloud_mat = _soft_mat(Color(0.86, 0.66, 0.44, 0.4))
	var q := QuadMesh.new()
	q.size = Vector2(6.0, 4.5)
	q.material = _cloud_mat
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## Sand snaking along the ground: long, low, fast wisps round your feet.
func _make_skim() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "Skim"
	p.amount = SKIM[2]
	p.lifetime = 1.1
	p.preprocess = 1.1
	p.emitting = false
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(14, 0.25, 14)
	p.spread = 6.0
	p.initial_velocity_min = 8.0
	p.initial_velocity_max = 15.0
	p.gravity = Vector3(0, -0.2, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	p.color_ramp = _ramp(0.0, 1.0, 0.0)
	_skim_mat = StandardMaterial3D.new()
	_skim_mat.albedo_color = Color(0.88, 0.72, 0.50, 0.6)
	_skim_mat.vertex_color_use_as_albedo = true  # the ramp fades each one in and out
	_skim_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_skim_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_skim_mat.disable_receive_shadows = true
	var b := BoxMesh.new()
	b.size = Vector3(0.06, 1.2, 0.04)  # a long wisp, lined up with the wind
	b.material = _skim_mat
	p.mesh = b
	p.particle_flag_align_y = true
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


static func _soft_mat(col: Color) -> StandardMaterial3D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.55))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 32
	t.height = 32
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.albedo_texture = t
	m.vertex_color_use_as_albedo = true  # the ramp fades each one in and out
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.disable_receive_shadows = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _ramp(a0: float, a1: float, a2: float) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, a0))
	g.set_color(1, Color(1, 1, 1, a2))
	g.add_point(0.25, Color(1, 1, 1, a1))
	g.add_point(0.75, Color(1, 1, 1, a1))
	return g


static func _curve(a: float, b: float, c: float) -> Curve:
	var cv := Curve.new()
	cv.max_value = 2.0
	cv.add_point(Vector2(0.0, a))
	cv.add_point(Vector2(0.5, b))
	cv.add_point(Vector2(1.0, c))
	return cv
