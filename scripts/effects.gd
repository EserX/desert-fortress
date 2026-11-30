extends Node3D
## v2.20.1: small one-shot effects where things hit the world: bullet and melee
## hits that throw up what they hit (sand dust and grains, wood splinters, metal
## sparks, stone and concrete chips and dust, blood), bullet marks on solid things,
## dust kicked up by your feet on sand and when you land, and the sand a shovel
## throws. Emitters are pooled (one small pool per kind of bit, coloured per hit),
## so a long fight makes no new nodes or materials. On Low only a few grains are
## left (as before v2.20.1); Medium throws fewer bits and keeps fewer marks.

## Layers each hit can use. "grain" is the only one on Low.
enum Layer { DUST, GRAIN, SPLINTER, CHIP, DROP, SPARK }

## What each surface throws up: dust colour and count, bits (layer, colour, count),
## sparks, the mark it keeps (alpha 0 = none) and how far the bits fly.
const SURFACES := {
	"sand": {"dust": Color(0.82, 0.70, 0.52, 0.6), "dust_n": 9, "bit": Layer.GRAIN,
		"bits": Color(0.74, 0.61, 0.43), "bits_n": 10, "sparks": 0, "mark": Color(0, 0, 0, 0), "speed": 2.6},
	"wood": {"dust": Color(0.66, 0.54, 0.40, 0.45), "dust_n": 4, "bit": Layer.SPLINTER,
		"bits": Color(0.62, 0.46, 0.28), "bits_n": 8, "sparks": 0, "mark": Color(0.16, 0.11, 0.07, 0.9), "speed": 3.2},
	"metal": {"dust": Color(0.52, 0.50, 0.47, 0.35), "dust_n": 3, "bit": Layer.CHIP,
		"bits": Color(0.36, 0.34, 0.32), "bits_n": 3, "sparks": 14, "mark": Color(0.10, 0.09, 0.09, 0.9), "speed": 3.0},
	"stone": {"dust": Color(0.70, 0.66, 0.60, 0.55), "dust_n": 7, "bit": Layer.CHIP,
		"bits": Color(0.52, 0.48, 0.44), "bits_n": 8, "sparks": 3, "mark": Color(0.24, 0.22, 0.20, 0.85), "speed": 3.4},
	"concrete": {"dust": Color(0.80, 0.79, 0.76, 0.6), "dust_n": 9, "bit": Layer.CHIP,
		"bits": Color(0.66, 0.66, 0.63), "bits_n": 7, "sparks": 1, "mark": Color(0.30, 0.30, 0.29, 0.85), "speed": 3.0},
	"flesh": {"dust": Color(0.40, 0.05, 0.04, 0.5), "dust_n": 4, "bit": Layer.DROP,
		"bits": Color(0.36, 0.03, 0.03), "bits_n": 10, "sparks": 0, "mark": Color(0, 0, 0, 0), "speed": 2.4},
	"cloth": {"dust": Color(0.86, 0.74, 0.46, 0.5), "dust_n": 5, "bit": Layer.SPLINTER,
		"bits": Color(0.84, 0.70, 0.38), "bits_n": 7, "sparks": 0, "mark": Color(0, 0, 0, 0), "speed": 2.0},
	"plant": {"dust": Color(0.55, 0.60, 0.38, 0.4), "dust_n": 3, "bit": Layer.CHIP,
		"bits": Color(0.30, 0.45, 0.22), "bits_n": 7, "sparks": 0, "mark": Color(0, 0, 0, 0), "speed": 2.2},
}
## Piece tier (building.gd TIER_NAMES order) -> surface.
const TIER_SURFACE := ["wood", "metal", "stone", "concrete"]
## Colours of what a shovel throws, by the layer dug.
const DIG_COLOURS := {"sand": Color(0.80, 0.67, 0.48), "clay": Color(0.60, 0.40, 0.28), "stone": Color(0.55, 0.52, 0.48)}

const POOL := 8               # emitters per layer (oldest is reused)
const MARKS_MAX := [0, 20, 48]  # bullet marks kept, by quality (Low, Medium, High)
const MARK_LIFE := 30.0       # seconds before a mark shrinks away
const MARK_FADE := 2.0

var building                  # Building, to tell a piece's tier (may be null in tests)
var player: Node3D            # for footstep dust
var quality := -1             # -1: read Settings each time (tests set it)

var _pools := {}              # Layer -> Array[CPUParticles3D]
var _next := {}               # Layer -> next index in the pool
var _marks: Array = []        # [MeshInstance3D, age, size]
var _mark_mesh: QuadMesh
var _mark_mats := {}          # surface -> material


func _ready() -> void:
	set_process(true)


## The quality level in use (Settings unless a test set one).
func level() -> int:
	if quality >= 0:
		return quality
	var s := get_node_or_null("/root/Settings")
	return int(s.fx_level()) if s else 2


## What a collider is made of: a "surface" meta on it or a parent, a rock or tree,
## a built piece (by its tier), something alive (flesh), otherwise the sand.
func surface_of(collider: Node) -> String:
	var n := collider
	while n and n != self:
		if n.has_meta("surface"):
			return str(n.get_meta("surface"))
		if n.has_meta("rock_id"):
			return "stone"
		if n.has_meta("tree_id"):
			return "wood"
		if n.has_meta("piece_key"):
			return _piece_surface(str(n.get_meta("piece_key")))
		if n.has_method("take_hit"):
			return "flesh"
		n = n.get_parent()
	return "sand"


func _piece_surface(key: String) -> String:
	if building == null or not building.pieces.has(key):
		return "wood"
	var rec: Dictionary = building.pieces[key]
	if str(rec.type).begins_with("sandbag"):
		return "sand"
	return TIER_SURFACE[clampi(int(rec.tier), 0, TIER_SURFACE.size() - 1)]


## A bullet or blow lands at `at` on a surface facing `normal`. `collider` (if
## given) gets the mark, so it goes with a gate that swings or a wall that falls.
func hit(at: Vector3, normal: Vector3, surface: String, collider: Node = null, strength := 1.0) -> void:
	if not is_inside_tree():
		return
	var s: Dictionary = SURFACES.get(surface, SURFACES.sand)
	if normal.length_squared() < 0.01:
		normal = Vector3.UP
	normal = normal.normalized()
	var q := level()
	if q <= 0:
		# Low: a few grains in the surface's colour, nothing else (the pre-v2.20.1 puff).
		_emit(Layer.GRAIN, at, normal, s.bits, 6, 2.0)
		return
	var k := (0.6 if q == 1 else 1.0) * strength
	_emit(Layer.DUST, at + normal * 0.05, normal, s.dust, maxi(1, int(s.dust_n * k)), 0.8)
	_emit(int(s.bit), at, normal, s.bits, maxi(1, int(s.bits_n * k)), float(s.speed))
	if int(s.sparks) > 0:
		_emit(Layer.SPARK, at + normal * 0.02, normal, Color(1, 0.75, 0.35), maxi(1, int(s.sparks * k)), 6.0)
	if collider and (s.mark as Color).a > 0.0 and collider is StaticBody3D:
		_mark(at, normal, surface, collider)


## Hit with a collider straight from a ray: works out the surface itself.
func hit_collider(at: Vector3, normal: Vector3, collider: Node, strength := 1.0) -> void:
	hit(at, normal, surface_of(collider), collider, strength)


## Dust at your feet on a step (more when sprinting). Only on sand, not on pieces.
func on_footstep(sprinting: bool) -> void:
	if level() <= 0 or player == null or not is_instance_valid(player) or not is_inside_tree():
		return
	if ground_surface() != "sand":
		return
	var back := player.global_transform.basis.z * 0.3
	_emit(Layer.DUST, player.global_position + back + Vector3(0, 0.05, 0), (Vector3.UP + back).normalized(),
		Color(0.82, 0.70, 0.52, 0.35 if sprinting else 0.22), 3 if sprinting else 2, 0.6)


## A ring of dust when you land hard on sand.
func on_landed(fall_speed: float) -> void:
	if level() <= 0 or fall_speed < 4.0 or player == null or not is_instance_valid(player) or not is_inside_tree():
		return
	if ground_surface() != "sand":
		return
	var n := int(lerpf(6.0, 16.0, clampf((fall_speed - 4.0) / 8.0, 0.0, 1.0)))
	_emit(Layer.DUST, player.global_position + Vector3(0, 0.05, 0), Vector3.UP, Color(0.82, 0.70, 0.52, 0.5), n, 1.6, 85.0)


## What is under the player's feet ("" in the air).
func ground_surface() -> String:
	var from := player.global_position + Vector3(0, 0.3, 0)
	var q := PhysicsRayQueryParameters3D.create(from, from - Vector3(0, 0.8, 0), 1)
	if player is CollisionObject3D:
		q.exclude = [(player as CollisionObject3D).get_rid()]
	var res := get_world_3d().direct_space_state.intersect_ray(q)
	if res.is_empty():
		return ""
	return surface_of(res.collider)


## The spray of a shovel stroke: a clod thrown up in the dug layer's colour
## (sand, clay or stone), or just a puff when filling.
func dig(at: Vector3, layer: String, filling := false) -> void:
	if level() <= 0 or not is_inside_tree():
		return
	var c: Color = DIG_COLOURS.get(layer, DIG_COLOURS.sand)
	var k := 0.6 if level() == 1 else 1.0
	_emit(Layer.DUST, at + Vector3(0, 0.1, 0), Vector3.UP, Color(c.r + 0.05, c.g + 0.05, c.b + 0.05, 0.5), int(8 * k), 0.9, 70.0)
	if not filling:
		_emit(Layer.GRAIN, at + Vector3(0, 0.1, 0), Vector3.UP, c, int(18 * k), 3.2, 30.0)


# --- Pools --------------------------------------------------------------------

func _emit(layer: int, at: Vector3, dir: Vector3, col: Color, n: int, speed: float, spread := -1.0) -> CPUParticles3D:
	var p := _take(layer)
	if p.amount != n:
		p.amount = n
	p.global_position = at
	p.direction = dir
	p.color = col
	p.initial_velocity_min = speed * 0.45
	p.initial_velocity_max = speed
	p.spread = spread if spread >= 0.0 else p.get_meta("spread", 40.0)
	p.restart()
	p.emitting = true
	return p


func _take(layer: int) -> CPUParticles3D:
	if not _pools.has(layer):
		_pools[layer] = []
		_next[layer] = 0
	var pool: Array = _pools[layer]
	var i: int = _next[layer]
	_next[layer] = (i + 1) % POOL
	if i < pool.size() and is_instance_valid(pool[i]):
		return pool[i]
	var p := _make(layer)
	add_child(p)
	if i < pool.size():
		pool[i] = p
	else:
		pool.append(p)
	return p


## How many emitters a layer has made so far (tests).
func pool_size(layer: int) -> int:
	return (_pools.get(layer, []) as Array).size()


func _make(layer: int) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.explosiveness = 1.0
	p.local_coords = false
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.disable_receive_shadows = true
	match layer:
		Layer.DUST:
			p.lifetime = 0.9
			p.gravity = Vector3(0, 0.3, 0)
			p.damping_min = 2.5
			p.damping_max = 4.0
			p.scale_amount_min = 0.6
			p.scale_amount_max = 1.3
			p.scale_amount_curve = _curve(0.5, 1.0, 1.6)
			p.color_ramp = _ramp(1.0, 0.7, 0.0)
			p.angle_min = 0.0
			p.angle_max = 360.0
			p.set_meta("spread", 55.0)
			mat.albedo_texture = _dot()
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
			var q := QuadMesh.new()
			q.size = Vector2(0.4, 0.4)
			q.material = mat
			p.mesh = q
		Layer.GRAIN:
			p.lifetime = 0.7
			p.gravity = Vector3(0, -9.0, 0)
			p.scale_amount_min = 0.5
			p.scale_amount_max = 1.2
			p.set_meta("spread", 40.0)
			p.mesh = _box(Vector3(0.035, 0.035, 0.035), mat)
		Layer.SPLINTER:
			p.lifetime = 0.8
			p.gravity = Vector3(0, -9.0, 0)
			p.scale_amount_min = 0.5
			p.scale_amount_max = 1.3
			p.particle_flag_align_y = true  # long side along the flight
			p.set_meta("spread", 45.0)
			p.mesh = _box(Vector3(0.028, 0.15, 0.028), mat)
		Layer.CHIP:
			p.lifetime = 0.8
			p.gravity = Vector3(0, -9.0, 0)
			p.scale_amount_min = 0.5
			p.scale_amount_max = 1.4
			p.particle_flag_align_y = true
			p.set_meta("spread", 45.0)
			p.mesh = _box(Vector3(0.05, 0.04, 0.045), mat)
		Layer.DROP:
			p.lifetime = 0.6
			p.gravity = Vector3(0, -9.8, 0)
			p.scale_amount_min = 0.5
			p.scale_amount_max = 1.2
			p.particle_flag_align_y = true
			p.set_meta("spread", 50.0)
			mat.roughness = 0.3
			p.mesh = _box(Vector3(0.035, 0.06, 0.035), mat)
		Layer.SPARK:
			p.lifetime = 0.35
			p.gravity = Vector3(0, -6.0, 0)
			p.scale_amount_min = 0.5
			p.scale_amount_max = 1.0
			p.scale_amount_curve = _curve(1.0, 0.7, 0.1)
			p.particle_flag_align_y = true  # streaks along the flight
			p.set_meta("spread", 60.0)
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.vertex_color_use_as_albedo = false
			mat.albedo_color = Color(1.0, 0.72, 0.28)
			mat.emission_enabled = true
			mat.emission = Color(1.0, 0.6, 0.2)
			mat.emission_energy_multiplier = 4.0  # caught by the glow on Medium and up
			p.mesh = _box(Vector3(0.018, 0.16, 0.018), mat)
			p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if layer != Layer.SPARK:
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


static func _box(size: Vector3, mat: Material) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	b.material = mat
	return b


static func _curve(a: float, b: float, c: float) -> Curve:
	var cv := Curve.new()
	cv.max_value = 2.0
	cv.add_point(Vector2(0.0, a))
	cv.add_point(Vector2(0.4, b))
	cv.add_point(Vector2(1.0, c))
	return cv


static func _ramp(a0: float, a1: float, a2: float) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, a0))
	g.set_color(1, Color(1, 1, 1, a2))
	g.add_point(0.35, Color(1, 1, 1, a1))
	return g


static var _dot_tex: GradientTexture2D

## A soft round dot (white, alpha fading to the rim), made in code.
static func _dot() -> GradientTexture2D:
	if _dot_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.5, Color(1, 1, 1, 0.6))
		_dot_tex = GradientTexture2D.new()
		_dot_tex.gradient = g
		_dot_tex.fill = GradientTexture2D.FILL_RADIAL
		_dot_tex.fill_from = Vector2(0.5, 0.5)
		_dot_tex.fill_to = Vector2(1.0, 0.5)
		_dot_tex.width = 32
		_dot_tex.height = 32
	return _dot_tex


# --- Bullet marks -------------------------------------------------------------

func _mark(at: Vector3, normal: Vector3, surface: String, collider: Node) -> void:
	var cap: int = MARKS_MAX[clampi(level(), 0, 2)]
	if cap <= 0:
		return
	# Too many: the oldest goes first.
	while _marks.size() >= cap:
		var old: Array = _marks.pop_front()
		if is_instance_valid(old[0]):
			old[0].queue_free()
	if _mark_mesh == null:
		_mark_mesh = QuadMesh.new()
		_mark_mesh.size = Vector2(0.17, 0.17)
	if not _mark_mats.has(surface):
		var m := StandardMaterial3D.new()
		m.albedo_color = SURFACES[surface].mark
		m.albedo_texture = _dot()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED  # a hole stays dark in the sun
		m.disable_receive_shadows = true
		_mark_mats[surface] = m
	var mi := MeshInstance3D.new()
	mi.mesh = _mark_mesh
	mi.material_override = _mark_mats[surface]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	collider.add_child(mi)
	# The quad faces +Z: turn it to face out of the surface, a hair off it.
	var up := Vector3.UP if absf(normal.y) < 0.95 else Vector3.FORWARD
	var b := Basis.looking_at(-normal, up).rotated(normal, randf() * TAU)  # each mark turned (only looks)
	var sc := randf_range(0.7, 1.2)
	mi.global_transform = Transform3D(b.scaled(Vector3(sc, sc, sc)), at + normal * 0.006)
	_marks.append([mi, 0.0, sc])


## How many marks are on show (tests).
func mark_count() -> int:
	return _marks.filter(func(m): return is_instance_valid(m[0])).size()


## Runs every frame over at most MARKS_MAX[2] (48) marks: ages them, shrinks the
## old ones away and drops those whose piece is gone.
func _process(delta: float) -> void:
	if _marks.is_empty():
		return
	var keep: Array = []
	for m in _marks:
		if not is_instance_valid(m[0]):
			continue
		m[1] += delta
		var left: float = MARK_LIFE - float(m[1])
		if left <= 0.0:
			m[0].queue_free()
			continue
		if left < MARK_FADE:
			var t := maxf(left / MARK_FADE, 0.01)
			m[0].basis = m[0].basis.orthonormalized().scaled(Vector3.ONE * float(m[2]) * t)
		keep.append(m)
	_marks = keep


## Clears marks and stops the emitters (a new game or a load).
func clear() -> void:
	for m in _marks:
		if is_instance_valid(m[0]):
			m[0].queue_free()
	_marks.clear()
	for layer in _pools:
		for p in _pools[layer]:
			if is_instance_valid(p):
				p.emitting = false
