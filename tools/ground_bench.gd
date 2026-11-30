extends SceneTree
## v2.14: how long the watered ground takes to redraw (the soil patches, their
## soft edges and the grass on them), for a small and a big green area.
##   godot --headless --path . -s tools/ground_bench.gd
## Prints ms per redraw with the soft edges (Medium/High) and without (Low).
## Redraws happen at most twice a second, and only after something changed.

var main: Node
var frame := 0


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _time(w: Node, runs: int) -> float:
	var t0 := Time.get_ticks_usec()
	for i in runs:
		w.redraw()
	return (Time.get_ticks_usec() - t0) / 1000.0 / runs


func _process(_d: float) -> bool:
	frame += 1
	if frame < 5:
		return false
	var w = main.water
	var s = root.get_node("Settings")
	var q: int = s.quality
	for side in [10, 32]:  # a 40 m and a 128 m square of watered ground (100 and 1024 squares)
		w.cells.clear()
		for cz in side:
			for cx in side:
				w.cells[Vector2i(cx - side / 2, cz - side / 2)] = {"wet": 3.0, "total": 8.0, "green": float((cx + cz) % 5) / 4.0, "dry": 0}
		s.quality = 2
		s.changed.emit()
		var soft := _time(w, 3)
		s.quality = 0
		s.changed.emit()
		var hard := _time(w, 3)
		print("%d squares: %.1f ms a redraw with soft edges, %.1f ms without" % [side * side, soft, hard])
	s.quality = q
	quit()
	return true
