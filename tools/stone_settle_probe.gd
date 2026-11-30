extends SceneTree
## v2.19.3: how long thrown stones take to come to rest. Throws the test's
## shot (18 m/s at a standing walker, 4 m off) at 16 walkers, 6 rounds, and
## prints when each stone lay still and turned into a stone on the sand
## (-1: still going after 6.6 s), plus the last speeds of any over 3 s.
##   godot --headless --path . -s tools/stone_settle_probe.gd --fixed-fps 60
## Before v2.19.3 the slowest took 3.9 s (skipping on at 3-5 m/s); after, 1.9 s.
var main: Node
var frame := 0
var recs := []
var rounds := 0
func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
func _start() -> void:
	var ms = main.mutants
	ms.clear()
	recs.clear()
	var t = main.terrain
	main.player.position = Vector3(-30, t.surface_height(-30, -55), -55)
	for i in 16:
		var rw = ms.spawn("walker", Vector3(-75 + i * 5.0, 0, -8 + rounds * 7))
		rw.set_physics_process(false)
		var b = main.throwables.throw("stone", rw.global_position + Vector3(0, 1.3, -4.0), Vector3(0, 0, 18))
		recs.append({"b": b, "landed": -1.0, "trace": []})
func _process(_d: float) -> bool:
	frame += 1
	var f0 := 20 + rounds * 400
	if frame == f0:
		_start()
	if frame > f0 and frame < f0 + 400:
		var t := (frame - f0) / 60.0
		for r in recs:
			if r.landed < 0.0 and not is_instance_valid(r.b) or (is_instance_valid(r.b) and r.b.is_queued_for_deletion()):
				if r.landed < 0.0: r.landed = t
			elif r.landed < 0.0 and frame % 15 == 0:
				r.trace.append("%.1fs v=%.2f w=%.1f y=%.2f sleep=%s" % [t, r.b.linear_velocity.length(), r.b.angular_velocity.length(), r.b.global_position.y - main.terrain.surface_height(r.b.global_position.x, r.b.global_position.z), r.b.sleeping])
	if frame == f0 + 399:
		var times := []
		for r in recs:
			times.append(snappedf(r.landed, 0.1))
			if r.landed < 0.0 or r.landed > 3.0:
				print("  slow: ", r.trace.slice(-8))
		print("round %d land times: %s" % [rounds, times])
		rounds += 1
		if rounds == 6:
			quit()
	return false
