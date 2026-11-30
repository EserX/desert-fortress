extends SceneTree
## v2.17: measures mutants getting stuck on the way to you (kept as a bench).
##   godot --headless --path . -s tools/stuck_probe.gd --fixed-fps 60
## Optional: -- only=NAME (one scenario), seconds=20, kind=runner (or brute, spitter);
## PROBE_TRACE=1 in the environment prints what the mutant is doing twice a second.
## Each scenario puts you somewhere awkward and a wave walker (it knows where
## you are) 10-14 m off, keeps your health full and times it for up to 20 s:
## how long until it is in reach of you, how many seconds it spent stuck (less
## than 0.6 m moved in the last 3 s while it wanted to walk), and the longest
## stuck spell.
##   pocket: out in the desert behind a U of rock slabs that opens towards the
##           mutant (it walks into the pocket). No nav grid out there.
##   slab:   out in the desert behind one long rock slab (8 m), straight on.
##   gate:   in the base, inside a ring of walls, the mutant on the far side
##           from the open gate (round two corners).
##   stairs: in the base, up on a floor (foundations, walls, a floor upstairs)
##           with wooden stairs up to it; the mutant down on the sand.

const STUCK_MOVE := 0.6

var main: Node
var frame := 0
var seconds := 20.0
var only := ""
var kind := "walker"
var names := ["pocket", "slab", "gate", "stairs"]
var idx := -1
var t := 0.0
var m: Node
var extra: Array = []
var trail: Array = []
var sample_t := 0.0
var stuck := 0.0
var spell := 0.0
var worst := 0.0
var reached := -1.0
var results: Array = []


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("only="):
			only = arg.substr(5)
		elif arg.begins_with("kind="):
			kind = arg.substr(5)
		elif arg.begins_with("seconds="):
			seconds = float(arg.substr(8))
	if only != "":
		names = [only]
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _spot(x: float, z: float) -> Vector3:
	return Vector3(x, main.terrain.surface_height(x, z), z)


## A rock slab (a static box on layer 1, like a rock or a wreck).
func _slab(center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	body.add_child(col)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	body.add_child(mesh)
	main.add_child(body)
	body.global_position = center + Vector3(0, size.y * 0.5 - 0.3, 0)
	extra.append(body)


func _place(t: String, kind: String, cx: int, cz: int, dir := 0, level := 0, open := false) -> String:
	var b = main.building
	var slot := {"kind": kind, "cx": cx, "cz": cz, "dir": dir, "level": level}
	var ev: Dictionary = b.evaluate(t, slot)
	if not ev.ok:
		print("   could not place %s at %d,%d level %d (%s)" % [t, cx, cz, level, ev.get("why", "?")])
		return ""
	return b.place(t, slot, ev.y, open)


func _setup(name: String) -> void:
	var p = main.player
	var b = main.building
	for e in extra:
		e.queue_free()
	extra.clear()
	b.load_data([])
	main.mutants.clear()
	for t2 in b.PIECES:
		main.shop.unlocked[t2] = true
	main.day_night.restore(main.day_night.day, 11.0)
	var from := Vector3.ZERO
	match name:
		"pocket":
			var c := _spot(80, 80)
			_slab(c + Vector3(0, 0, 2), Vector3(5, 2.6, 0.6))     # back of the U, between you and it
			_slab(c + Vector3(-2.2, 0, 3.6), Vector3(0.6, 2.6, 3.4))
			_slab(c + Vector3(2.2, 0, 3.6), Vector3(0.6, 2.6, 3.4))
			p.position = c + Vector3(0, 0.2, 0)
			from = c + Vector3(0.3, 0, 12)
		"slab":
			var c := _spot(-80, 80)
			_slab(c + Vector3(0, 0, 2), Vector3(8, 2.6, 0.6))
			p.position = c + Vector3(0, 0.2, 0)
			from = c + Vector3(0.3, 0, 12)
		"gate":
			for i in range(-3, 3):
				_place("wall", "edge", i, -3)
				_place("wall" if i != 0 else "doorway", "edge", i, 3, 0, 0, i == 0)
				_place("wall", "edge", -3, i, 1)
				_place("wall", "edge", 3, i, 1)
			p.position = _spot(0.5, -2.0) + Vector3(0, 0.2, 0)
			from = _spot(0.5, -14.0)
		"stairs":
			# A 2x2 hut (foundations, walls round three sides, a floor on top),
			# stairs up the open side, you on the floor.
			for cx in [2, 3]:
				for cz in [2, 3]:
					_place("foundation", "cell", cx, cz)
			for e in [[2, 2, 0], [3, 2, 0], [2, 2, 1], [2, 3, 1], [4, 2, 1], [4, 3, 1], [2, 4, 0], [3, 4, 0]]:
				_place("wall", "edge", e[0], e[1], e[2])
			for cx in [2, 3]:
				for cz in [2, 3]:
					_place("floor", "cell", cx, cz, 0, 1)
			_place("stairs", "cell", 3, 6, 0)
			var top: Vector3 = b.pieces.values().filter(func(r): return r.type == "floor")[0].node.global_position
			p.position = Vector3(6.0, top.y + 0.3, 6.0)
			from = _spot(-8.0, 12.0)
	p.velocity = Vector3.ZERO
	main.nav.rebuild_map()
	m = main.mutants.spawn(kind, from)
	m.make_hunter(p.position, p.position)
	trail.clear()
	sample_t = 0.0
	stuck = 0.0
	spell = 0.0
	worst = 0.0
	reached = -1.0
	t = 0.0


func _process(delta: float) -> bool:
	frame += 1
	if frame < 3:
		return false
	main.survival.health = main.survival.MAX
	if idx < 0 or t >= seconds or (reached >= 0.0 and t > reached + 0.5) or not is_instance_valid(m):
		if idx >= 0:
			results.append([names[idx], reached, stuck, worst])
			print("%-7s reached you %s, stuck %.0f s in all, longest spell %.0f s, ended at %s state %d" % [names[idx], "after %.1f s" % reached if reached >= 0.0 else "NEVER", stuck, worst, m.global_position.snapped(Vector3.ONE * 0.1) if is_instance_valid(m) else Vector3.ZERO, m.state if is_instance_valid(m) else -1])
		idx += 1
		if idx >= names.size():
			print("== STUCK PROBE DONE: %d of %d reached you" % [results.filter(func(r): return r[1] >= 0.0).size(), results.size()])
			quit(0)
			return false
		_setup(names[idx])
		return false
	t += delta
	var p: Vector3 = main.player.global_position
	var mp: Vector3 = m.global_position
	var reach: float = float(m.stats.spit.range) if m.stats.has("spit") else float(m.stats.reach) + 0.3
	if reached < 0.0 and m.stats.has("spit") and m.state == m.State.SPIT:
		reached = t  # a Spitter has reached you when it spits
	if reached < 0.0 and not m.stats.has("spit") and Vector2(p.x - mp.x, p.z - mp.z).length() < reach and absf(p.y - mp.y) < 1.6:
		reached = t
	if OS.get_environment("PROBE_TRACE") != "" and frame % 30 == 0:
		print("  %.1f s %s nav=%s flank=%.0f detour=%s head=%s side=%.0f vel=%s face=%.2f %s" % [t, mp.snapped(Vector3.ONE * 0.1), m.nav_field, m.flank_side, m.unstuck.active, m.unstuck.heading.snapped(Vector3.ONE * 0.01), m.unstuck.side, m.velocity.snapped(Vector3.ONE * 0.01), m.rotation.y, m.debug_line().substr(0, 14)])
	sample_t += delta
	if sample_t >= 1.0:
		sample_t -= 1.0
		trail.append(mp)
		if trail.size() > 4:
			trail.pop_front()
		var moved := Vector2(trail[0].x - mp.x, trail[0].z - mp.z).length()
		if trail.size() == 4 and moved < STUCK_MOVE and reached < 0.0 and m.state != m.State.BREAK:
			spell = 3.0 if spell <= 0.0 else spell + 1.0
			stuck += 3.0 if spell == 3.0 else 1.0
			worst = maxf(worst, spell)
		else:
			spell = 0.0
	return false
