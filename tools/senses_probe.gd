extends SceneTree
## v2.10: measures what a walker notices at night and what it does after a
## far gunshot (kept to compare mutant senses before and after changes).
##   godot --headless --path . -s tools/senses_probe.gd --fixed-fps 60

var main: Node
var frame := 0
var walker: Node
var shot := Vector3.ZERO
var start_d := 0.0


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _spot(x: float, z: float) -> Vector3:
	return Vector3(x, main.terrain.surface_height(x, z), z)


func _refresh() -> void:
	if main.get("senses"):
		main.senses.update()


func _process(_d: float) -> bool:
	frame += 1
	var ms = main.mutants
	var p = main.player
	if frame == 3:
		ms.clear()
		main.day_night.restore(main.day_night.day, 23.0)
		p.position = _spot(8, -8)
		p.velocity = Vector3.ZERO
		_refresh()
		for d in [9.0, 12.0, 14.0]:
			var w = ms.spawn("walker", Vector3(8, 0, -8 - d))
			w.rotation.y = PI
			print("dark night, standing still, %2.0f m in front: noticed=%s" % [d, w.notices_target(true)])
			ms.clear()
		# A lit fire pit beside you.
		var b = main.building
		var slot := {"kind": "obj", "cx": 2, "cz": -2, "dir": 0, "level": 0}
		var key: String = b.place("fire_pit", slot, b.evaluate("fire_pit", slot).y)
		b.pieces[key].burn = 300.0
		main.power.tick(0.25)
		p.position = b.pieces[key].node.global_position + Vector3(1.2, 0, 0)
		p.position.y = main.terrain.surface_height(p.position.x, p.position.z)
		_refresh()
		for d in [16.0, 19.0]:
			var w = ms.spawn("walker", p.position + Vector3(0, 0, -d))
			w.rotation.y = PI
			print("night, by a lit fire pit, %2.0f m in front: noticed=%s" % [d, w.notices_target(true)])
			ms.clear()
		b.load_data([])
		# A pistol shot 42 m from a walker looking the other way.
		main.day_night.restore(main.day_night.day, 10.0)
		p.position = _spot(8, -8)
		shot = p.global_position
		walker = ms.spawn("walker", shot + Vector3(42, 0, 0))
		walker.rotation.y = atan2(-1, 0)
		start_d = Vector2(walker.position.x - shot.x, walker.position.z - shot.z).length()
		ms.alert(shot, 45.0)
	elif frame == 3 + 600:
		var d := Vector2(walker.position.x - shot.x, walker.position.z - shot.z).length()
		print("pistol shot %.0f m away: 10 s later the walker is %.1f m from the shot (state %d)" % [start_d, d, walker.state])
		quit(0)
	return false
