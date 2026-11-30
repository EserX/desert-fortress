extends RefCounted
## v2.16: how building pieces look. One shader draws each material on the plain
## boxes the pieces are made of, in the box's own space (so it doesn't slide
## when a gate swings):
##   wood: boards with dark seams, staggered butt joints, grain and nail heads
##   scrap metal: mismatched panels with seams, rivet rows and rust streaks
##   stone: blocks in a running bond with mortar, each block its own shade
##   brick: small bricks with mortar
##   concrete: formwork panel lines, tie holes, mottling and water stains
## Every box also gets a darker edge trim. Damage (`wear`) adds grime and
## scorch patches and chipped spots on top of the crack lines.
##
## Materials are cached by (material key, colour variant, damage stage, box or
## not), so pieces share them: a few dozen ShaderMaterials for a whole base.
## Each piece picks one of VARIANTS shades from its slot, so a long wall isn't
## one flat colour. On Low quality building.gd keeps its plain materials.

const VARIANTS := 4
## How much darker/lighter each colour variant is, and its slight colour cast.
const VARIANT_TINT := [Color(1.0, 1.0, 1.0), Color(0.93, 0.92, 0.9), Color(1.06, 1.06, 1.07), Color(1.0, 0.96, 0.9)]
## wear uniform for each damage stage (building.crack_stage: 0 fine, 1 cracked, 2 badly cracked).
const STAGE_WEAR := [0.0, 0.5, 1.0]

enum Kind { PLAIN, WOOD, METAL, STONE, BRICK, CONCRETE }

## Which pattern each material key of building.gd gets ([kind, rust 0..1]).
## Keys not listed keep their plain StandardMaterial3D.
const KINDS := {
	"wood": [Kind.WOOD, 0.0], "plank": [Kind.WOOD, 0.0], "wood_dark": [Kind.WOOD, 0.0],
	"metal": [Kind.METAL, 0.2], "rust": [Kind.METAL, 1.0],
	"stone": [Kind.STONE, 0.0], "stone_block": [Kind.STONE, 0.0], "stone_dark": [Kind.STONE, 0.0],
	"brick": [Kind.BRICK, 0.0], "brick_dark": [Kind.BRICK, 0.0],
	"concrete": [Kind.CONCRETE, 0.0], "concrete_dark": [Kind.CONCRETE, 0.0],
}

const SHADER := """shader_type spatial;
render_mode cull_back;
uniform vec4 albedo;  // sRGB: the pattern maths is done in sRGB on both renderers
uniform int kind = 1;
uniform float rust = 0.0;
uniform float wear = 0.0;
uniform float boxy = 1.0;
uniform vec3 seed_off = vec3(0.0);
uniform float base_rough = 0.95;
uniform float metal_amt = 0.0;
varying vec3 o_pos;
varying vec3 o_nrm;
varying vec3 o_half;

float pl_hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}
float pl_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(pl_hash(i), pl_hash(i + vec2(1.0, 0.0)), u.x),
		mix(pl_hash(i + vec2(0.0, 1.0)), pl_hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
// 1 on a line `dist` metres from it, antialiased to at least a pixel wide.
float pl_line(float dist, float width, float px) {
	float w = max(width, px);
	return (1.0 - smoothstep(w * 0.5, w, dist)) * clamp(width / px, 0.25, 1.0);
}

vec3 pl_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void vertex() {
	o_pos = VERTEX;
	o_nrm = NORMAL;
	o_half = abs(VERTEX);  // the same at every corner of a centred box
}

void fragment() {
	vec3 col = albedo.rgb;
	float rough = base_rough;
	float metal = metal_amt;
	vec3 an = abs(o_nrm);
	vec3 half_s = boxy > 0.5 ? o_half : vec3(4.0);
	vec3 pc = o_pos + half_s;  // measured from the box corner, so patterns fit its edges
	vec2 fp;
	vec2 fh;
	bool top = false;
	if (an.x > an.y && an.x > an.z) {
		fp = vec2(pc.z, pc.y); fh = half_s.zy;
	} else if (an.y > an.z) {
		fp = vec2(pc.x, pc.z); fh = half_s.xz; top = true;
	} else {
		fp = vec2(pc.x, pc.y); fh = half_s.xy;
	}
	// Boards and blocks run along the longer side on top faces, upright on posts.
	bool post = !top && half_s.y > 2.0 * max(half_s.x, half_s.z);
	if ((top && fh.y > fh.x) || post) {
		fp = fp.yx; fh = fh.yx;
	}
	vec2 px2 = fwidth(fp);
	float px = max(max(px2.x, px2.y), 0.0005);
	vec2 sp = fp + seed_off.xy;  // for noise only (grids stay fitted to the box)

	if (kind == 1) {
		// Wood: boards 20 cm wide, each a few metres long with butt joints.
		float pw = 0.2;
		float row = floor(fp.y / pw);
		float fr = fract(fp.y / pw);
		float rh = pl_hash(vec2(row, 3.1) + seed_off.xy);
		float plen = 1.1 + rh * 0.9;
		float ap = fp.x + rh * 2.3;
		float seg = floor(ap / plen);
		float fs = fract(ap / plen);
		col *= 0.84 + 0.26 * pl_hash(vec2(row, seg) + seed_off.yz);
		float g = pl_noise(vec2(ap * 1.6, fp.y * 30.0) + seed_off.xy * 7.0);
		col *= 0.88 + 0.2 * g;
		float knot = 1.0 - smoothstep(0.015, 0.03, length(vec2((fs - 0.5) * plen * 0.6, (fr - 0.5) * pw)) - 0.02 * pl_hash(vec2(seg, row)));
		col *= 1.0 - 0.35 * knot * step(0.7, pl_hash(vec2(seg + 5.0, row)));
		float seam = pl_line(min(fr, 1.0 - fr) * pw, 0.014, px);
		float joint = pl_line(min(fs, 1.0 - fs) * plen, 0.01, px);
		col *= 1.0 - 0.5 * max(seam, joint);
		vec2 nd = vec2(min(fs, 1.0 - fs) * plen - 0.045, (abs(fr - 0.5) - 0.24) * pw);
		float nail = 1.0 - smoothstep(0.006, 0.011, length(nd));
		col = mix(col, vec3(0.16, 0.15, 0.15), nail * 0.85 * step(px, 0.01));
		rough = mix(rough, 0.5, nail);
		metal = mix(metal, 0.6, nail);
	} else if (kind == 2) {
		// Scrap metal: mismatched panels, seams, rivet rows, rust running down.
		vec2 ps = vec2(1.0, 0.8);
		vec2 cell = floor(fp / ps);
		vec2 f = fract(fp / ps);
		float ph = pl_hash(cell + seed_off.xy);
		col *= 0.78 + 0.38 * ph;
		col = mix(col, col * vec3(1.12, 0.96, 0.82), step(0.62, ph) * 0.5);
		col = mix(col, col * vec3(0.9, 0.97, 1.08), step(ph, 0.2) * 0.5);
		col *= 0.93 + 0.1 * pl_noise(sp * vec2(3.0, 9.0));
		vec2 dm = min(f, 1.0 - f) * ps;
		float seam = pl_line(min(dm.x, dm.y), 0.012, px);
		col *= 1.0 - 0.55 * seam;
		vec2 rd = dm.x < dm.y ? vec2(dm.x - 0.05, mod(fp.y, 0.16) - 0.08) : vec2(mod(fp.x, 0.16) - 0.08, dm.y - 0.05);
		float rivet = (1.0 - smoothstep(0.011, 0.017, length(rd))) * step(px, 0.012);
		col = mix(col, col * (rd.y > 0.0 ? 1.45 : 0.75), rivet);
		float streak = pl_noise(vec2(fp.x * 16.0, fp.y * 1.3) + seed_off.xz * 3.0);
		float rust_m = smoothstep(0.62 - 0.25 * rust, 0.9, streak) * (0.35 + 0.65 * rust);
		rust_m = max(rust_m, seam * rust * 0.6);
		col = mix(col, vec3(0.32, 0.14, 0.06), rust_m * 0.8);
		rough = mix(0.55, 0.9, rust_m);
		metal = mix(0.45, 0.05, rust_m) * (1.0 - seam);
	} else if (kind == 3 || kind == 4) {
		// Stone blocks or bricks in a running bond.
		vec2 bs = kind == 3 ? vec2(0.5, 0.3) : vec2(0.25, 0.13);
		float mw = kind == 3 ? 0.022 : 0.012;
		float row = floor(fp.y / bs.y);
		float bx = fp.x / bs.x + (mod(row, 2.0) > 0.5 ? 0.5 : 0.0);
		vec2 cell = vec2(floor(bx), row);
		vec2 f = vec2(fract(bx), fract(fp.y / bs.y));
		float bh = pl_hash(cell + seed_off.xy);
		col *= 0.8 + 0.32 * bh;
		col = mix(col, col * vec3(1.08, 1.0, 0.9), step(0.7, pl_hash(cell.yx + 2.7)) * 0.6);
		col *= 0.9 + 0.16 * pl_noise(sp * 9.0);
		vec2 dm = min(f, 1.0 - f) * bs;
		float d = min(dm.x, dm.y);
		col *= 0.86 + 0.14 * smoothstep(0.0, 0.07, d);  // worn block edges
		float mortar = pl_line(d, mw, px);
		vec3 mcol = mix(albedo.rgb, vec3(dot(albedo.rgb, vec3(0.333))), 0.6) * 1.22;
		col = mix(col, mcol, mortar * 0.9);
		rough = mix(0.92, 1.0, mortar);
	} else if (kind == 5) {
		// Concrete: poured in 1 x 1.2 m forms, with tie holes and stains.
		vec2 ps = vec2(1.0, 1.2);
		vec2 f = fract(fp / ps);
		col *= 0.9 + 0.12 * pl_noise(sp * 2.0) + 0.06 * pl_noise(sp * 11.0);
		vec2 dm = min(f, 1.0 - f) * ps;
		col *= 1.0 - 0.25 * pl_line(min(dm.x, dm.y), 0.008, px);
		float tie = (1.0 - smoothstep(0.012, 0.02, length(dm - vec2(0.15)))) * step(px, 0.012);
		col *= 1.0 - 0.6 * tie;
		if (!top) {
			float st = pl_noise(vec2(fp.x * 7.0, fp.y * 0.5) + seed_off.yz);
			float near_top = smoothstep(fh.y * 2.0 - 0.9, fh.y * 2.0, fp.y);
			col *= 1.0 - 0.2 * smoothstep(0.5, 0.85, st) * (0.4 + 0.6 * near_top);
		}
	}

	if (boxy > 0.5) {
		// Edge trim: a darker band round every face of the box.
		float d = min(fh.x - abs(fp.x - fh.x), fh.y - abs(fp.y - fh.y));
		float band = min(0.035, min(fh.x, fh.y) * 0.35);
		col *= mix(0.74, 1.0, smoothstep(band * 0.3, band, d));
	}

	if (wear > 0.0) {
		// Damage: grime and scorch patches, and chipped spots showing the raw material.
		float grime = pl_noise(sp * 1.4 + 11.0) * 0.6 + pl_noise(sp * 5.0) * 0.4;
		col *= 1.0 - 0.2 * wear;
		float scorch = smoothstep(0.78 - 0.3 * wear, 0.98, grime);
		col = mix(col, col * 0.3, scorch * 0.85);
		vec2 cc = floor(fp * 5.0);
		float chip = step(1.0 - 0.1 * wear, pl_hash(cc + seed_off.xy + 4.0));
		chip *= 1.0 - smoothstep(0.22, 0.3, length(fract(fp * 5.0) - 0.5) + 0.15 * pl_noise(fp * 40.0));
		col = mix(col, min(col * 1.6 + 0.04, vec3(1.0)), chip * 0.8);
		rough = mix(rough, 1.0, wear * 0.5);
	}
	// The Compatibility renderer works in sRGB, Forward+ in linear.
	col = clamp(col, 0.0, 1.0);
	ALBEDO = OUTPUT_IS_SRGB ? col : pl_to_linear(col);
	ROUGHNESS = clamp(rough, 0.0, 1.0);
	METALLIC = clamp(metal, 0.0, 1.0);
}
"""

var _shader: Shader
var _cache := {}


## The kind and rust of a material key ([Kind.PLAIN, 0] for keys with no pattern).
static func kind_of(key: String) -> Array:
	return KINDS.get(key, [Kind.PLAIN, 0.0])


## Which colour variant a piece uses: from its slot key, so the same base looks the same every time.
static func variant_for(slot_key: String) -> int:
	return absi(hash(slot_key)) % VARIANTS


## The material for a part: `key` is building.gd's material key after the tier
## swap, `base` its plain material. Returns `base` for keys with no pattern.
func material_for(key: String, base: Material, variant: int, stage: int, boxy: bool) -> Material:
	var k: Array = kind_of(key)
	if k[0] == Kind.PLAIN or not (base is StandardMaterial3D):
		return base
	variant = clampi(variant, 0, VARIANTS - 1)
	stage = clampi(stage, 0, STAGE_WEAR.size() - 1)
	var ck := "%s|%d|%d|%d" % [key, variant, stage, 1 if boxy else 0]
	if _cache.has(ck):
		return _cache[ck]
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var sm := base as StandardMaterial3D
	var tint: Color = VARIANT_TINT[variant]
	var c := sm.albedo_color
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("albedo", Color(clampf(c.r * tint.r, 0, 1), clampf(c.g * tint.g, 0, 1), clampf(c.b * tint.b, 0, 1)))
	m.set_shader_parameter("kind", int(k[0]))
	m.set_shader_parameter("rust", float(k[1]))
	m.set_shader_parameter("wear", float(STAGE_WEAR[stage]))
	m.set_shader_parameter("boxy", 1.0 if boxy else 0.0)
	m.set_shader_parameter("seed_off", Vector3(variant * 13.7, variant * 5.3, variant * 9.1))
	m.set_shader_parameter("base_rough", sm.roughness)
	m.set_shader_parameter("metal_amt", sm.metallic)
	_cache[ck] = m
	return m


## How many materials have been made (the tests check pieces share them).
func cache_size() -> int:
	return _cache.size()
