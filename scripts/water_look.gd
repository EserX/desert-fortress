extends RefCounted
## v2.16.3: how still water looks: the main well, dug wells and the oasis ponds.
## One shader on the same flat meshes as before:
##   - little ripples that drift with the wind (two layers of noise bending the
##     surface normal, so the sun and sky glint off it as it moves)
##   - deep in the middle, lighter and greener in the shallows at the edge
##   - soft caustic light lines wobbling in the shallows (ponds) and a thin
##     ring of pale foam and wet shine where the water meets the bank
##   - a brighter sheen at a glancing angle (fresnel) and a faint glow of its
##     own so it still reads as water at night
## The shape is a disc (`radius`, measured from `centre`, or from the mesh's own
## origin when `use_origin` is on) or a square (`square`: the dug well's box).
## On Low (`detail` 0) it is the old flat glossy colour with no ripples.
##
## And the sprinkler spray: round droplets that fade as they fall, a faint mist
## and little splashes on the ground round it (mist and splashes off on Low).

const SHADER := """shader_type spatial;
render_mode cull_disabled, shadows_disabled;
uniform vec4 deep_col = vec4(0.07, 0.24, 0.33, 1.0);  // sRGB: the maths is done in sRGB on both renderers
uniform vec4 shallow_col = vec4(0.22, 0.5, 0.52, 1.0);
uniform vec2 centre = vec2(0.0);
uniform float use_origin = 1.0;
uniform float radius = 1.0;
uniform float square = 0.0;
uniform float foam = 1.0;  // foam ring and caustics (ponds); the wells are too dark down there
uniform float detail = 1.0;
uniform float ripple = 1.0;  // ripple strength
uniform float spec = 0.5;  // how much sun and sky it reflects (the shafts are dim)
uniform vec2 wind = vec2(0.35, 0.18);
varying vec3 w_pos;
varying vec2 c_xz;

float wl_hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}
float wl_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(wl_hash(i), wl_hash(i + vec2(1.0, 0.0)), u.x),
		mix(wl_hash(i + vec2(0.0, 1.0)), wl_hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
// The water's height field: two layers drifting different ways.
float wl_height(vec2 p, float t) {
	return wl_noise(p * 2.2 + wind * t) * 0.6 + wl_noise(p * 5.3 - wind.yx * t * 1.7 + 11.0) * 0.4;
}
vec3 wl_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	c_xz = use_origin > 0.5 ? MODEL_MATRIX[3].xz : centre;
}

void fragment() {
	vec2 d = w_pos.xz - c_xz;
	float r = square > 0.5 ? max(abs(d.x), abs(d.y)) : length(d);
	float edge = clamp(r / max(radius, 0.01), 0.0, 1.0);  // 0 middle, 1 bank
	// sRGB maths on both renderers, converted at the end (like the ground).
	vec3 col = mix(deep_col.rgb, shallow_col.rgb, smoothstep(0.35, 1.0, edge));
	float rough = 0.12;
	vec3 n_w = vec3(0.0, 1.0, 0.0);
	float glow = 0.12;
	if (detail > 0.5) {
		float t = TIME;
		float e = 0.06;
		float h = wl_height(w_pos.xz, t);
		float hx = wl_height(w_pos.xz + vec2(e, 0.0), t);
		float hz = wl_height(w_pos.xz + vec2(0.0, e), t);
		float k = 0.1 * ripple;
		n_w = normalize(vec3(-(hx - h) / e * k, 1.0, -(hz - h) / e * k));
		col *= 0.92 + 0.16 * h;
		if (foam > 0.5) {
			// Caustics: bright wobbling lines where the water is shallow.
			vec2 q = w_pos.xz * 1.6;
			float c1 = abs(sin(q.x * 2.1 + wl_noise(q + t * 0.4) * 5.0 + t * 0.7));
			float c2 = abs(sin(q.y * 2.3 + wl_noise(q * 1.3 - t * 0.35 + 5.0) * 5.0 - t * 0.6));
			float caus = pow(1.0 - min(c1, c2), 6.0);
			col += vec3(0.16, 0.2, 0.14) * caus * smoothstep(0.5, 0.95, edge);
			// Foam and a wet shine at the bank, broken up and lapping in and out,
			// then wet sand at the very rim so the pond's straight edges blend in.
			float lap = 0.84 + 0.04 * sin(t * 1.3 + atan(d.y, d.x) * 5.0);
			float broken = smoothstep(0.3, 0.6, wl_noise(w_pos.xz * 3.0 + vec2(t * 0.25, -t * 0.2)));
			float f = smoothstep(lap - 0.07, lap, edge) * (0.45 + 0.55 * broken);
			col = mix(col, vec3(0.9, 0.93, 0.9), f * 0.8);
			col = mix(col, vec3(0.5, 0.42, 0.31), smoothstep(0.93, 0.99, edge) * 0.85);
			rough = mix(rough, 0.5, f);
		}
	}
	// Fresnel: a paler, brighter sheen when you look across the water.
	vec3 n_v = normalize((VIEW_MATRIX * vec4(n_w, 0.0)).xyz);
	if (!FRONT_FACING) {
		n_v = -n_v;
	}
	float fres = pow(1.0 - clamp(dot(n_v, VIEW), 0.0, 1.0), 4.0);
	col = mix(col, col * 0.6 + vec3(0.22, 0.3, 0.34), fres * 0.6);
	col = clamp(col, 0.0, 1.0);
	vec3 out_col = OUTPUT_IS_SRGB ? col : wl_to_linear(col);
	ALBEDO = out_col;
	NORMAL = n_v;
	ROUGHNESS = rough;
	SPECULAR = spec;
	METALLIC = 0.0;
	EMISSION = out_col * glow;
}
"""

## Default colours: the wells are darker down the shaft, ponds clearer.
const WELL_DEEP := Color(0.025, 0.09, 0.12)
const WELL_SHALLOW := Color(0.06, 0.16, 0.19)
const POND_DEEP := Color(0.04, 0.16, 0.27)
const POND_SHALLOW := Color(0.17, 0.4, 0.4)

static var _shader: Shader

var _mats: Array = []  # every material this look has made (a handful)
var _detail := 1.0


## 1.0 on Medium and High, 0.0 on Low.
static func detail_for(quality: int) -> float:
	return 0.0 if quality <= 0 else 1.0


## Water for a well shaft: a disc of `radius` round the mesh's own origin
## (or a square, for the dug well's box).
func well(radius: float, square := false) -> ShaderMaterial:
	var m := _make(WELL_DEEP, WELL_SHALLOW)
	m.set_shader_parameter("radius", radius)
	m.set_shader_parameter("square", 1.0 if square else 0.0)
	m.set_shader_parameter("foam", 0.0)
	m.set_shader_parameter("ripple", 0.7)
	m.set_shader_parameter("spec", 0.18)
	return m


## Water for an oasis pond: a disc of `radius` round `centre` (world x, z),
## with foam at the bank and caustics in the shallows.
func pond(centre: Vector2, radius: float) -> ShaderMaterial:
	var m := _make(POND_DEEP, POND_SHALLOW)
	m.set_shader_parameter("use_origin", 0.0)
	m.set_shader_parameter("centre", centre)
	m.set_shader_parameter("radius", radius)
	m.set_shader_parameter("foam", 1.0)
	return m


func _make(deep: Color, shallow: Color) -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("deep_col", deep)
	m.set_shader_parameter("shallow_col", shallow)
	m.set_shader_parameter("detail", _detail)
	# Every uniform set, so it can be read back (unset ones read as null).
	m.set_shader_parameter("use_origin", 1.0)
	m.set_shader_parameter("centre", Vector2.ZERO)
	m.set_shader_parameter("radius", 1.0)
	m.set_shader_parameter("square", 0.0)
	m.set_shader_parameter("foam", 1.0)
	m.set_shader_parameter("ripple", 1.0)
	m.set_shader_parameter("spec", 0.5)
	_mats.append(m)
	return m


## Ripples, foam and caustics on or off for a quality level (all this look's materials).
func set_quality(quality: int) -> void:
	_detail = detail_for(quality)
	for m in _mats:  # a handful of materials, only when the quality setting changes
		(m as ShaderMaterial).set_shader_parameter("detail", _detail)


## Forgets the materials made so far (the oases rebuild their ponds for a new world).
func clear() -> void:
	_mats = []


func detail() -> float:
	return _detail


func count() -> int:
	return _mats.size()


# --- Sprinkler spray ------------------------------------------------------------

static var _drop_mat: StandardMaterial3D
static var _mist_mat: StandardMaterial3D
static var _splash_mat: StandardMaterial3D


## A soft round dot (white, alpha fading to the rim), made in code.
static func _dot_texture(size: int) -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.8))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = size
	t.height = size
	return t


static func _billboard(col: Color, size: int) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.albedo_texture = _dot_texture(size)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true  # the particles' colour ramp fades them
	m.disable_receive_shadows = true
	return m


static func _ramp(a0: float, a1: float, a2: float) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, a0))
	g.set_color(1, Color(1, 1, 1, a2))
	g.add_point(0.3, Color(1, 1, 1, a1))
	return g


## The spray a sprinkler throws while it waters, placed at its nozzle. Returns the
## droplets (`emitting` is toggled with set_spraying); the mist and the ground
## splashes are its children, named "Mist" and "Splash".
static func make_spray() -> CPUParticles3D:
	if _drop_mat == null:
		_drop_mat = _billboard(Color(0.82, 0.92, 1.0, 0.85), 16)
		_mist_mat = _billboard(Color(0.9, 0.95, 1.0, 0.16), 32)
		_splash_mat = _billboard(Color(0.88, 0.95, 1.0, 0.7), 16)
	var p := CPUParticles3D.new()
	p.name = "Spray"
	p.amount = 56
	p.lifetime = 0.9
	p.emitting = false
	p.direction = Vector3(0, 1, 0)
	p.spread = 80.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 4.6
	p.gravity = Vector3(0, -9.8, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.1
	p.color_ramp = _ramp(0.0, 1.0, 0.25)
	var q := QuadMesh.new()
	q.size = Vector2(0.07, 0.07)
	q.material = _drop_mat
	p.mesh = q
	# A faint mist hanging round the nozzle and drifting off.
	var mist := CPUParticles3D.new()
	mist.name = "Mist"
	mist.amount = 10
	mist.lifetime = 1.6
	mist.emitting = false
	mist.direction = Vector3(0, 1, 0)
	mist.spread = 90.0
	mist.initial_velocity_min = 0.5
	mist.initial_velocity_max = 1.4
	mist.gravity = Vector3(0.15, -0.25, 0.05)
	mist.damping_min = 0.4
	mist.damping_max = 0.8
	mist.scale_amount_min = 0.8
	mist.scale_amount_max = 1.6
	mist.color_ramp = _ramp(0.0, 1.0, 0.0)
	var mq := QuadMesh.new()
	mq.size = Vector2(0.9, 0.9)
	mq.material = _mist_mat
	mist.mesh = mq
	p.add_child(mist)
	# Splashes where the drops come down: a ring on the ground round it.
	var sp := CPUParticles3D.new()
	sp.name = "Splash"
	sp.position = Vector3(0, -0.62, 0)
	sp.amount = 18
	sp.lifetime = 0.35
	sp.emitting = false
	sp.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	sp.emission_ring_axis = Vector3(0, 1, 0)
	sp.emission_ring_radius = 2.2
	sp.emission_ring_inner_radius = 0.8
	sp.emission_ring_height = 0.0
	sp.direction = Vector3(0, 1, 0)
	sp.spread = 25.0
	sp.initial_velocity_min = 0.6
	sp.initial_velocity_max = 1.2
	sp.gravity = Vector3(0, -6.0, 0)
	sp.scale_amount_min = 0.6
	sp.scale_amount_max = 1.2
	sp.color_ramp = _ramp(0.9, 0.7, 0.0)
	var sq := QuadMesh.new()
	sq.size = Vector2(0.12, 0.12)
	sq.material = _splash_mat
	sp.mesh = sq
	p.add_child(sp)
	return p


## Turns a sprinkler's spray on or off. `extras` false keeps the mist and splashes
## off (Low quality).
static func set_spraying(spray: Node, on: bool, extras := true) -> void:
	if not is_instance_valid(spray) or not (spray is CPUParticles3D):
		return
	var p := spray as CPUParticles3D
	if p.emitting != on:
		p.emitting = on
	for n in ["Mist", "Splash"]:
		var c := p.get_node_or_null(n) as CPUParticles3D
		if c:
			var want := on and extras
			if c.emitting != want:
				c.emitting = want
			c.visible = extras
