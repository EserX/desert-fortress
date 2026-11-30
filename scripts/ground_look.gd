extends RefCounted
## v2.14: how the ground looks. Shaders for the terrain (sand ripples and
## colour noise, slope colour, damp rings round water, layers in dug walls)
## and for the watered-ground overlay (soft edges, wet sheen), plus the maths
## for the overlay's soft edges, kept static so the tests can check it.
##
## Quality: "detail" is 1.0 on Medium and High, 0.0 on Low. On Low the ripples,
## noise, damp rings, wet sheen and soft edges are off and the ground looks as it
## did before v2.14 (dug ground still shows its layer colour).

## How far in (in 1 m steps) the overlay fades out towards a square that isn't watered.
const EDGE_FADE := [0.0, 0.7, 1.0]
## Most damp rings the terrain shader takes (the main well and up to 5 oasis ponds).
const MAX_WET := 8

const _NOISE := """
float gl_hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}
float gl_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(gl_hash(i), gl_hash(i + vec2(1.0, 0.0)), u.x),
		mix(gl_hash(i + vec2(0.0, 1.0)), gl_hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
vec3 gl_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}
"""

## Terrain: COLOR is the ground colour (sRGB) before digging, UV.x the original
## height of the ground at that vertex (so depth below it = UV.x - height).
const SAND_SHADER := """shader_type spatial;
render_mode cull_back;
uniform float detail = 1.0;
uniform vec4 wet_spots[8];
uniform int wet_count = 0;
uniform vec4 damp_col : source_color;
uniform vec4 clay_col : source_color;
uniform vec4 stone_col : source_color;
uniform vec4 bedrock_col : source_color;
uniform float sand_depth = 1.5;
uniform float clay_depth = 2.75;
uniform float bedrock = 4.0;
varying vec3 w_pos;
varying float orig_h;
""" + _NOISE + """
void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	orig_h = UV.x;
}
void fragment() {
	// Vertex colours are sRGB; the Compatibility renderer works in sRGB, Forward+ in linear.
	vec3 col = OUTPUT_IS_SRGB ? COLOR.rgb : gl_to_linear(COLOR.rgb);
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec2 p = w_pos.xz;
	float slope = 1.0 - wn.y;
	float depth = orig_h - w_pos.y;
	float dug = smoothstep(0.03, 0.3, depth);
	float rough = 1.0;
	if (detail > 0.0) {
		// Broad patches of lighter and darker sand, then the slope colour: the
		// steeper dune faces a little deeper and redder.
		float big = gl_noise(p * 0.035) * 0.65 + gl_noise(p * 0.11) * 0.35;
		col *= 0.9 + 0.2 * big;
		col = mix(col, col * vec3(0.9, 0.8, 0.72), smoothstep(0.04, 0.3, slope) * 0.6);
		// Wind ripples: wavy bands across the wind, bent by noise, only on gentle
		// sand (not rock, not dug walls) and faded out where they would shimmer.
		vec2 wind = normalize(vec2(0.82, 0.57));
		float warp = gl_noise(p * 0.09) * 7.0 + gl_noise(p * 0.37) * 1.6;
		float ph = dot(p, wind) * 10.5 + warp;
		float fade = (1.0 - smoothstep(0.5, 1.4, fwidth(ph))) * (1.0 - smoothstep(18.0, 40.0, distance(w_pos, INV_VIEW_MATRIX[3].xyz)));
		float mask = (1.0 - smoothstep(0.06, 0.2, slope)) * (1.0 - dug) * fade;
		mask *= smoothstep(0.25, 0.55, gl_noise(p * 0.05 + 3.7)) * 0.75 + 0.25;
		mask *= 1.0 - smoothstep(14.0, 30.0, w_pos.y);  // none up on the mountains
		float s = sin(ph);
		float crest = pow(0.5 + 0.5 * s, 3.0);
		col *= 1.0 + mask * (crest * 0.09 - 0.03);
		vec3 tilt = vec3(wind.x, 0.0, wind.y) * cos(ph) * 0.16 * mask;
		wn = normalize(wn + tilt);
		NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
		// Damp ground round the well and the oasis ponds: darker, a soft shine,
		// with a ragged edge.
		float wet = 0.0;
		for (int i = 0; i < 8; i++) {
			vec4 sp = wet_spots[i];
			if (sp.w <= 0.0) {
				continue;  // unused slot
			}
			float d = distance(p, sp.xy) + (gl_noise(p * 0.8 + float(i) * 7.1) - 0.5) * 0.9;
			wet = max(wet, 1.0 - smoothstep(sp.z, sp.w, d));
		}
		col *= mix(vec3(1.0), vec3(0.6, 0.53, 0.48), wet * 0.9);
		rough = mix(1.0, 0.78, wet);
	}
	// Dug ground: the layer at each point's own depth, so a pit wall shows
	// bands of damp sand, clay and stone.
	if (depth > 0.02) {
		float wob = detail * (gl_noise(vec2(p.x + p.y, w_pos.y * 0.3) * 1.7) - 0.5) * 0.3;
		float dd = depth + wob;
		vec3 layer = damp_col.rgb;
		layer = mix(layer, clay_col.rgb, smoothstep(sand_depth - 0.07, sand_depth + 0.07, dd));
		layer = mix(layer, stone_col.rgb, smoothstep(clay_depth - 0.07, clay_depth + 0.07, dd));
		layer = mix(layer, bedrock_col.rgb, clamp((dd - clay_depth) / (bedrock - clay_depth), 0.0, 1.0));
		layer *= 1.0 - detail * 0.07 * (0.5 + 0.5 * sin(dd * 26.0 + gl_noise(p * 0.6) * 4.0));
		layer *= 1.0 - (0.18 * slope + 0.06);
		col = mix(col, layer, clamp(depth / 0.5, 0.3, 1.0));
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.15;
}
"""

## Watered ground: COLOR is the square's colour (sRGB) with alpha for the soft
## edge, UV.x how wet it is (0..1).
const SOIL_SHADER_HEAD := """shader_type spatial;
render_mode cull_back%s;
uniform float detail = 1.0;
varying vec3 w_pos;
"""
const SOIL_SHADER_BODY := """
void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 col = COLOR.rgb;
	float wet = clamp(UV.x, 0.0, 1.0);
	if (detail > 0.0) {
		// Clods and patches so a field isn't one flat colour.
		vec2 p = w_pos.xz;
		col *= 0.88 + 0.14 * gl_noise(p * 0.7) + 0.08 * gl_noise(p * 2.3);
	}
	ALBEDO = col;
	// As before v2.14 when dry (the colours are used as they are, like the old
	// material); wet ground shines a little.
	ROUGHNESS = mix(1.0, 0.8, wet * detail);
	SPECULAR = 0.5;
	ALPHA = COLOR.a;
}
"""


static func _shader(code: String) -> Shader:
	var sh := Shader.new()
	sh.code = code
	return sh


## The terrain's material (fill in the layer colours from terrain.gd's constants).
static func sand_material(damp: Color, clay: Color, stone: Color, bedrock_col: Color, sand_depth: float, clay_depth: float, bedrock: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader(SAND_SHADER)
	m.set_shader_parameter("damp_col", damp)
	m.set_shader_parameter("clay_col", clay)
	m.set_shader_parameter("stone_col", stone)
	m.set_shader_parameter("bedrock_col", bedrock_col)
	m.set_shader_parameter("sand_depth", sand_depth)
	m.set_shader_parameter("clay_depth", clay_depth)
	m.set_shader_parameter("bedrock", bedrock)
	m.set_shader_parameter("detail", detail_for(Settings.quality))
	return m


## The watered-ground material: opaque for the inside of the patches, see-through
## (blended) for their soft edges.
static func soil_material(blended: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader(SOIL_SHADER_HEAD % (", blend_mix, depth_draw_never" if blended else "") + _NOISE + SOIL_SHADER_BODY)
	m.set_shader_parameter("detail", detail_for(Settings.quality))
	return m


## 1.0 on Medium and High, 0.0 on Low.
static func detail_for(quality: int) -> float:
	return 0.0 if quality <= 0 else 1.0


## Damp rings for the terrain shader: [Vector4(x, z, inner radius, outer radius)], at most MAX_WET.
static func set_wet_spots(m: ShaderMaterial, spots: Array) -> void:
	var arr := PackedVector4Array()
	for s in spots:
		if arr.size() >= MAX_WET:
			break
		arr.append(s)
	var n := arr.size()
	while arr.size() < MAX_WET:
		arr.append(Vector4.ZERO)
	m.set_shader_parameter("wet_spots", arr)
	m.set_shader_parameter("wet_count", n)


# --- Soft edges for the watered ground --------------------------------------------

## The 8 neighbours of a square, in the order of the bits of a neighbour mask.
const NEIGHBOURS: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1),
	Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]


## Bit k set if neighbour NEIGHBOURS[k] is watered: has(Vector2i offset) -> bool.
static func neighbour_mask(has: Callable) -> int:
	var m := 0
	for k in NEIGHBOURS.size():
		if has.call(NEIGHBOURS[k]):
			m |= 1 << k
	return m


## How solid the overlay is at a vertex i, j metres (0..cell) into a square, given
## which of its 8 neighbours are watered (a neighbour_mask). 1.0 inside, falling
## to 0 at an edge (or corner) next to a square that isn't.
static func edge_alpha(i: int, j: int, cell: int, mask: int) -> float:
	if mask == 255:
		return 1.0
	var a := 1.0
	var dl := i
	var dr := cell - i
	var dt := j
	var db := cell - j
	var d := [dl, dr, dt, db, maxi(dl, dt), maxi(dr, dt), maxi(dl, db), maxi(dr, db)]
	for k in 8:
		if mask & (1 << k) == 0:
			a = minf(a, _fade(d[k]))
	return a


static func _fade(d: int) -> float:
	return EDGE_FADE[clampi(d, 0, EDGE_FADE.size() - 1)]
