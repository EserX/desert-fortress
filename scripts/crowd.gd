extends RefCounted
## v2.13 mutant groups: keeps a pack of mutants from stacking on one spot.
## Owned by the mutant manager (mutants.gd), refreshed a few times a second.
## - Separation: each mutant steers away from friends closer than SEP_RADIUS
##   (a 2 m grid keeps the neighbour lookup cheap).
## - Surround slots: mutants chasing you within SLOT_RANGE get a spot on a ring
##   round you, spread out so they come at you from all sides. The ring has
##   room for about 8; the rest wait on an outer ring and step in when one falls.
## - Line of fire: a Spitter only lobs acid when no friend stands in the way.
## The maths is in static functions so the tests can check it without physics.

const CELL := 2.0           # grid cell size for neighbour lookups (m)
const SEP_RADIUS := 1.25    # friends closer than this push each other apart (m, x the mutant's size)
const SLOT_RANGE := 7.0     # chasers closer than this to you get a surround slot (m)
const RING := [1.25, 2.4]   # ring radii round you (m)
const SPACING := 1.0        # room each mutant gets on a ring (m of arc)
const FIRE_CLEAR := 0.65    # a friend this close to the line of fire blocks it (m)
const REFRESH := 0.2        # how often slots are worked out again (s)

var _grid := {}             # Vector2i -> Array of mutants
var _slots := {}            # mutant instance id -> Vector2(angle, radius) round the player
var _t := 0.0


## Called every physics frame by the manager with the living mutants (a few
## dozen at most) and the player. Rebuilds the grid each frame (one pass) and
## the slots every REFRESH seconds.
func update(delta: float, alive: Array, player: Node3D) -> void:
	_grid.clear()
	for m in alive:  # every living mutant, once per physics frame
		var c := cell_of(m.global_position)
		if not _grid.has(c):
			_grid[c] = []
		_grid[c].append(m)
	_t -= delta
	if _t <= 0.0:
		_t = REFRESH
		refresh_slots(alive, player)


static func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


## The mutants in the cells round p (up to 9 cells).
func neighbours(p: Vector3) -> Array:
	var out := []
	var c := cell_of(p)
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			var k := Vector2i(c.x + dx, c.y + dz)
			if _grid.has(k):
				out.append_array(_grid[k])
	return out


## The way mutant m should lean to keep its distance from friends (flat, its
## length grows from 0 to about 1 per friend as they get closer).
func separation(m: Node3D) -> Vector3:
	var others: Array[Vector3] = []
	for o in neighbours(m.global_position):
		if o != m and is_instance_valid(o):
			others.append(o.global_position)
	return push_apart(m.global_position, others, SEP_RADIUS * _size(m))


## Sum of pushes away from each spot in others closer than radius (flat).
## Two mutants on exactly the same spot are split along a fixed direction
## (by position) so the result is repeatable.
static func push_apart(p: Vector3, others: Array[Vector3], radius: float) -> Vector3:
	var out := Vector3.ZERO
	for o in others:
		var away := Vector3(p.x - o.x, 0.0, p.z - o.z)
		var d := away.length()
		if d >= radius:
			continue
		if d < 0.01:
			var a := fposmod(p.x * 12.9898 + p.z * 78.233, TAU)
			away = Vector3(cos(a), 0, sin(a))
			d = 0.01
		out += away / d * (1.0 - d / radius)
	return out


static func _size(m: Node) -> float:
	var sc = m.get("stats").get("scale") if m.get("stats") is Dictionary else null
	return maxf(sc.x, sc.z) if sc is Vector3 else 1.0


## Works out the surround slots for every chaser near the player.
func refresh_slots(alive: Array, player: Node3D) -> void:
	_slots.clear()
	if player == null or not is_instance_valid(player):
		return
	var pp := player.global_position
	var angles: Array[float] = []
	var dists: Array[float] = []
	var who: Array = []
	for m in alive:  # every living mutant, every REFRESH seconds
		if not m.get("wants_slot"):
			continue
		var to: Vector3 = m.global_position - pp
		var d := Vector2(to.x, to.z).length()
		if d > SLOT_RANGE:
			continue
		who.append(m)
		angles.append(atan2(to.z, to.x))
		dists.append(d)
	var res := assign(angles, dists)
	for i in who.size():
		_slots[who[i].get_instance_id()] = res[i]


## The slot (angle, ring radius) for each chaser, given where they are now
## (angle round you and distance). The closest fill the inner ring, the rest
## the outer one; on each ring they keep their order round you and are pushed
## apart until each has SPACING of arc.
static func assign(angles: Array[float], dists: Array[float]) -> Array[Vector2]:
	var n := angles.size()
	var out: Array[Vector2] = []
	out.resize(n)
	var order: Array = range(n)
	order.sort_custom(func(a, b): return dists[a] < dists[b] if dists[a] != dists[b] else a < b)
	var start := 0
	for ring in RING.size():
		var r: float = RING[ring]
		var room := int(floor(TAU * r / SPACING))
		var count := mini(room, n - start) if ring < RING.size() - 1 else n - start
		if count <= 0:
			break
		var members: Array = order.slice(start, start + count)
		var spread := spread_angles(members.map(func(i): return angles[i]), maxf(SPACING / r, 0.0))
		for k in members.size():
			out[members[k]] = Vector2(spread[k], r)
		start += count
	return out


## Pushes angles (radians, any order) apart until neighbours round the circle
## are at least gap apart (or evenly spread when they don't all fit). Keeps
## their order round the circle. Returns them in the order given.
static func spread_angles(src: Array, gap: float) -> Array[float]:
	var n := src.size()
	var out: Array[float] = []
	for a in src:
		out.append(wrapf(float(a), -PI, PI))
	if n < 2:
		return out
	gap = minf(gap, TAU / n)
	var idx: Array = range(n)
	idx.sort_custom(func(a, b): return out[a] < out[b] if out[a] != out[b] else a < b)
	var s: Array[float] = []
	for i in idx:
		s.append(out[i])
	for it in 80:  # relax: push close pairs apart (n is at most a few dozen)
		var moved := false
		for k in n:
			var j := (k + 1) % n
			var nxt := s[j] + (TAU if j == 0 else 0.0)
			var short := gap - (nxt - s[k])
			if short > 0.0001:
				s[k] -= short * 0.5
				s[j] += short * 0.5
				moved = true
		if not moved:
			break
	for k in n:
		out[idx[k]] = wrapf(s[k], -PI, PI)
	return out


## Where mutant m should stand round the player, or Vector3.INF if it has no slot.
func slot_point(m: Node, player_pos: Vector3) -> Vector3:
	var s = _slots.get(m.get_instance_id())
	if s == null:
		return Vector3.INF
	return player_pos + Vector3(cos(s.x), 0.0, sin(s.x)) * s.y


func has_slot(m: Node) -> bool:
	return _slots.has(m.get_instance_id())


## True if no other mutant stands within FIRE_CLEAR of the flat line from
## `from` to `to` (shooter excluded).
func line_clear(shooter: Node, from: Vector3, to: Vector3, alive: Array) -> bool:
	var spots: Array[Vector3] = []
	for o in alive:  # every living mutant, a few times a second per Spitter ready to fire
		if o != shooter and is_instance_valid(o):
			spots.append(o.global_position)
	return clear_of(from, to, spots, FIRE_CLEAR)


static func clear_of(from: Vector3, to: Vector3, spots: Array[Vector3], clearance: float) -> bool:
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	var ab := b - a
	var len2 := ab.length_squared()
	for s in spots:
		var c := Vector2(s.x, s.z)
		var t := clampf((c - a).dot(ab) / maxf(len2, 0.0001), 0.0, 1.0)
		if t <= 0.02 or t >= 0.98:
			continue  # right beside the shooter or the target: doesn't block the arc
		if c.distance_to(a + ab * t) < clearance:
			return false
	return true


## Where a flanking Runner heads: round to your side (side = +1 or -1), dist
## metres out, about 110 degrees off the way you face.
static func flank_point(player_pos: Vector3, facing: Vector3, side: float, dist := 3.5) -> Vector3:
	var f := Vector3(facing.x, 0.0, facing.z)
	f = f.normalized() if f.length() > 0.01 else Vector3.FORWARD
	return player_pos + f.rotated(Vector3.UP, side * deg_to_rad(110.0)) * dist
