extends RefCounted
## The test fortress shared by tools/soak_test.gd and tools/fps_bench.gd (v2.22.2):
## a 6x6 ring of walls round the flag with a gate on the south side, and (unless
## walls_only) barbed wire, sandbags, mines, two turrets, a generator, a floodlight,
## a fire pit and an electric fence, wired up. Optional trench ring 14 m out.


## Builds it into `main` and returns the gate's piece key ("" if it couldn't go up).
static func build(main: Node, walls_only := false, trench := false, gate_open := false) -> String:
	var b = main.building
	var sh = main.shop
	for t in b.PIECES:
		sh.unlocked[t] = true
	var place := func(t: String, kind: String, cx: int, cz: int, dir := 0) -> String:
		var slot := {"kind": kind, "cx": cx, "cz": cz, "dir": dir, "level": 0}
		var ev: Dictionary = b.evaluate(t, slot)
		return b.place(t, slot, ev.y) if ev.ok else ""
	var gate_key := ""
	# A 6x6 square of walls round the flag, with a gate on the south side.
	for i in range(-3, 3):
		place.call("wall", "edge", i, -3)
		var k: String = place.call("wall" if i != 0 else "doorway", "edge", i, 3)
		if i == 0:
			gate_key = k
		place.call("wall", "edge", -3, i, 1)
		place.call("wall", "edge", 3, i, 1)
	if gate_open and gate_key != "":
		b.set_gate(gate_key, true)
	if trench:
		var t = main.terrain
		var cells := {}
		for i in range(-15, 15):
			for e in [-15, 14]:
				cells[Vector2i(i, e)] = true
				cells[Vector2i(e, i)] = true
		for n in 9:
			for c in cells:
				t.dig(c.x + 0.5, c.y + 0.5)
		print("trench: %d cells, %.2f m deep" % [cells.size(), t.cell_depth(t.dig_cell(0.5, 14.5))])
	if walls_only:
		print("fortress: %d pieces (walls only)" % b.pieces.size())
		return gate_key
	for i in range(-3, 3):
		place.call("barbed_wire", "obj", i, -6)
		place.call("sandbags", "edge", i, -8)
		place.call("landmine", "obj", i * 2, -11)
	var tk: String = place.call("turret", "obj", -2, -2)
	var tk2: String = place.call("turret", "obj", 1, 1)
	for k in [tk, tk2]:
		if k != "":
			b.pieces[k].ammo = 240
	var g: String = place.call("generator", "obj", 1, -2)
	if g != "":
		b.pieces[g].fuel = 10.0
	place.call("floodlight", "obj", -2, 1)
	place.call("fire_pit", "obj", 0, 0)
	for i in range(-2, 2):
		place.call("electric_fence", "edge", i, -4)
	b.auto_wire(18.0)  # cables from the generator, as in the old 18 m reach
	print("fortress: %d pieces, %d cables" % [b.pieces.size(), b.cables.size()])
	return gate_key
