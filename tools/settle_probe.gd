extends SceneTree
## Measures how things come to rest (v2.19.3): dropped bags and dead mutants.
## Run with:
##   godot --headless --path . -s tools/settle_probe.gd --fixed-fps 60
## Bags: dropped on flat sand, a dune slope and a foundation, and tossed with
## G; reports how long each takes to fall asleep and how much it still twitches
## (largest move per frame) from 3 to 6 s.
## Corpses: walkers killed on slopes (falling uphill, downhill and across)
## and one on a foundation that is then knocked down; reports how far the
## lying body's head and middle are from the ground (+ floating, - buried).

var main: Node
var frame := 0
var bags: Array = []        # [{"name", "node", "last", "jitter", "asleep_at"}]
var corpses: Array = []     # [{"name", "m"}]
var found_key := ""
var found_m: Node = null


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


## A spot at least r m out where the ground drops steepest, near c.
func _slope_spot(c: Vector2) -> Dictionary:
	var t = main.terrain
	var best := {"p": Vector3(c.x, 0, c.y), "d": Vector2.ZERO, "s": 0.0}
	for ix in 40:
		for iz in 40:
			var x := c.x - 80.0 + ix * 4.0
			var z := c.y - 80.0 + iz * 4.0
			var gx: float = t.surface_height(x + 0.5, z) - t.surface_height(x - 0.5, z)
			var gz: float = t.surface_height(x, z + 0.5) - t.surface_height(x, z - 0.5)
			var g := Vector2(gx, gz)
			if g.length() > best.s:
				best = {"p": Vector3(x, t.surface_height(x, z), z), "d": g.normalized(), "s": g.length()}
	return best


func _start() -> void:
	var t = main.terrain
	main.mutants.clear()
	main.player.position = Vector3(0, t.surface_height(0, 60), 60)
	var g := func(x: float, z: float) -> Vector3: return Vector3(x, t.surface_height(x, z), z)
	var sl := _slope_spot(Vector2(-90, -90))
	print("slope spot %s  steepness %.2f m per m" % [sl.p, sl.s])
	var b = main.building
	var slot := {"kind": "cell", "cx": 4, "cz": -6, "dir": 0, "level": 0}
	found_key = b.place("foundation", slot, b.evaluate("foundation", slot).y)
	var fpos: Vector3 = b.pieces[found_key].node.global_position
	var spots := {
		"flat sand": g.call(20.0, 20.0),
		"slope": sl.p + Vector3(1.0, 0, 0),
		"foundation": fpos,
	}
	for n in spots:
		var id: String = main.loot.spawn_drop({"wood": 1}, spots[n])
		_add_bag(n, main.loot.drops[id].node)
		var sid: String = main.loot.spawn_drop({"stone": 1}, spots[n] + Vector3(0.8, 0, 0.8))
		_add_bag(n + " (stone)", main.loot.drops[sid].node)
	for i in 4:
		var id: String = main.loot.toss_drop({"cloth": 1}, g.call(-20.0 + i * 3.0, 30.0) + Vector3(0, 1.4, 0), Vector3(2.5, 1.0, 0.5 * i))
		_add_bag("tossed %d" % i, main.loot.drops[id].node)
	# Corpses on the slope: up, down and across it.
	var down := Vector3(-sl.d.x, 0, -sl.d.y)
	var across := Vector3(-down.z, 0, down.x)
	var dirs := {"falls downhill": down, "falls uphill": -down, "falls across": across}
	var k := 0
	for n in dirs:
		var p: Vector3 = sl.p + across * (k - 1) * 3.0
		var m = main.mutants.spawn("walker", p)
		m.take_hit(9999.0, m.global_position + Vector3(0, 1.2, 0), dirs[n], 0.5)
		corpses.append({"name": n, "m": m})
		k += 1
	var mf = main.mutants.spawn("walker", g.call(12.0, -14.0))
	found_m = mf
	mf.take_hit(9999.0, mf.global_position + Vector3(0, 1.2, 0), Vector3.RIGHT, 0.5)
	corpses.append({"name": "sand dug out under it at 4 s", "m": mf})
	var mh = main.mutants.spawn("walker", g.call(10.0, 40.0))
	mh.take_hit(9999.0, mh.global_position + Vector3(0, 1.2, 0), Vector3.RIGHT, 8.0)
	corpses.append({"name": "sledgehammer kill on flat sand", "m": mh, "from": mh.global_position})


func _add_bag(n: String, node: RigidBody3D) -> void:
	bags.append({"name": n, "node": node, "last": node.global_transform, "jitter": 0.0, "asleep_at": -1.0})


func _ground(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 3, 0), p - Vector3(0, 4, 0), 1)
	var hit: Dictionary = main.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position.y if hit else main.terrain.surface_height(p.x, p.z)


func _report() -> void:
	print("== bags ==")
	for r in bags:
		var nd: RigidBody3D = r.node
		print("  %-22s asleep at %s, largest move per frame 3-6 s: %.4f m" % [r.name, ("%.1f s" % r.asleep_at) if r.asleep_at >= 0.0 else "never", r.jitter])
	print("== corpses ==")
	for c in corpses:
		var m = c.m
		if not is_instance_valid(m):
			print("  %-40s gone" % c.name)
			continue
		var mdl: Node3D = m.body.model
		var head: Vector3 = mdl.global_transform * Vector3(0, 1.55, 0)
		var mid: Vector3 = mdl.global_transform * Vector3(0, 0.8, 0)
		var feet: Vector3 = m.global_position
		var line := "  %-40s head %+.2f m, middle %+.2f m, feet %+.2f m off the ground" % [c.name, head.y - 0.12 - _ground(head), mid.y - 0.12 - _ground(mid), feet.y - _ground(feet)]
		if c.has("from"):
			line += ", thrown %.1f m" % feet.distance_to(c.from)
		print(line)


func _process(_delta: float) -> bool:
	frame += 1
	if frame == 20:
		_start()
	if frame > 20:
		var t := (frame - 20) / 60.0
		for r in bags:
			var nd: RigidBody3D = r.node
			if not is_instance_valid(nd):
				continue
			var tr: Transform3D = nd.global_transform
			if t > 3.0 and t < 6.0:
				var mv: float = tr.origin.distance_to(r.last.origin) + (tr.basis.x - r.last.basis.x).length() * 0.2
				r.jitter = maxf(r.jitter, mv)
			if nd.sleeping and r.asleep_at < 0.0:
				r.asleep_at = t
			r.last = tr
		if frame == 20 + 240:
			var fp: Vector3 = found_m.global_position
			for dx in [-1.0, 0.0, 1.0, 2.0]:
				for dz in [-1.0, 0.0, 1.0]:
					for i in 4:
						main.terrain.dig(fp.x + dx, fp.z + dz)
	if frame == 20 + 60 * 7:
		_report()
		quit()
	return false
