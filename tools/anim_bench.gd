extends SceneTree
## v2.18: measures what mutant bodies cost: how long it takes to build them
## and to pose them each frame (walk/run cycles, flinches, death falls).
##   godot --headless --path . -s tools/anim_bench.gd --fixed-fps 60
## Spawns 60 mutants of every type, then times 600 frames' worth of _animate
## calls on all of them at mixed speeds, and 60 death falls posed for 2 s.
## Prints ms per frame for 60 mutants (posing only; no rendering), with you
## in the middle of them and 80 m away.
## v2.16.3 (old bodies, 6 joints): build 16 ms, pose 0.18 ms/frame.

var main: Node
var frame := 0


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _process(_d: float) -> bool:
	frame += 1
	if frame < 3:
		return false
	var ms = main.mutants
	ms.clear()
	var kinds := ["walker", "runner", "brute", "spitter", "walker", "walker"]
	var t0 := Time.get_ticks_usec()
	var list: Array = []
	for i in 60:
		var m = ms.spawn(kinds[i % kinds.size()], Vector3(40 + (i % 10) * 2.0, 0, 40 + int(i / 10) * 2.0))
		m.set_physics_process(false)
		list.append(m)
	var build_ms := (Time.get_ticks_usec() - t0) / 1000.0
	# Near: you stand in the middle of the pack (every body posed every frame).
	main.player.position = Vector3(49, 0, 45)
	t0 = Time.get_ticks_usec()
	for f in 600:
		for i in list.size():
			var m = list[i]
			m._animate(1.0 / 60.0, float((i * 7 + f / 60) % 7))
	var pose_ms := (Time.get_ticks_usec() - t0) / 1000.0 / 600.0
	# Far: you stand 80 m away (bodies take turns, v2.18).
	main.player.position = Vector3(-30, 0, -30)
	t0 = Time.get_ticks_usec()
	for f in 600:
		for i in list.size():
			var m = list[i]
			m._animate(1.0 / 60.0, float((i * 7 + f / 60) % 7))
	var far_ms := (Time.get_ticks_usec() - t0) / 1000.0 / 600.0
	var death_ms := -1.0
	if list[0].has_method("_pose_dead"):
		for m in list:
			m.take_hit(9999.0, m.global_position + Vector3(0, 1, 0), Vector3(0, 0, 1))
		t0 = Time.get_ticks_usec()
		for f in 120:
			for m in list:
				m._pose_dead(1.0 / 60.0)
		death_ms = (Time.get_ticks_usec() - t0) / 1000.0 / 120.0
	print("ANIM BENCH: build 60 mutants %.1f ms, pose %.3f ms/frame near, %.3f ms/frame far (60 mutants), death fall %.3f ms/frame" % [build_ms, pose_ms, far_ms, death_ms])
	quit()
	return true
