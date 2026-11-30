extends SceneTree
## v2.13: measures how a pack of mutants gathers round you (kept to compare
## mutant group behaviour before and after changes).
##   godot --headless --path . -s tools/crowd_bench.gd --fixed-fps 60
## A pack of 8 walkers and 2 runners comes at you from one side across open
## sand; you stand still (health kept full). After 12 s it prints how close
## the closest two mutants are, how many are in reach of you, and how evenly
## they ring you (the biggest empty arc). Then a Spitter behind a walker that
## stands in its line of fire: how many globs it lobs into its friend's back.

var main: Node
var frame := 0
var pack: Array = []
var spitter: Node
var blocker: Node
var spits_before := 0
var spat := 0
var min_pair := INF
var overlaps := 0
var samples := 0
var runner: Node
var runner_angle := -1.0


## CROWD_OFF=1: run without the v2.13 group behaviour (to compare).
func _maybe_off(m: Node) -> void:
	if OS.get_environment("CROWD_OFF") != "":
		m.crowd = null


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _spot(x: float, z: float) -> Vector3:
	return Vector3(x, main.terrain.surface_height(x, z), z)


func _process(_d: float) -> bool:
	frame += 1
	var ms = main.mutants
	var p = main.player
	if frame > 3:
		main.survival.health = main.survival.MAX
	if frame == 3:
		ms.clear()
		main.day_night.restore(main.day_night.day, 11.0)
		p.position = _spot(60, 60)
		p.velocity = Vector3.ZERO
		for i in 10:
			var kind := "runner" if i >= 8 else "walker"
			var m = ms.spawn(kind, Vector3(60 + (i % 4) * 0.9 - 1.4, 0, 60 + 14 + int(i / 4) * 0.9))
			m.rotation.y = 0.0  # facing you (-z)
			_maybe_off(m)
			pack.append(m)
	elif frame > 60 and frame < 3 + 720:
		# From 1 s on: how close do they get to each other?
		samples += 1
		for i in pack.size():
			for j in range(i + 1, pack.size()):
				var a: Vector3 = pack[i].global_position
				var b: Vector3 = pack[j].global_position
				var d := Vector2(a.x - b.x, a.z - b.z).length()
				min_pair = minf(min_pair, d)
				if d < 0.6:
					overlaps += 1
	elif frame == 3 + 720:
		var near := 0
		var angles: Array[float] = []
		for m in pack:
			var to: Vector3 = m.global_position - p.global_position
			if Vector2(to.x, to.z).length() < float(m.stats.reach) + 0.4:
				near += 1
			if Vector2(to.x, to.z).length() < 2.0:
				angles.append(atan2(to.z, to.x))
		angles.sort()
		if OS.get_environment("CROWD_DEBUG") != "":
			for m in pack:
				var to2: Vector3 = m.global_position - p.global_position
				var sl: Vector3 = ms.crowd.slot_point(m, p.global_position)
				print("  %s at %.0f deg %.2f m, slot %s, state %d" % [m.type, rad_to_deg(atan2(to2.z, to2.x)), Vector2(to2.x, to2.z).length(), "-" if sl == Vector3.INF else "%.0f deg" % rad_to_deg(atan2(sl.z - p.global_position.z, sl.x - p.global_position.x)), m.state])
		var gap := TAU
		if angles.size() > 1:
			gap = 0.0
			for i in angles.size():
				var nxt: float = angles[(i + 1) % angles.size()] + (TAU if i == angles.size() - 1 else 0.0)
				gap = maxf(gap, nxt - angles[i])
		var quads := {}
		for a in angles:
			quads[floori(fposmod(a + PI / 4.0, TAU) / (PI / 2.0))] = true
		print("pack of 10 after 12 s: closest pair %.2f m, pairs under 0.6 m %.1f%% of samples, %d in reach, %d within 2 m covering %d of 4 sides, biggest empty arc round you %.0f deg" % [
			min_pair, 100.0 * overlaps / maxf(samples, 1.0), near, angles.size(), quads.size(), rad_to_deg(gap)])
		ms.clear()
		pack.clear()
		# A Spitter 12 m away with a walker standing still in its line of fire.
		p.position = _spot(60, 60)
		spitter = ms.spawn("spitter", Vector3(60, 0, 72))
		spitter.rotation.y = 0.0
		_maybe_off(spitter)
		blocker = ms.spawn("walker", Vector3(60, 0, 66))
		_maybe_off(blocker)
		blocker.stats = blocker.stats.duplicate()
		blocker.stats.walk = 0.0
		blocker.stats.run = 0.0
		blocker.stats.march = 0.0
		spitter.spat.connect(func(from, _v, _m):
			var a := Vector2(from.x, from.z)
			var b := Vector2(main.player.global_position.x, main.player.global_position.z)
			var c := Vector2(blocker.global_position.x, blocker.global_position.z)
			var t := clampf((c - a).dot(b - a) / maxf((b - a).length_squared(), 0.001), 0.0, 1.0)
			if c.distance_to(a + (b - a) * t) < 0.6:
				spat += 1)
	elif frame == 3 + 720 + 600:
		print("spitter with a friend in the way, 10 s: %d globs lobbed into its friend's back, spitter moved %.1f m sideways" % [spat, absf(spitter.global_position.x - 60.0)])
		ms.clear()
		# A Runner 15 m in front of you, you facing it: where does it reach you?
		p.position = _spot(60, 60)
		p.rotation.y = PI  # facing +z
		runner = ms.spawn("runner", Vector3(60, 0, 75))
		runner.rotation.y = 0.0
		_maybe_off(runner)
	elif frame > 3 + 1320 and frame < 3 + 1320 + 480 and runner_angle < 0.0:
		var to: Vector3 = runner.global_position - p.global_position
		if Vector2(to.x, to.z).length() < 2.2:
			var facing: Vector3 = -p.global_transform.basis.z
			runner_angle = rad_to_deg(Vector2(facing.x, facing.z).angle_to(Vector2(to.x, to.z)))
			runner_angle = absf(runner_angle)
	elif frame == 3 + 1320 + 480:
		print("runner coming at you from the front: reached you %.0f deg off the way you face (0 = head-on)" % runner_angle)
		quit(0)
	return false
