extends SceneTree
## Soak test: builds a small fortress (walls, gate, sandbags, wire, mines,
## turrets, generator, floodlights, fence), skips to a big night wave and lets
## it play out for a few thousand frames. Reports how the night went, how long
## frames took, and fails if anything odd happened (errors show in the log).
##   godot --headless --path . -s tools/soak_test.gd --fixed-fps 60
## Optional: -- wave=8 frames=4000 walls=1 away=1 trench=1 gate=1 (leave the gate open)

const BenchFortress = preload("res://tools/bench_fortress.gd")

var main: Node
var frame := 0
var wave := 8
var frames := 4000
var _t0 := 0
var _worst := 0.0
var _total := 0.0
var _max_alive := 0
var _kills0 := 0
var walls_only := false  # -- walls=1: just the ring of walls, no traps or turrets
var away := false   # -- away=1: the player is far out in the desert all night
var trench := false  # -- trench=1: a 2.25 m deep trench ring 14 m out from the flag
var gate_open := false  # -- gate=1: the gate in the south wall stays open
var _gate_key := ""
var _through_gate := 0
## Stuck watch (v2.17): every second each mutant that wants to walk (wander
## as a hunter, chase, search; not reeling, not near you) is checked against
## where it was 3 s ago. Less than STUCK_MOVE metres means it is stuck.
const STUCK_MOVE := 0.6
var _trail := {}            # mutant instance id -> Array of positions, one a second
var _stuck_secs := {}       # mutant instance id -> seconds stuck in a row
var _stuck_total := 0.0     # mutant-seconds stuck over the night
var _stuck_worst := 0.0
var _stuck_where := Vector3.ZERO
var _stuck_seen := 0        # mutants stuck at least once
var _stuck_long := 0        # stuck spells of 6 s or more


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("wave="):
			wave = int(arg.substr(5))
		elif arg.begins_with("frames="):
			frames = int(arg.substr(7))
		elif arg == "walls=1":
			walls_only = true
		elif arg == "away=1":
			away = true
		elif arg == "trench=1":
			trench = true
		elif arg == "gate=1":
			gate_open = true
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


## Who broke what (the nearest mutant), to see whether they went for the gate.
func _on_destroyed(key: String, type: String) -> void:
	var best: Node = null
	var p: Vector3 = Vector3.ZERO
	for m in main.mutants.alive():
		if m.break_key == key and (best == null or m.type == "brute"):
			best = m
	print("   frame %d: %s %s broken by %s" % [frame, type, key, best.type if best else "?"])


func _process(delta: float) -> bool:
	frame += 1
	var player = main.player
	if frame == 5:
		main.survival.set_process(false)
		_gate_key = BenchFortress.build(main, walls_only, trench, gate_open)
		player.position = Vector3(0.5, main.terrain.surface_height(0.5, 0.5) + 0.2, 0.5)
		if away:
			player.position = Vector3(150, main.terrain.surface_height(150, 120) + 0.5, 120)
		main.waves.wave = wave - 1
		main.day_night.restore(1, 20.0)
		main.waves.start_wave()
		_kills0 = main.mutants.kills
		main.building.piece_destroyed.connect(_on_destroyed)
		print("wave %d: %s" % [main.waves.wave, main.waves.mix_text(main.waves.queue)])
		_t0 = Time.get_ticks_usec()
	elif frame > 5:
		# Keep the player alive and in place: this is about the base.
		main.survival.health = 100.0
		if gate_open and main.building.pieces.has(_gate_key):
			main.building.set_gate(_gate_key, true)  # gates close by themselves at night
		var dt := delta * 1000.0
		_total += dt
		_worst = maxf(_worst, dt)
		_max_alive = maxi(_max_alive, main.mutants.alive().size())
		if frame % 60 == 0:
			_watch_stuck()
		if frame % 600 == 0:
			print("frame %d: %d alive, %d to come, %d pieces, %d kills" % [frame, main.mutants.alive().size(), main.waves.to_spawn, main.building.pieces.size(), main.mutants.kills - _kills0])
	if frame >= frames or (frame > 200 and not main.waves.active):
		var real := (Time.get_ticks_usec() - _t0) / 1000.0
		for m in main.mutants.alive():
			print("   left: %s state=%d at %s (%.0f m from the flag) hp %.0f break=%s blocked_by=%s" % [m.type, m.state, m.global_position.snapped(Vector3.ONE * 0.1), Vector2(m.global_position.x, m.global_position.z).length(), m.health, m.break_key, m._blocking_piece(-m.global_transform.basis.z)])
		var in_trench := 0
		for m in main.mutants.alive():
			if m.global_position.y < main.terrain.BASE_HEIGHT - 1.0:
				in_trench += 1
		print("   mutants down in a hole: %d" % in_trench)
		var hurt: Array = main.building.pieces.values().filter(func(r): return r.hp < main.building.max_hp(r))
		print("   pieces damaged but standing: %d; mutants inside the walls at the end: %d" % [hurt.size(), main.mutants.alive().filter(func(m): return absf(m.global_position.x) < 6.0 and absf(m.global_position.z) < 6.0).size()])
		print("   stuck: %d mutants stuck at some point, %.0f mutant-seconds in all, %d spells of 6 s+, longest %.0f s at %s" % [_stuck_seen, _stuck_total, _stuck_long, _stuck_worst, _stuck_where.snapped(Vector3.ONE * 0.1)])
		print("== SOAK DONE after %d frames: wave active=%s, kills %d, most alive at once %d, pieces left %d" % [frame, main.waves.active, main.mutants.kills - _kills0, _max_alive, main.building.pieces.size()])
		print("   real time %.0f ms for %d frames (%.2f ms per frame, headless, no rendering)" % [real, frame - 5, real / maxf(frame - 5, 1)])
		quit(0)
	return false


## Once a second (up to ~40 mutants): who should be walking but hasn't moved in 3 s?
func _watch_stuck() -> void:
	var M = main.mutants.alive()[0].get_script() if not main.mutants.alive().is_empty() else null
	for m in main.mutants.alive():
		var id: int = m.get_instance_id()
		var trail: Array = _trail.get(id, [])
		trail.append(m.global_position)
		if trail.size() > 4:
			trail.pop_front()
		_trail[id] = trail
		var walking: bool = m.get("walking") != false and (m.state == M.State.CHASE or m.state == M.State.SEARCH or (m.state == M.State.WANDER and m.hunter))
		var near_you: bool = m.global_position.distance_to(main.player.global_position) < 3.0
		var moved: float = Vector2(trail[0].x - m.global_position.x, trail[0].z - m.global_position.z).length()
		if trail.size() == 4 and walking and not near_you and m.stagger_t <= 0.0 and moved < STUCK_MOVE:
			if not _stuck_secs.has(id):
				_stuck_seen += 1
			var was: float = _stuck_secs.get(id, 0.0)
			_stuck_secs[id] = 3.0 if was <= 0.0 else was + 1.0
			_stuck_total += 1.0 if was > 0.0 else 3.0
			if _stuck_secs[id] > _stuck_worst:
				_stuck_worst = _stuck_secs[id]
				_stuck_where = m.global_position
			if is_equal_approx(_stuck_secs[id], 6.0):
				_stuck_long += 1
				print("   stuck 6 s: %s state=%d at %s nav=%s ahead=%s" % [m.type, m.state, m.global_position.snapped(Vector3.ONE * 0.1), m.nav_field, _ahead(m)])
		elif _stuck_secs.has(id):
			_stuck_secs[id] = 0.0


## What is right in front of a mutant (for the stuck report).
func _ahead(m: Node) -> String:
	var from: Vector3 = m.global_position + Vector3(0, 0.9, 0)
	var q := PhysicsRayQueryParameters3D.create(from, from - m.global_transform.basis.z * 1.2, 1, [m.get_rid()])
	var hit: Dictionary = m.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return "nothing"
	var key: String = main.building.piece_key_of(hit.collider)
	return key if key != "" else "%s (%s)" % [hit.collider.name, hit.collider.get_parent().name if hit.collider.get_parent() else ""]
