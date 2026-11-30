extends RefCounted
## v2.16.2: how the desert's rocks, cacti, shrubs, stones and trees look. One
## shader gives every kind its own detail on the same low-poly meshes as before:
##   rock: mottling, sun-bleached tops with a dusting of sand, dark desert
##         varnish streaks down the steep faces, faint strata, a darker foot
##   cactus: lighter and darker ribs, a browner foot, a fresh green crown, spines
##   bark: palm trunks ringed with leaf scars, acacias with vertical cracks
##   leaf: palm fronds darker at the stem, a pale midrib, leaflet lines, dry
##         brown tips on some trees; acacia crowns in clumps, lit on top
##   shrub / pebble: mottled, lighter on top (MultiMeshes, coloured per instance)
## Every rock, cactus, shrub and stone also gets its own small shift of shade and
## warmth from a hash of where it stands, so no two look alike. Trees pick one of
## VARIANTS colour sets from their spot instead, so a grove isn't one colour.
##
## Materials are cached by (kind, colour, variant) and shared: about 30 for the
## whole map. On Low the patterns are off (`detail` 0) and only the per-instance
## shade is left, which costs nothing.

const VARIANTS := 4

enum Kind { ROCK, CACTUS, BARK, LEAF, SHRUB, PEBBLE, CANOPY }

## Per-variant colour casts for trees: [bark tint, leaf tint, dry tips 0..1].
const TREE_VARIANTS := [
	[Color(1.0, 1.0, 1.0), Color(1.0, 1.0, 1.0), 0.0],
	[Color(0.9, 0.88, 0.86), Color(0.86, 1.02, 0.84), 0.15],  # deeper, lusher green
	[Color(1.08, 1.04, 0.98), Color(1.12, 1.04, 0.82), 0.55],  # sun-baked, yellowing
	[Color(0.98, 0.95, 0.92), Color(1.02, 0.96, 0.9), 0.3],  # dusty olive
]

const SHADER := """shader_type spatial;
render_mode cull_back;
uniform vec4 albedo;  // sRGB: the maths is done in sRGB on both renderers
uniform int kind = 0;
uniform float detail = 1.0;
uniform float use_vcolor = 0.0;
uniform float dry = 0.0;
uniform float jitter = 1.0;  // how strong the per-instance shade shift is
uniform vec3 sand_col : source_color = vec3(0.78, 0.6, 0.4);
varying vec3 w_pos;
varying vec3 w_nrm;
varying vec3 o_pos;
varying vec3 i_rand;
varying float w_up;  // metres above the object's origin
varying float o_y_m;  // metres along the part's own up axis (patterns that must not slide as a tree falls)

float nl_hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}
float nl_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(nl_hash(i), nl_hash(i + vec2(1.0, 0.0)), u.x),
		mix(nl_hash(i + vec2(0.0, 1.0)), nl_hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
// Cheap 3D-ish noise: two 2D layers on crossing planes.
float nl_noise3(vec3 p) {
	return 0.5 * nl_noise(p.xz + p.y * 0.71) + 0.5 * nl_noise(p.zy * 1.13 + p.x * 0.37 + 17.0);
}
vec3 nl_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	o_pos = VERTEX;
	w_up = w_pos.y - origin.y;
	o_y_m = VERTEX.y * length(MODEL_MATRIX[1].xyz);
	vec2 o2 = floor(origin.xz * 4.0) + vec2(floor(origin.y * 4.0));
	i_rand = vec3(nl_hash(o2), nl_hash(o2 + 7.3), nl_hash(o2 + 19.1));
}

void fragment() {
	vec3 col = albedo.rgb;
	if (use_vcolor > 0.5) {
		col = COLOR.rgb;
	}
	float rough = 0.95;
	// Every instance its own shade (a little lighter or darker, warmer or cooler).
	col *= 1.0 + jitter * (i_rand.x - 0.5) * 0.24;
	col *= mix(vec3(1.0), vec3(1.06, 1.0, 0.92), jitter * i_rand.y);
	col *= mix(vec3(1.0), vec3(0.95, 0.98, 1.04), jitter * (1.0 - i_rand.y) * 0.6);

	if (detail > 0.5) {
		vec3 n = normalize(w_nrm);
		float up = n.y;
		if (kind == 0 || kind == 5) {
			// Rock / pebble: mottling, bleached tops, varnish, strata, a darker foot.
			float sc = kind == 0 ? 1.0 : 3.0;
			float mot = smoothstep(0.25, 0.75, nl_noise3(w_pos * 1.6 * sc) * 0.6 + nl_noise3(w_pos * 6.0 * sc) * 0.4);
			col *= 0.8 + 0.36 * mot;
			col = mix(col, col * vec3(1.1, 0.92, 0.8), smoothstep(0.55, 0.8, nl_noise3(w_pos * 0.7 + 3.0)) * 0.6);  // iron-red patches
			col = mix(col, col * vec3(1.12, 1.08, 1.0) + 0.03, smoothstep(0.35, 0.95, up) * 0.6);
			if (kind == 0) {
				float dust = smoothstep(0.55, 0.95, up) * smoothstep(0.35, 0.75, nl_noise(w_pos.xz * 2.3 + i_rand.xy * 9.0));
				col = mix(col, sand_col * 1.05, dust * 0.7);
				float steep = 1.0 - smoothstep(0.15, 0.6, abs(up));
				float streak = nl_noise(vec2(w_pos.x * 3.1 + w_pos.z * 2.7, w_pos.y * 0.6) + i_rand.zx * 13.0);
				col = mix(col, col * vec3(0.38, 0.32, 0.3), steep * smoothstep(0.5, 0.7, streak) * 0.8);
				float band = sin(w_pos.y * 7.0 + nl_noise(w_pos.xz * 0.8) * 4.0 + i_rand.z * 6.0);
				col *= 1.0 - 0.12 * smoothstep(0.5, 1.0, band);
				col *= mix(0.72, 1.0, smoothstep(-0.25, 0.25, o_pos.y));  // shade where it meets the sand
				col = mix(col, sand_col * 0.85, (1.0 - smoothstep(-0.4, -0.15, o_pos.y)) * 0.35);
			} else {
				col *= mix(0.8, 1.0, smoothstep(-0.4, 0.2, o_pos.y));
			}
			rough = 0.9 + 0.1 * mot;
		} else if (kind == 1) {
			// Cactus: ribs, a browner foot, a fresher crown, spines.
			float ang = atan(o_pos.z, o_pos.x);
			float rib = nl_hash(vec2(floor(ang / 6.2832 * 6.0 + 0.5), floor(w_pos.x) + floor(w_pos.z)));
			col *= 0.88 + 0.22 * rib;
			col = mix(col, vec3(0.5, 0.42, 0.26), (1.0 - smoothstep(0.1, 0.6, w_up)) * 0.6);
			col = mix(col, col * vec3(1.08, 1.2, 0.95), smoothstep(0.7, 1.0, up) * 0.5);
			float sp = step(0.93, nl_hash(floor(vec2(ang * 9.0, w_pos.y * 14.0))));
			col = mix(col, vec3(0.86, 0.82, 0.66), sp * 0.7 * (1.0 - smoothstep(0.004, 0.012, length(fwidth(w_pos)))));
			col *= 0.92 + 0.12 * nl_noise(vec2(ang * 3.0, w_pos.y * 4.0));
			rough = 0.75;
		} else if (kind == 2) {
			// Bark: palms ringed with leaf scars (dry > 0.5 means acacia: cracks instead).
			float ang = atan(o_pos.z, o_pos.x);
			if (dry < 0.5) {
				float ring = fract(o_y_m * 3.6 + sin(ang * 3.0) * 0.08);
				col *= 0.78 + 0.3 * smoothstep(0.0, 0.35, ring) * (1.0 - smoothstep(0.75, 1.0, ring) * 0.5);
				col *= 0.92 + 0.16 * nl_noise(vec2(ang * 4.0, o_y_m * 9.0));
			} else {
				float crack = nl_noise(vec2(ang * 7.0, o_y_m * 1.5) + i_rand.xy * 5.0);
				col *= 1.0 - 0.45 * smoothstep(0.62, 0.8, crack);
				col *= 0.9 + 0.18 * nl_noise(vec2(ang * 12.0, o_y_m * 20.0));
			}
			col *= mix(0.8, 1.0, smoothstep(0.0, 0.8, w_up));
			col = mix(col, sand_col * 0.8, (1.0 - smoothstep(0.0, 0.35, w_up)) * 0.4);
		} else if (kind == 3) {
			// Palm frond (a long flat box along its z): stem to tip, midrib, leaflets.
			float t = clamp(abs(o_pos.z) / 1.2, 0.0, 1.0);
			col *= mix(0.72, 1.12, t);
			col = mix(col, vec3(0.62, 0.5, 0.26), smoothstep(0.62, 1.0, t) * dry);
			float rib = 1.0 - smoothstep(0.012, 0.03, abs(o_pos.x));
			col = mix(col, col * 1.35 + 0.04, rib * 0.6);
			float lf = abs(fract(o_pos.z * 9.0 + abs(o_pos.x) * 4.0) - 0.5);
			col *= 1.0 - 0.18 * (1.0 - smoothstep(0.08, 0.2, lf)) * step(0.03, abs(o_pos.x));
			col *= mix(0.78, 1.0, step(0.0, up));  // the underside in shade
			rough = 0.8;
		} else if (kind == 6) {
			// Acacia crown: clumps of leaves, sunlit on top, dark inside below.
			float cl = smoothstep(0.25, 0.75, nl_noise3(w_pos * 2.2) * 0.65 + nl_noise3(w_pos * 7.0) * 0.35);
			col *= 0.75 + 0.4 * cl;
			col = mix(col, col * vec3(1.1, 1.12, 0.9) + 0.02, smoothstep(0.3, 0.95, up) * 0.6);
			col *= mix(0.62, 1.0, smoothstep(-0.8, 0.1, up));
			col = mix(col, vec3(0.58, 0.5, 0.3), smoothstep(0.7, 0.9, cl) * dry * 0.6);
		} else if (kind == 4) {
			// Shrub: twiggy mottling, lighter on top, darker at the foot.
			float mot = smoothstep(0.25, 0.75, nl_noise3(w_pos * 5.0));
			col *= 0.85 + 0.3 * mot;
			col *= mix(0.8, 1.1, smoothstep(-0.5, 0.9, up));
		}
	}
	// The Compatibility renderer works in sRGB, Forward+ in linear.
	col = clamp(col, 0.0, 1.0);
	ALBEDO = OUTPUT_IS_SRGB ? col : nl_to_linear(col);
	ROUGHNESS = rough;
}
"""

var _shader: Shader
var _cache := {}
var _detail := 1.0


## Which colour variant a tree (or anything else) at `pos` uses: from its spot, so
## the same seed gives the same grove, and without drawing from the world's RNG.
static func variant_at(pos: Vector3) -> int:
	return absi(hash(Vector2i(roundi(pos.x * 10.0), roundi(pos.z * 10.0)))) % VARIANTS


## 1.0 on Medium and High, 0.0 on Low.
static func detail_for(quality: int) -> float:
	return 0.0 if quality <= 0 else 1.0


## A shrub's colour at `pos`: dry gold-brown mostly, some greener, some greyer or redder.
static func shrub_color(pos: Vector3, t: float) -> Color:
	var base := Color(0.50, 0.45, 0.25).lerp(Color(0.62, 0.52, 0.30), t)
	var h := absi(hash(Vector2i(roundi(pos.x * 7.0), roundi(pos.z * 7.0)))) % 100
	if h < 22:
		return base.lerp(Color(0.40, 0.48, 0.24), 0.6)  # still a little green
	if h < 38:
		return base.lerp(Color(0.52, 0.50, 0.44), 0.5)  # grey, sun-bleached
	if h < 48:
		return base.lerp(Color(0.58, 0.36, 0.22), 0.45)  # reddish twigs
	return base


## A loose stone's colour at `pos`: the rock browns, some paler, some darker.
static func pebble_color(pos: Vector3) -> Color:
	var cols := [Color(0.60, 0.47, 0.36), Color(0.52, 0.40, 0.31), Color(0.66, 0.56, 0.45), Color(0.45, 0.36, 0.30), Color(0.58, 0.52, 0.46)]
	return cols[absi(hash(Vector2i(roundi(pos.x * 11.0), roundi(pos.z * 11.0)))) % cols.size()]


## The shared material for `kind` in colour `base` (and a tree colour variant).
## `vcolor` takes the colour from the MultiMesh instead.
func material(kind: int, base: Color, variant := 0, vcolor := false, cracked := false) -> ShaderMaterial:
	variant = clampi(variant, 0, VARIANTS - 1)
	var ck := "%d|%s|%d|%d|%d" % [kind, base.to_html(false), variant, 1 if vcolor else 0, 1 if cracked else 0]
	if _cache.has(ck):
		return _cache[ck]
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var tv: Array = TREE_VARIANTS[variant]
	var tint: Color = Color(1, 1, 1)
	if kind == Kind.BARK:
		tint = tv[0]
	elif kind == Kind.LEAF or kind == Kind.CANOPY:
		tint = tv[1]
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("albedo", Color(clampf(base.r * tint.r, 0, 1), clampf(base.g * tint.g, 0, 1), clampf(base.b * tint.b, 0, 1)))
	m.set_shader_parameter("kind", kind)
	m.set_shader_parameter("use_vcolor", 1.0 if vcolor else 0.0)
	# Trees take their shade from the variant instead: the parts of one tree sit at
	# different spots, and a felled tree moves (the shift would flicker as it falls).
	m.set_shader_parameter("jitter", 0.0 if kind in [Kind.BARK, Kind.LEAF, Kind.CANOPY] else 1.0)
	if kind == Kind.BARK:
		m.set_shader_parameter("dry", 1.0 if cracked else 0.0)
	else:
		m.set_shader_parameter("dry", float(tv[2]))
	m.set_shader_parameter("detail", _detail)
	_cache[ck] = m
	return m


## Bark of an acacia: the cracked pattern (the `dry` uniform picks it for bark).
func acacia_bark(base: Color, variant: int) -> ShaderMaterial:
	return material(Kind.BARK, base, variant, false, true)


## Turns the patterns on or off for a quality level (all cached materials at once).
func set_quality(quality: int) -> void:
	_detail = detail_for(quality)
	for k in _cache:  # a few dozen materials, only when the quality setting changes
		(_cache[k] as ShaderMaterial).set_shader_parameter("detail", _detail)


func detail() -> float:
	return _detail


## How many materials have been made (the tests check things share them).
func cache_size() -> int:
	return _cache.size()
