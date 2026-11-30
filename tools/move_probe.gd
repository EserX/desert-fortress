extends SceneTree
## v2.12: measures how the player moves, so movement changes can be compared.
##   godot --headless --path . -s tools/move_probe.gd --fixed-fps 60
## Prints one line per scenario:
## - stairs / ramp: frames off the floor while walking up, how often the eye
##   height jumps down, and the eye "jitter" (sum of changes in climb speed).
## - pad / foundation / step30 / step50 / chest: whether you walk onto a low
##   piece without jumping (landing pad 0.14 m, foundation edge 0.12 m, plain
##   boxes 0.3 and 0.5 m, chest 0.72 m) and how much the view pops doing it.
## Add "-- trace" to print every frame of the slope and step walks.
## - start / stop: time to 90% walking speed and the stopping distance.
## - ledge: whether a jump pressed 0.1 s after walking off a foundation works.

var main: Node
var frame := 0
var scen := 0
var t0 := 0
var log_y: Array[float] = []
var off_floor := 0
var dips := 0
var base_y := 0.0
var start_p := Vector3.ZERO
var mark := 0
var results: Array[String] = []

const SCENARIOS := ["stairs", "ramp", "stairs_down", "pad", "foundation", "step30", "step50", "chest", "start_stop", "ledge"]


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _release() -> void:
	for a in ["move_forward", "sprint", "jump", "crouch"]:
		Input.action_release(a)


func _place(type: String, slot: Dictionary) -> float:
	var b = main.building
	var ev: Dictionary = b.evaluate(type, slot)
	b.place(type, slot, ev.y)
	return ev.y


## Puts the player at (x, z) on the ground facing north, walking forward.
func _walk_from(x: float, z: float) -> void:
	var p = main.player
	p.position = Vector3(x, main.terrain.surface_height(x, z) + 0.05, z)
	p.velocity = Vector3.ZERO
	p.rotation.y = 0.0
	p.head.rotation.x = 0.0


func _begin(name: String) -> void:
	main.building.load_data([])
	main.mutants.clear()
	_release()
	log_y.clear()
	off_floor = 0
	dips = 0
	mark = 0
	t0 = frame
	match name:
		"stairs", "ramp":
			base_y = _place(name, {"kind": "cell", "cx": 3, "cz": 4, "dir": 0, "level": 0})
			_walk_from(7, 11.5)
			Input.action_press("move_forward")
		"stairs_down":
			base_y = _place("stairs", {"kind": "cell", "cx": 3, "cz": 4, "dir": 0, "level": 0})
			var p = main.player
			p.position = Vector3(7, base_y + 2.45, 6.0)
			p.velocity = Vector3.ZERO
			p.rotation.y = PI
			Input.action_press("move_forward")
		"pad":
			base_y = _place("landing_pad", {"kind": "obj", "cx": 3, "cz": 4, "dir": 0, "level": 0})
			_walk_from(7, 12.5)
			Input.action_press("move_forward")
		"foundation":
			base_y = _place("foundation", {"kind": "cell", "cx": 3, "cz": 4, "dir": 0, "level": 0})
			_walk_from(7, 12.5)
			Input.action_press("move_forward")
		"step30", "step50":
			# A plain box 0.3 m (or 0.5 m) high across the path.
			var h := 0.3 if name == "step30" else 0.5
			var body := StaticBody3D.new()
			body.name = "ProbeStep"
			var col := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(3.0, h, 3.0)
			col.shape = box
			body.add_child(col)
			main.add_child(body)
			var gy: float = main.terrain.surface_height(7, 8.5)
			body.global_position = Vector3(7, gy + h * 0.5, 8.5)
			base_y = gy
			_walk_from(7, 12.5)
			Input.action_press("move_forward")
		"chest":
			base_y = _place("chest", {"kind": "obj", "cx": 3, "cz": 4, "dir": 0, "level": 0})
			_walk_from(7, 12.5)
			Input.action_press("move_forward")
		"start_stop":
			_walk_from(-20, 30)
			start_p = main.player.position
			Input.action_press("move_forward")
		"ledge":
			# Off the top end of a flight of stairs (2.4 m up, nothing beyond).
			base_y = _place("stairs", {"kind": "cell", "cx": 3, "cz": 4, "dir": 0, "level": 0})
			var p = main.player
			p.position = Vector3(7, base_y + 2.0, 6.8)
			p.velocity = Vector3.ZERO
			p.rotation.y = 0.0
			Input.action_press("move_forward")


func _tick(name: String) -> bool:
	var p = main.player
	var f := frame - t0
	# The view without the head bob (v2.12 eases steps and landings in the camera).
	var eye: float = p.head.global_position.y + float(p.get("step_offset") if p.get("step_offset") != null else 0.0)
	match name:
		"stairs", "ramp", "stairs_down":
			if OS.get_cmdline_user_args().has("trace") and f % 2 == 0:
				print("%s f%d z %.2f y %.3f vy %.2f floor %s" % [name, f, p.position.z, p.position.y - base_y, p.velocity.y, str(p.is_on_floor())])
			# Only while on the slope (z 6.2 to 11.8), not walking off its top.
			if f > 5 and p.position.z > 6.2 and p.position.z < 11.8:
				log_y.append(eye)
				if not p.is_on_floor():
					off_floor += 1
				var n := log_y.size()
				var down := name == "stairs_down"
				if n > 1 and ((not down and log_y[n - 1] < log_y[n - 2] - 0.002) or (down and log_y[n - 1] > log_y[n - 2] + 0.002)):
					dips += 1
			if f >= 120:
				var jitter := 0.0
				for i in range(2, log_y.size()):
					jitter += absf((log_y[i] - log_y[i - 1]) - (log_y[i - 1] - log_y[i - 2]))
				var secs := log_y.size() / 60.0
				results.append("%s: %.2f s on the slope (%.1f m/s along z), %d frames off floor, %d eye jumps the wrong way, jitter %.3f" % [name, secs, 5.6 / maxf(secs, 0.01), off_floor, dips, jitter])
				return true
		"pad", "chest", "foundation", "step30", "step50":
			if f > 12:
				log_y.append(eye)
				if OS.get_cmdline_user_args().has("trace"):
					print("%s f%d z %.2f y %.3f eye %.3f off %.3f floor %s" % [name, f, p.position.z, p.position.y, eye, p.get("step_offset"), str(p.is_on_floor())])
			if f > 25 and p.position.z > 7.0:
				dips = mini(dips if dips > 0 else 999, int(Vector2(p.velocity.x, p.velocity.z).length() * 100.0))
			if f >= 90:
				var rise := 0.0
				for i in range(1, log_y.size()):
					rise = maxf(rise, log_y[i] - log_y[i - 1])
				results.append("%s: walked over: %s, biggest eye jump in one frame %.3f m, slowest %.2f m/s on the way" % [name, str(p.position.z < 7.0), rise, dips / 100.0])
				if main.has_node("ProbeStep"):
					main.get_node("ProbeStep").free()
				return true
		"start_stop":
			var sp := Vector2(p.velocity.x, p.velocity.z).length()
			if mark == 0 and sp >= p.WALK_SPEED * 0.9:
				mark = f
			if f == 60:
				Input.action_release("move_forward")
				start_p = p.position
			if f >= 140:
				results.append("start_stop: 90%% speed after %.2f s, stopped in %.2f m" % [mark / 60.0, Vector2(p.position.x - start_p.x, p.position.z - start_p.z).length()])
				return true
		"ledge":
			if mark == 0 and not p.is_on_floor() and f > 5:
				mark = f
			if mark > 0 and f == mark + 6:
				Input.action_press("jump")
			if mark > 0 and f == mark + 8:
				Input.action_release("jump")
			if mark > 0 and f > mark + 8 and f < mark + 30:
				log_y.append(p.velocity.y)
			if f >= 120:
				results.append("ledge: jump 0.1 s after the edge worked? %s (best up speed %.2f)" % [str(log_y.max() > 1.0 if not log_y.is_empty() else false), log_y.max() if not log_y.is_empty() else 0.0])
				return true
	return false


func _process(_d: float) -> bool:
	frame += 1
	if not main.has_method("collect_save_data"):
		print("the game scripts did not compile")
		quit(1)
		return true
	if frame < 60:
		return false
	if frame == 60:
		_begin(SCENARIOS[0])
		return false
	if scen < SCENARIOS.size() and _tick(SCENARIOS[scen]):
		scen += 1
		if scen < SCENARIOS.size():
			_begin(SCENARIOS[scen])
	if scen >= SCENARIOS.size():
		_release()
		for r in results:
			print(r)
		quit(0)
	return false
