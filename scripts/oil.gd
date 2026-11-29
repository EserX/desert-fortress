extends Node3D
## v2.10.7: oil, the big money maker. Black oil seeps lie in the sand: one in
## the base zone and one beside each oasis (inside its outpost zone once you
## claim it). An oil pumpjack (bought by drone) built on a seep pumps crude oil
## while it has generator power; the market at the shop terminal buys it.
## A seep never runs dry, but the market's price falls the more you sell in a
## day (market.gd's glut), so more pumps mean more trips, not endless cash.
## Where the seeps lie comes from the world seed (and the oases, which come from
## it too), so the same world has the same seeps. Nothing here is saved.
## building.gd checks a pumpjack stands on a seep (`seeps`), power.gd calls
## draw() before each work step, main.gd shows prompt() on E.

const LowPoly = preload("res://scripts/lowpoly.gd")

const CELL := 2.0              # building.gd's grid: a seep sits in the middle of a square
const BASE_MIN := 13.0         # the base seep lies this far from the flag...
const BASE_MAX := 20.0         # ...and no further (inside the 26 m zone)
const WELL_CLEAR := 7.0        # and this far from the main well
const PROP_CLEAR := 3.0        # nothing (rock, wreck) this close to a seep
const OASIS_DIST := 12.0       # an oasis seep lies this far from its pond, past the marker post
const PATCH_R := 1.7           # the black patch's size
const BUBBLE_NEAR := 45.0      # bubbles only move while you are this close

## Seep centres (Vector3, y = ground). Index 0 is the base seep; then one per
## oasis, in oases.list order (`oasis` in _info says which).
var seeps: Array = []
## Per seep: {"oasis": index in oases.list or -1}.
var info: Array = []
var terrain  # Terrain
var player: Node3D
var _bubbles: Array = []  # per seep: Array of MeshInstance3D
var _t := 0.0
var _mat_oil: StandardMaterial3D
var _mat_sheen: StandardMaterial3D


# --- Where they lie -----------------------------------------------------------------

## The square a world point is in, and that square's centre (y = 0).
static func cell_center(x: float, z: float) -> Vector3:
	return Vector3((floor(x / CELL) + 0.5) * CELL, 0.0, (floor(z / CELL) + 0.5) * CELL)


## Seep centres for a world: the base one, then one per oasis (`oases`: oases.list).
## `avoid`: prop positions (Vector3s). `ground`: has surface_height(x, z).
static func find_seeps(seed_value: int, ground: Object, oases: Array, avoid: Array, well := Vector2(3.2, -2.8)) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("oil:%d" % seed_value)
	var out: Array = []
	var base := Vector3.INF
	for attempt in 200:
		var a := rng.randf() * TAU
		var r := rng.randf_range(BASE_MIN, BASE_MAX)
		var c := cell_center(cos(a) * r, sin(a) * r)
		var flat := Vector2(c.x, c.z)
		if flat.length() < BASE_MIN - 1.5 or flat.length() > BASE_MAX + 1.5 or flat.distance_to(well) < WELL_CLEAR:
			continue
		if _near_any(c, avoid, PROP_CLEAR):
			continue
		base = c
		break
	if base == Vector3.INF:  # a very rocky base: take the first spot that fits the ring
		base = cell_center(BASE_MIN + 1.0, 0.0)
	out.append(base)
	for o in oases:
		var pond: Vector3 = o.pos
		var post: Vector3 = o.get("post_pos", pond + Vector3(5, 0, 0))
		var dir := Vector2(post.x - pond.x, post.z - pond.z).normalized()
		if dir == Vector2.ZERO:
			dir = Vector2.RIGHT
		var turn := rng.randf_range(-0.45, 0.45)
		var d := dir.rotated(turn) * OASIS_DIST
		out.append(cell_center(pond.x + d.x, pond.z + d.y))
	for i in out.size():
		var p: Vector3 = out[i]
		out[i] = Vector3(p.x, ground.surface_height(p.x, p.z), p.z)
	return out


static func _near_any(c: Vector3, pts: Array, r: float) -> bool:
	for v in pts:  # a few hundred props, a few tries, once per world
		if v is Vector3 and absf(v.x - c.x) < r and absf(v.z - c.z) < r:
			return true
	return false


## Index of the seep whose square holds world point p (flat), or -1.
func seep_at(p: Vector3) -> int:
	var c := cell_center(p.x, p.z)
	for i in seeps.size():
		if absf(seeps[i].x - c.x) < 0.1 and absf(seeps[i].z - c.z) < 0.1:
			return i
	return -1


## The nearest seep to p and how far it is: [index, metres] ([-1, INF] with none).
func nearest(p: Vector3) -> Array:
	var best := -1
	var bd := INF
	for i in seeps.size():
		var d := Vector2(p.x, p.z).distance_to(Vector2(seeps[i].x, seeps[i].z))
		if d < bd:
			bd = d
			best = i
	return [best, bd]


## "north-east" for a flat direction from a to b.
static func compass(from: Vector3, to: Vector3) -> String:
	var v := Vector2(to.x - from.x, to.z - from.z)
	if v.length() < 0.5:
		return "here"
	var a := fposmod(atan2(v.x, -v.y), TAU)  # 0 = north (-z), clockwise
	return ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"][int(round(a / (TAU / 8.0))) % 8]


# --- Setting up ---------------------------------------------------------------------

## Finds and draws this world's seeps. `oases`: oases.list; `avoid`: props.
func setup(seed_value: int, oases: Array, avoid: Array) -> void:
	for c in get_children():
		c.queue_free()
	_bubbles = []
	seeps = find_seeps(seed_value, terrain, oases, avoid)
	info = [{"oasis": -1}]
	for i in oases.size():
		info.append({"oasis": i})
	# Rough enough not to mirror the sky (a glossy black reads as water from afar).
	_mat_oil = LowPoly.material(Color(0.035, 0.03, 0.025), 0.6)
	_mat_oil.metallic_specular = 0.2
	_mat_sheen = LowPoly.material(Color(0.09, 0.07, 0.1), 0.45)
	_mat_sheen.metallic_specular = 0.45
	for m in [_mat_oil, _mat_sheen]:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED  # flat patches, seen from above either way
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("oil_look:%d" % seed_value)
	for i in seeps.size():
		_build(seeps[i], rng)


## True if a seep should be on the map: the base one always, an oasis one once
## you've found that oasis (`oases`: oases.list).
func known(i: int, oases: Array) -> bool:
	if i < 0 or i >= info.size():
		return false
	var o: int = info[i].oasis
	return o < 0 or (o < oases.size() and oases[o].get("found", false))


## One seep: a ragged black patch on the sand that follows the ground, a few
## darker stains round it, bubbles that swell and pop, and an old survey stake
## with a faded orange rag so you can spot it from afar.
func _build(c: Vector3, rng: RandomNumberGenerator) -> void:
	var root := Node3D.new()
	root.position = c
	add_child(root)
	root.add_child(_patch(c, PATCH_R, 11, rng, _mat_oil, 0.04, c.y))
	for k in 3:
		var a := rng.randf() * TAU
		var off := Vector2(cos(a), sin(a)) * rng.randf_range(1.2, 1.9)
		var stain := _patch(c + Vector3(off.x, 0, off.y), rng.randf_range(0.35, 0.6), 6, rng, _mat_oil, 0.035, c.y)
		stain.position = Vector3(off.x, 0, off.y)
		root.add_child(stain)
	var sheen := _patch(c, 0.7, 7, rng, _mat_sheen, 0.05, c.y)
	root.add_child(sheen)
	var bubbles: Array = []
	for k in 3:
		var b := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.09
		s.height = 0.12
		s.radial_segments = 6
		s.rings = 3
		b.mesh = LowPoly.flat(s)
		b.material_override = _mat_oil
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.1, 0.9)
		b.position = Vector3(cos(a) * r, _h(c, cos(a) * r, sin(a) * r) + 0.03, sin(a) * r)
		b.set_meta("phase", rng.randf() * TAU)
		b.set_meta("speed", rng.randf_range(0.6, 1.1))
		root.add_child(b)
		bubbles.append(b)
	_bubbles.append(bubbles)
	# The survey stake, at the patch's edge.
	var sa := rng.randf() * TAU
	var sp := Vector3(cos(sa) * 2.3, 0, sin(sa) * 2.3)
	sp.y = _h(c, sp.x, sp.z)
	var stake := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.06, 1.5, 0.06)
	stake.mesh = bm
	stake.material_override = LowPoly.material(Color(0.42, 0.3, 0.18))
	stake.position = sp + Vector3(0, 0.72, 0)
	stake.rotation.z = rng.randf_range(-0.1, 0.1)
	root.add_child(stake)
	var rag := MeshInstance3D.new()
	var rm := BoxMesh.new()
	rm.size = Vector3(0.36, 0.2, 0.02)
	rag.mesh = rm
	rag.material_override = LowPoly.material(Color(0.85, 0.42, 0.12))
	rag.position = sp + Vector3(0.2, 1.32, 0)
	root.add_child(rag)


## Height of the ground at seep-local x, z, relative to the seep centre.
func _h(c: Vector3, x: float, z: float) -> float:
	return terrain.surface_height(c.x + x, c.z + z) - c.y if terrain else 0.0


## A ragged flat fan of `n` points round `centre` (world), each lifted `lift`
## above the sand under it, so it lies on dunes without sinking in. Its heights
## are relative to `parent_y` (the seep root's height).
func _patch(centre: Vector3, r: float, n: int, rng: RandomNumberGenerator, mat: Material, lift: float, parent_y: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var ring: Array = []
	for k in n:
		var a := k * TAU / n + rng.randf_range(-0.2, 0.2)
		var rr := r * rng.randf_range(0.7, 1.15)
		var x := cos(a) * rr
		var z := sin(a) * rr
		var g: float = terrain.surface_height(centre.x + x, centre.z + z) if terrain else parent_y
		ring.append(Vector3(x, g - parent_y + lift, z))
	var gm: float = terrain.surface_height(centre.x, centre.z) if terrain else parent_y
	var mid := Vector3(0, gm - parent_y + lift + 0.01, 0)
	for k in n:
		st.add_vertex(mid)
		st.add_vertex(ring[(k + 1) % n])
		st.add_vertex(ring[k])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _process(delta: float) -> void:
	_t += delta
	if player == null or not is_instance_valid(player):
		return
	# A handful of seeps with three bubbles each, every frame, only near you.
	for i in mini(_bubbles.size(), seeps.size()):
		if player.global_position.distance_to(seeps[i]) > BUBBLE_NEAR:
			continue
		for b in _bubbles[i]:
			if not is_instance_valid(b):
				continue
			var ph: float = fposmod(_t * float(b.get_meta("speed")) + float(b.get_meta("phase")), TAU) / TAU
			# Swells slowly, then pops (a quick shrink) and rests.
			var s := 0.0
			if ph < 0.7:
				s = ph / 0.7
			elif ph < 0.75:
				s = 1.0 - (ph - 0.7) / 0.05
			b.scale = Vector3.ONE * maxf(s, 0.01) * 1.4


# --- The pumpjack ------------------------------------------------------------------

## Tops a pumpjack's well up from the seep under it (a seep never runs dry).
## Returns how much was drawn (0 off a seep).
func draw(building, rec: Dictionary) -> int:
	if rec.is_empty() or not is_instance_valid(rec.get("node")) or seep_at(rec.node.global_position) < 0:
		return 0
	var n: int = building.MACHINE_IN_MAX - int(rec.input)
	if n > 0:
		rec.input += n
	return maxi(n, 0)


## "Oil pumpjack (running): 4 cans of crude oil ready   [E] Take the crude oil"
static func prompt(building, rec: Dictionary) -> String:
	var m: Dictionary = building.MACHINES.pumpjack
	var state := "running"
	if rec.input < m.need:
		state = "dry: build it on an oil seep"
	elif rec.output + m.make > building.MACHINE_OUT_MAX:
		state = "full"
	elif not rec.powered:
		state = "no power: cable it to a generator"
	var n := int(rec.output)
	var text := "Oil pumpjack (%s): %d %s of crude oil ready" % [state, n, "can" if n == 1 else "cans"]
	if preload("res://scripts/chest_feed.gd").chest_for(building, rec) != "":
		text += ", feeding the chest next to it"
	if n > 0:
		return text + "\n[E] Take the crude oil (sell it at the shop terminal's market)"
	return text + "\nPumps a can of crude oil every %d s while it has power" % int(m.secs)
