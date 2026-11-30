extends Node3D
## v2.19.1: what a broken or collapsing piece falls apart into. Each material
## breaks its own way: wood into planks and splintered stubs, scrap metal into
## bent sheets and bars, stone into rough blocks, concrete into slabs and lumps
## with rebar sticking out, brick walls into loose bricks (and glass shards),
## sandbags into bags and clumps. Big pieces throw more and bigger rubble than
## small ones. A rolling cloud of dust in the material's colour spreads along the
## ground and rises, and chunks kick up a puff where they land. Rubble lies a few
## seconds, then sinks into the sand.
##
## Chunks are pooled: at most MAX_CHUNKS rigid bodies are ever made, and a new
## collapse reuses the oldest. Meshes are made once per shape and shared.
## Low quality keeps plain boxes in the piece's colour (as before v2.19.1),
## fewer of them, no ground dust ring and no landing puffs.

const Effects = preload("res://scripts/effects.gd")
const LowPoly = preload("res://scripts/lowpoly.gd")

const LAYER := 32             # physics layer 6: only the world and blasts touch debris
const MAX_CHUNKS := 72
const LIFE := 5.0             # seconds rubble lies (plus up to LIFE_RANDOM)
const LIFE_RANDOM := 1.5
const SINK_TIME := 0.9        # then it sinks into the sand over this long
const VARIANTS := 4           # meshes made per shape
const DUST_POOL := 4          # dust emitters per layer (oldest is reused)

## Machines that break into scrap metal whatever their tier.
const METAL_TYPES := ["generator", "turret", "floodlight", "pumpjack", "crusher", "nail_press",
	"metal_door", "purifier", "weather_station", "switch", "electric_fence", "landing_pad"]

## Each kind of rubble: the shapes it breaks into (with weights), the dust colour,
## the surface whose bits effects.gd throws, and the crash's pitch.
const KINDS := {
	"wood": {"shapes": [["board", 6], ["stub", 3], ["dark_board", 2]], "dust": Color(0.70, 0.58, 0.44), "surface": "wood", "pitch": 1.0},
	"metal": {"shapes": [["sheet", 5], ["bar", 3], ["rust_lump", 2]], "dust": Color(0.56, 0.52, 0.48), "surface": "metal", "pitch": 1.2},
	"stone": {"shapes": [["stone", 6], ["stone_dark", 3], ["block", 2]], "dust": Color(0.72, 0.65, 0.56), "surface": "stone", "pitch": 0.85},
	"concrete": {"shapes": [["lump", 5], ["rebar_lump", 3], ["slab", 2]], "dust": Color(0.80, 0.79, 0.76), "surface": "concrete", "pitch": 0.8},
	"brick": {"shapes": [["brick", 7], ["brick_dark", 4], ["mortar", 2]], "dust": Color(0.74, 0.56, 0.46), "surface": "stone", "pitch": 0.9},
	"glass": {"shapes": [["brick", 6], ["brick_dark", 3], ["shard", 4]], "dust": Color(0.74, 0.56, 0.46), "surface": "stone", "pitch": 1.1},
	"sand": {"shapes": [["bag", 6], ["clump", 3]], "dust": Color(0.84, 0.72, 0.54), "surface": "sand", "pitch": 0.7},
}
## Colours of the parts (plain, shared materials).
const COLOURS := {
	"plank": Color(0.60, 0.43, 0.27), "wood_dark": Color(0.40, 0.27, 0.16), "splinter": Color(0.78, 0.62, 0.42),
	"metal": Color(0.40, 0.42, 0.44), "rust": Color(0.50, 0.28, 0.14),
	"stone": Color(0.50, 0.42, 0.34), "stone_dark": Color(0.36, 0.30, 0.25),
	"concrete": Color(0.55, 0.54, 0.51), "concrete_dark": Color(0.42, 0.41, 0.39),
	"brick": Color(0.62, 0.30, 0.20), "brick_dark": Color(0.50, 0.24, 0.16), "mortar": Color(0.72, 0.66, 0.56),
	"glass": Color(0.72, 0.88, 0.95, 0.45), "cloth": Color(0.70, 0.60, 0.42), "sand": Color(0.78, 0.65, 0.47),
}
## Plain colour per tier for Low (the old boxes).
const TIER_COLOURS := [Color(0.60, 0.43, 0.27), Color(0.40, 0.42, 0.44), Color(0.47, 0.39, 0.31), Color(0.55, 0.54, 0.51)]

var building                  # Building: its terrain keeps chunks above the sand
var effects                   # Effects (may be null): material bits and landing puffs
var quality := -1             # -1: read Settings each time (tests set it)

var _chunks: Array = []       # every RigidBody3D made (at most MAX_CHUNKS)
var _state: Array = []        # per chunk: {on, age, life, vy, landed, scale, sink_from}
var _order: Array = []        # indices of chunks in use, oldest first
var _free: Array = []         # indices of chunks lying idle
var _meshes := {}             # shape -> Array[ArrayMesh]
var _mats := {}               # colour key -> material
var _dust := {}               # "ring"/"cloud" -> Array[CPUParticles3D]
var _dust_next := {}
var _sounds: Array = []       # pooled AudioStreamPlayer3D
var _sound_next := 0
var _crash: AudioStreamWAV
var _check := 0.0
var _puffs_left := 0          # landing puffs this burst may still make


## The quality level in use (Settings unless a test set one).
func level() -> int:
	if quality >= 0:
		return quality
	var s := get_node_or_null("/root/Settings")
	return int(s.fx_level()) if s else 2


## What a piece breaks into: brick walls into bricks (and glass), sandbags into
## bags, machines into scrap, everything else by its tier.
static func kind_for(type: String, tier: int) -> String:
	if type == "brick_wall":
		return "brick"
	if type == "glass_window":
		return "glass"
	if type.begins_with("sandbag"):
		return "sand"
	if type in METAL_TYPES and tier <= 1:
		return "metal"
	return ["wood", "metal", "stone", "concrete"][clampi(tier, 0, 3)]


## How many chunks a piece of this size breaks into, by quality.
static func chunk_count(size: Vector3, q: int) -> int:
	var vol := size.x * size.y * size.z
	var face := maxf(size.x * size.y, maxf(size.x * size.z, size.y * size.z))
	var n := clampi(int(round(3.0 + face * 0.9 + vol * 0.6)), 3, 14)
	if q <= 0:
		return mini(n, 6)
	if q == 1:
		return maxi(3, int(round(n * 0.7)))
	return n


## A piece of `type` and `tier` at transform `xf` breaks apart. `bounds` is
## [size, centre] from Building.piece_bounds; `skip` is the piece's own body,
## which the chunks start inside of.
func burst(type: String, tier: int, xf: Transform3D, bounds: Array, skip: Node = null) -> void:
	if not is_inside_tree():
		return
	var size: Vector3 = bounds[0]
	var centre: Vector3 = xf * (bounds[1] as Vector3)
	var kind := kind_for(type, tier)
	var spec: Dictionary = KINDS[kind]
	var q := level()
	var rng := RandomNumberGenerator.new()  # rubble is short-lived: plain randomness is fine
	rng.randomize()
	var n := chunk_count(size, q)
	# Bigger pieces break into bigger rubble (a wall's planks, a chest's slats).
	var big := clampf(maxf(size.x, maxf(size.y, size.z)) / 3.0, 0.45, 1.0)
	var terrain = building.terrain if building else null
	_puffs_left = 0 if q <= 0 else (3 if q == 1 else 5)
	for i in n:
		var c := _take()
		var st: Dictionary = _state[c]
		var body: RigidBody3D = _chunks[c]
		var mi: MeshInstance3D = body.get_child(0)
		var col: CollisionShape3D = body.get_child(1)
		var mesh: Mesh
		var s := rng.randf_range(0.75, 1.15) * big
		if q <= 0:
			mesh = _low_box(tier if kind_for(type, tier) != "brick" else -1, rng)
			s = 1.0
		else:
			mesh = _pick(spec.shapes, rng)
		mi.mesh = mesh
		mi.scale = Vector3.ONE * s
		var box := mesh.get_aabb()
		(col.shape as BoxShape3D).size = (box.size * s).max(Vector3.ONE * 0.05)
		col.position = box.get_center() * s
		body.mass = clampf(box.size.x * box.size.y * box.size.z * s * s * s * 400.0, 1.0, 12.0)
		if skip and is_instance_valid(skip) and skip is PhysicsBody3D:
			body.add_collision_exception_with(skip)
			st.skip = skip
		var local: Vector3 = (bounds[1] as Vector3) + Vector3(rng.randf_range(-0.45, 0.45) * size.x, rng.randf_range(-0.4, 0.4) * size.y, rng.randf_range(-0.45, 0.45) * size.z)
		var at: Vector3 = xf * local
		if terrain:
			# Never start inside the sand (foundations reach below it), or it drops through.
			at.y = maxf(at.y, terrain.surface_height(at.x, at.z) + 0.35)
		body.global_position = at
		body.rotation = Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
		# Outwards from the middle and a little up: it bursts, then tumbles down.
		var out := at - centre
		out.y = 0.0
		out = out.normalized() if out.length() > 0.05 else Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized()
		body.linear_velocity = out * rng.randf_range(0.6, 2.6) + Vector3(0, rng.randf_range(0.3, 2.2), 0)
		body.angular_velocity = Vector3(rng.randf_range(-7, 7), rng.randf_range(-7, 7), rng.randf_range(-7, 7))
		st.age = 0.0
		st.life = LIFE + rng.randf_range(0.0, LIFE_RANDOM)
		st.vy = 0.0
		st.landed = false
		st.scale = s
		st.sink_from = -1.0
	_dust_cloud(kind, centre, size, xf, q)
	if effects and is_instance_valid(effects) and q > 0:
		effects.hit(centre, Vector3.UP, spec.surface, null, 1.6 if q == 2 else 1.0)
	_play(xf.origin, float(spec.pitch) * rng.randf_range(0.9, 1.08))


## How many chunks are lying about or falling (tests).
func active_count() -> int:
	return _order.size()


## How many rigid bodies were ever made (tests: the pool doesn't grow past MAX_CHUNKS).
func made_count() -> int:
	return _chunks.size()


## The chunks in use (tests).
func active_chunks() -> Array:
	return _order.map(func(i): return _chunks[i])


## Puts every chunk away (loading a game).
func clear() -> void:
	for i in _order.duplicate():
		_put_away(i)


# --- Pool ---------------------------------------------------------------------

func _take() -> int:
	var i: int
	if not _free.is_empty():
		i = _free.pop_back()
	elif _chunks.size() < MAX_CHUNKS:
		i = _chunks.size()
		_chunks.append(_make_chunk())
		_state.append({})
	else:
		i = _order[0]  # too many at once (a big collapse): the oldest goes first
		_put_away(i)
		_free.erase(i)
	var body: RigidBody3D = _chunks[i]
	body.visible = true
	body.freeze = false
	body.collision_layer = LAYER
	body.collision_mask = 1  # not each other: they start out overlapping
	body.sleeping = false
	body.add_to_group("debris")
	_state[i] = {"on": true, "skip": null}
	_order.append(i)
	return i


func _make_chunk() -> RigidBody3D:
	var body := RigidBody3D.new()
	body.continuous_cd = true  # thin chunks falling from upstairs mustn't pass through the sand
	body.collision_layer = 0
	body.collision_mask = 0
	var pm := PhysicsMaterial.new()
	pm.friction = 0.9
	pm.bounce = 0.12
	body.physics_material_override = pm
	body.angular_damp = 0.6
	var mi := MeshInstance3D.new()
	body.add_child(mi)
	var col := CollisionShape3D.new()
	col.shape = BoxShape3D.new()
	body.add_child(col)
	add_child(body)
	return body


func _put_away(i: int) -> void:
	var body: RigidBody3D = _chunks[i]
	var st: Dictionary = _state[i]
	var skip = st.get("skip")
	if skip != null and is_instance_valid(skip):
		body.remove_collision_exception_with(skip)
	_state[i] = {"on": false}
	body.remove_from_group("debris")
	body.freeze = true
	body.collision_layer = 0
	body.collision_mask = 0
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.visible = false
	_order.erase(i)
	if not i in _free:
		_free.append(i)


## Rubble lies, lands with a puff, then sinks into the sand; a safety net puts
## away chunks that slipped under it. Runs every physics frame over the chunks in
## use (at most MAX_CHUNKS = 72).
func _physics_process(delta: float) -> void:
	if _order.is_empty():
		return
	_check -= delta
	var terrain = building.terrain if building else null
	var check_sand := _check <= 0.0 and terrain != null
	if check_sand:
		_check = 0.5
	for i in _order.duplicate():
		var st: Dictionary = _state[i]
		var body: RigidBody3D = _chunks[i]
		st.age += delta
		if st.sink_from < 0.0:
			var vy := body.linear_velocity.y
			if not st.landed and st.vy < -2.5 and vy > st.vy * 0.4:
				st.landed = true
				_landing_puff(body.global_position)
			st.vy = vy
			if check_sand and body.global_position.y < terrain.surface_height(body.global_position.x, body.global_position.z) - 1.0:
				_put_away(i)
				continue
			if st.age >= st.life:
				# Done lying about: stop it and let it sink into the sand.
				body.freeze = true
				body.remove_from_group("debris")
				body.collision_layer = 0
				st.sink_from = body.global_position.y
				st.sink_age = 0.0
			continue
		st.sink_age += delta
		var t := clampf(st.sink_age / SINK_TIME, 0.0, 1.0)
		body.global_position.y = st.sink_from - 0.35 * t * t
		(body.get_child(0) as Node3D).scale = Vector3.ONE * st.scale * (1.0 - 0.75 * t)
		if t >= 1.0:
			_put_away(i)


func _landing_puff(at: Vector3) -> void:
	if _puffs_left <= 0 or effects == null or not is_instance_valid(effects):
		return
	_puffs_left -= 1
	effects.hit(at, Vector3.UP, "sand", null, 0.35)


# --- Dust ---------------------------------------------------------------------

## A ring of dust that rolls out along the ground from the foot of the piece,
## and a cloud that rises off it, in the material's colour. On Low: a small
## cloud only.
func _dust_cloud(kind: String, centre: Vector3, size: Vector3, xf: Transform3D, q: int) -> void:
	var col: Color = KINDS[kind].dust
	var spread := Vector3(size.x, 0.0, size.z).length()
	var k := 1.0 if q >= 2 else (0.6 if q == 1 else 0.4)
	var cloud := _dust_emitter("cloud")
	cloud.global_position = centre
	cloud.emission_box_extents = (xf.basis * (size * 0.5)).abs() + Vector3(0.1, 0.1, 0.1)
	cloud.amount = maxi(6, int((14 + spread * 4.0) * k))
	cloud.color = Color(col.r, col.g, col.b, 0.55)
	cloud.restart()
	cloud.emitting = true
	if q <= 0:
		return
	var ring := _dust_emitter("ring")
	var foot := centre
	if building and building.terrain:
		foot.y = building.terrain.surface_height(centre.x, centre.z) + 0.15
	ring.global_position = foot
	ring.emission_box_extents = Vector3(size.x * 0.4, 0.05, size.z * 0.4)
	ring.amount = maxi(6, int((10 + spread * 4.0) * k))
	ring.color = Color(col.r, col.g, col.b, 0.6)
	ring.initial_velocity_max = 2.4 + spread * 0.35
	ring.restart()
	ring.emitting = true


func _dust_emitter(layer: String) -> CPUParticles3D:
	if not _dust.has(layer):
		_dust[layer] = []
		_dust_next[layer] = 0
	var pool: Array = _dust[layer]
	var i: int = _dust_next[layer]
	_dust_next[layer] = (i + 1) % DUST_POOL
	if i < pool.size() and is_instance_valid(pool[i]):
		return pool[i]
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.explosiveness = 0.85
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.angle_min = 0.0
	p.angle_max = 360.0
	p.color_ramp = Effects._ramp(0.0, 1.0, 0.0)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.disable_receive_shadows = true
	mat.albedo_texture = Effects._dot()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX  # lit: dark dust at night
	var q := QuadMesh.new()
	q.material = mat
	if layer == "ring":
		# Rolls out low along the ground, slowing, swelling as it goes.
		p.lifetime = 2.4
		p.direction = Vector3(1, 0.08, 0)
		p.spread = 180.0
		p.flatness = 0.85
		p.initial_velocity_min = 1.2
		p.initial_velocity_max = 3.0
		p.damping_min = 1.0
		p.damping_max = 1.6
		p.gravity = Vector3(0, 0.15, 0)
		q.size = Vector2(1.0, 1.0)
		p.scale_amount_min = 0.7
		p.scale_amount_max = 1.3
		p.scale_amount_curve = Effects._curve(0.6, 1.4, 2.0)
	else:
		# Rises off the falling piece and hangs a while.
		p.lifetime = 2.8
		p.direction = Vector3.UP
		p.spread = 50.0
		p.initial_velocity_min = 0.3
		p.initial_velocity_max = 1.3
		p.damping_min = 0.6
		p.damping_max = 1.2
		p.gravity = Vector3(0, 0.25, 0)
		q.size = Vector2(1.1, 1.1)
		p.scale_amount_min = 0.6
		p.scale_amount_max = 1.4
		p.scale_amount_curve = Effects._curve(0.5, 1.2, 1.9)
	p.mesh = q
	add_child(p)
	if i < pool.size():
		pool[i] = p
	else:
		pool.append(p)
	return p


# --- Sound --------------------------------------------------------------------

func _play(at: Vector3, pitch: float) -> void:
	var snd: AudioStreamPlayer3D
	if _sounds.size() < 3:
		snd = AudioStreamPlayer3D.new()
		snd.stream = _crash_sound()
		snd.unit_size = 10.0
		snd.max_distance = 70.0
		add_child(snd)
		_sounds.append(snd)
	else:
		snd = _sounds[_sound_next]
		_sound_next = (_sound_next + 1) % _sounds.size()
	snd.global_position = at
	snd.pitch_scale = pitch
	snd.play()


## Generated crash: a burst of crackling noise over a low rumble.
func _crash_sound() -> AudioStreamWAV:
	if _crash:
		return _crash
	var rate := 22050
	var n := int(rate * 1.1)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var lp := 0.0
	for i in n:
		var t := float(i) / rate
		lp += (rng.randf_range(-1, 1) - lp) * 0.08
		var crackle := rng.randf_range(-1, 1) * (1.0 if rng.randf() < 0.08 else 0.25) * exp(-t * 5.0)
		var s := (lp * 2.2 * exp(-t * 2.5) + crackle * 0.6 + sin(TAU * 55.0 * t) * 0.4 * exp(-t * 4.0)) * minf(t / 0.005, 1.0)
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 28000.0))
	_crash = AudioStreamWAV.new()
	_crash.format = AudioStreamWAV.FORMAT_16_BITS
	_crash.mix_rate = rate
	_crash.data = data
	return _crash


# --- Shapes -------------------------------------------------------------------

func _mat(key: String) -> Material:
	if not _mats.has(key):
		var c: Color = COLOURS[key]
		var m := LowPoly.material(c, 0.55 if key == "metal" else (0.1 if key == "glass" else 0.95))
		if c.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats[key] = m
	return _mats[key]


## One of a kind's shapes, picked by weight, in one of its variants.
func _pick(shapes: Array, rng: RandomNumberGenerator) -> Mesh:
	var total := 0
	for s in shapes:
		total += int(s[1])
	var r := rng.randi_range(1, total)
	var name: String = shapes[0][0]
	for s in shapes:
		r -= int(s[1])
		if r <= 0:
			name = s[0]
			break
	return _variants(name)[rng.randi_range(0, VARIANTS - 1)]


## Low: a plain box in the tier's colour (tier -1: brick).
func _low_box(tier: int, rng: RandomNumberGenerator) -> Mesh:
	var key := "low_%d_%d" % [tier, rng.randi_range(0, VARIANTS - 1)]
	if not _meshes.has(key):
		var r := RandomNumberGenerator.new()
		r.seed = hash(key)
		var size := Vector3(r.randf_range(0.2, 0.7), r.randf_range(0.12, 0.3), r.randf_range(0.14, 0.3))
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_hull(st, _box_corners(size, Vector3.ZERO))
		var mat := LowPoly.material(COLOURS.brick if tier < 0 else TIER_COLOURS[clampi(tier, 0, 3)])
		var mesh := ArrayMesh.new()
		_commit(st, mesh, mat)
		_meshes[key] = mesh
	return _meshes[key]


## The variants of a shape, made once (seeded, so they look the same each game).
func _variants(name: String) -> Array:
	if _meshes.has(name):
		return _meshes[name]
	var list: Array = []
	for v in VARIANTS:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(name) + v * 7919
		list.append(_build(name, rng))
	_meshes[name] = list
	return list


func _build(name: String, rng: RandomNumberGenerator) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	match name:
		"board", "dark_board":
			# A plank with splintered ends.
			var l := rng.randf_range(0.7, 1.5)
			var c := _box_corners(Vector3(l, 0.05, rng.randf_range(0.16, 0.24)), Vector3.ZERO)
			for i in 8:
				c[i].x += signf(c[i].x) * rng.randf_range(-0.12, 0.08)
			_one(st, mesh, c, _mat("plank" if name == "board" else "wood_dark"))
			if rng.randf() < 0.6:  # a nail or a pale splinter sticking out
				_one(st, mesh, _box_corners(Vector3(0.22, 0.03, 0.03), Vector3(l * 0.45, 0.03, 0.03)), _mat("splinter"))
		"stub":
			_one(st, mesh, _rough(Vector3(rng.randf_range(0.3, 0.5), rng.randf_range(0.1, 0.18), rng.randf_range(0.14, 0.22)), 0.25, rng), _mat("plank"))
		"sheet":
			# A bent sheet: two panels at an angle.
			var w := rng.randf_range(0.5, 0.85)
			var d := rng.randf_range(0.35, 0.6)
			var bend := rng.randf_range(0.3, 0.9)
			var a := _box_corners(Vector3(w * 0.5, 0.03, d), Vector3(-w * 0.25, 0, 0))
			var b := _box_corners(Vector3(w * 0.5, 0.03, d), Vector3(w * 0.25, 0, 0))
			for i in 8:
				var x: float = b[i].x
				b[i] = Vector3(x * cos(bend), b[i].y + x * sin(bend), b[i].z)
			var m := _mat("metal" if rng.randf() < 0.65 else "rust")
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			_hull(st, a)
			_hull(st, b)
			_commit(st, mesh, m)
		"bar":
			_one(st, mesh, _box_corners(Vector3(rng.randf_range(0.6, 1.2), 0.07, 0.07), Vector3.ZERO), _mat("rust" if rng.randf() < 0.5 else "metal"))
		"rust_lump":
			_one(st, mesh, _rough(Vector3(0.3, 0.16, 0.25), 0.3, rng), _mat("rust"))
		"stone", "stone_dark":
			_one(st, mesh, _rough(Vector3(rng.randf_range(0.3, 0.55), rng.randf_range(0.22, 0.38), rng.randf_range(0.25, 0.45)), 0.3, rng), _mat(name))
		"block":
			_one(st, mesh, _rough(Vector3(0.5, 0.26, 0.3), 0.08, rng), _mat("stone"))
		"lump":
			_one(st, mesh, _rough(Vector3(rng.randf_range(0.3, 0.55), rng.randf_range(0.2, 0.35), rng.randf_range(0.25, 0.45)), 0.3, rng), _mat("concrete" if rng.randf() < 0.6 else "concrete_dark"))
		"rebar_lump":
			_one(st, mesh, _rough(Vector3(0.45, 0.25, 0.35), 0.28, rng), _mat("concrete"))
			for j in rng.randi_range(1, 2):  # rusty rebar poking out
				var off := Vector3(rng.randf_range(-0.1, 0.1), rng.randf_range(-0.05, 0.05), 0)
				var bar := _box_corners(Vector3(0.035, 0.035, rng.randf_range(0.4, 0.6)), off + Vector3(0, 0, 0.3))
				var tilt := rng.randf_range(-0.4, 0.4)
				for i in 8:
					bar[i] = Vector3(bar[i].x + bar[i].z * tilt, bar[i].y, bar[i].z)
				_one(st, mesh, bar, _mat("rust"))
		"slab":
			_one(st, mesh, _rough(Vector3(rng.randf_range(0.6, 0.9), 0.12, rng.randf_range(0.45, 0.7)), 0.12, rng), _mat("concrete_dark"))
		"brick", "brick_dark":
			_one(st, mesh, _rough(Vector3(0.26, 0.1, 0.13), 0.05, rng), _mat(name))
			if rng.randf() < 0.5:  # mortar still stuck to it
				_one(st, mesh, _box_corners(Vector3(0.24, 0.025, 0.12), Vector3(0, 0.06, 0)), _mat("mortar"))
		"mortar":
			_one(st, mesh, _rough(Vector3(0.2, 0.08, 0.14), 0.35, rng), _mat("mortar"))
		"shard":
			# A thin triangle of glass.
			var p := [Vector3(-0.15, 0, -0.1), Vector3(0.18, 0, -0.06), Vector3(rng.randf_range(-0.05, 0.1), 0, 0.2)]
			var c: Array = []
			for y in [-0.01, 0.01]:
				for v in p:
					c.append(v + Vector3(0, y, 0))
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for tri in [[0, 2, 1], [3, 4, 5], [0, 1, 4], [0, 4, 3], [1, 2, 5], [1, 5, 4], [2, 0, 3], [2, 3, 5]]:
				for k in tri:
					st.add_vertex(c[k])
			_commit(st, mesh, _mat("glass"))
		"bag":
			var c := _rough(Vector3(0.5, 0.18, 0.32), 0.06, rng)
			_one(st, mesh, c, _mat("cloth"))
		"clump":
			_one(st, mesh, _rough(Vector3(0.3, 0.14, 0.26), 0.35, rng), _mat("sand"))
	return mesh


## One closed hull from 8 corners into its own surface on mesh.
func _one(st: SurfaceTool, mesh: ArrayMesh, corners: Array, mat: Material) -> void:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_hull(st, corners)
	_commit(st, mesh, mat)


func _commit(st: SurfaceTool, mesh: ArrayMesh, mat: Material) -> void:
	st.generate_normals()  # each face its own normals: flat, low-poly
	st.set_material(mat)
	st.commit(mesh)


## The 8 corners of a box of `size` around `at`: index bits are x, y, z (0 = minus side).
static func _box_corners(size: Vector3, at: Vector3) -> Array:
	var c: Array = []
	for i in 8:
		c.append(at + Vector3((1 if i & 1 else -1) * size.x * 0.5, (1 if i & 2 else -1) * size.y * 0.5, (1 if i & 4 else -1) * size.z * 0.5))
	return c


## A box with its corners pushed about by up to `jitter` of its size: a rough chunk.
static func _rough(size: Vector3, jitter: float, rng: RandomNumberGenerator) -> Array:
	var c := _box_corners(size, Vector3.ZERO)
	for i in 8:
		c[i] += Vector3(rng.randf_range(-jitter, jitter) * size.x, rng.randf_range(-jitter, jitter) * size.y, rng.randf_range(-jitter, jitter) * size.z) * 0.5
	return c


## Six faces (two triangles each, facing out) from 8 corners in _box_corners order.
static func _hull(st: SurfaceTool, c: Array) -> void:
	# Each face: four corners going round counter-clockwise seen from outside.
	for f in [[0, 2, 6, 4], [1, 5, 7, 3], [0, 4, 5, 1], [2, 3, 7, 6], [0, 1, 3, 2], [4, 6, 7, 5]]:
		for t in [[f[0], f[1], f[2]], [f[0], f[2], f[3]]]:
			for k in t:
				st.add_vertex(c[k])
