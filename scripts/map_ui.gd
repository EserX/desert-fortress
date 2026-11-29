extends CanvasLayer
## Map (M): a top-down view of the play area with the base, the places you
## have discovered, spotted supply crates, the water network and where you are facing.

var main: Node  # main.gd
var _root: Control
var _canvas: Control
## v2.8.4: how far the map is zoomed in on the base (mouse wheel while it's open).
var zoom := 1.0
const ZOOMS := [1.0, 2.0, 4.0, 8.0]
## v2.9.16: what a zoomed map is centred on: -1 the base, otherwise the index of
## a claimed outpost in main.oases.list (O while the map is open steps through them).
var focus := -1
const FOCUS_ZOOM := 4.0  # O on a map that isn't zoomed in zooms to this

const SAND := Color(0.86, 0.72, 0.5, 0.95)
const MOUNTAIN := Color(0.55, 0.38, 0.27)
const INK := Color(0.2, 0.12, 0.06)
const WET := Color(0.15, 0.45, 0.95)   # pipes, sprinklers, purifiers with water
const DRY := Color(0.5, 0.52, 0.56)    # ...without
const OFF := Color(0.25, 0.25, 0.28)   # a sprinkler turned off
const DEW := Color(0.1, 0.6, 0.55)     # dew collectors
const FRAME := Color(0.12, 0.08, 0.05)  # round the map while zoomed in
const PROBLEM := Color(0.95, 0.12, 0.08)  # v2.9.3: a stuck piece (base status)
const LOW := Color(1.0, 0.62, 0.08)       # v2.9.8: a generator defences hang on that won't last the night
const SPARE := Color(1.0, 0.88, 0.2)    # v2.9.15: a spare sprinkler or dew collector
const IGNORED := Color(0.6, 0.6, 0.62)  # v2.9.20: a stuck piece you told the guide to skip (N)
const BaseStatus = preload("res://scripts/base_status.gd")
const SpareWater = preload("res://scripts/spare_water.gd")
const PROBLEM_REFRESH := 0.25  # seconds between new marks while open (like the J page)

## v2.9.3: where the stuck pieces are (base_status.problem_marks()), worked out
## four times a second while the map is open.
var problems: Array = []
## v2.9.20: the pieces you told the guide to skip (base_status.ignored_marks()),
## and how many page lines they are, worked out with the red marks.
var ignored: Array = []
var ignored_lines := 0
var _problem_t := 0.0
## v2.9.15: sprinklers and dew collectors whose squares others water too
## (spare_water.gd), worked out with the red marks (cached by building.revision).
var spare: Array = []
var _spare := SpareWater.new()
## v2.9.17: what K on the map last said ("" once the map closes).
var guide_note := ""


func _ready() -> void:
	layer = 8
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.03, 0.02, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_map)
	_root.add_child(_canvas)
	_root.visible = false


func is_open() -> bool:
	return _root.visible


func toggle() -> void:
	_root.visible = not _root.visible
	guide_note = ""
	if _root.visible and main and main.get("base_status_ui") and main.base_status_ui.is_open():
		main.base_status_ui.toggle()  # v2.9: one full-screen page at a time
	if _root.visible:
		refresh_problems()


func _process(d: float) -> void:
	if is_open():
		_problem_t -= d
		if _problem_t <= 0.0:
			refresh_problems()
		_canvas.queue_redraw()


## Works the red marks out again from the base status lines.
func refresh_problems() -> void:
	_problem_t = PROBLEM_REFRESH
	if main == null or main.get("building") == null:
		problems = []
		ignored = []
		ignored_lines = 0
		spare = []
		return
	var list: Array = BaseStatus.entries(main.building, main.water, main.oases)
	problems = BaseStatus.problem_marks(list)
	ignored = BaseStatus.ignored_marks(list)
	ignored_lines = BaseStatus.ignored_count(list)
	_spare.building = main.building
	spare = _spare.marks()


## Mouse wheel while the map is open zooms in and out on the base (and doesn't
## change the hotbar slot).
func _input(event: InputEvent) -> void:
	if not is_open() or get_tree().paused:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		zoom_step(1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("map_focus"):
		next_focus()
		get_viewport().set_input_as_handled()


## v2.9.16: the claimed outposts' indexes in main.oases.list, in order.
func outposts() -> Array:
	var out: Array = []
	if main == null or main.get("oases") == null:
		return out
	for i in main.oases.list.size():
		if main.oases.list[i].get("claimed", false):
			out.append(i)
	return out


## v2.9.16: O on the map: centre on the next claimed outpost (zooming in to x4
## if the map wasn't zoomed), and after the last one back on the base.
## With no outposts it stays on the base. Returns the new focus.
func next_focus() -> int:
	var list := outposts()
	if list.is_empty():
		focus = -1
		return focus
	var at := list.find(focus)
	focus = list[at + 1] if at + 1 < list.size() else -1
	if at < 0:
		focus = list[0]
	if focus >= 0 and zoom < FOCUS_ZOOM:
		zoom = FOCUS_ZOOM
	return focus


## v2.9.16: the world point in the middle of the map: the base, or the outpost
## in focus once zoomed in (an outpost that is no longer claimed falls back to the base).
func centre() -> Vector3:
	if zoom <= 1.0 or focus < 0 or main == null or main.get("oases") == null:
		return Vector3.ZERO
	if focus >= main.oases.list.size() or not main.oases.list[focus].get("claimed", false):
		return Vector3.ZERO
	var p: Variant = main.oases.list[focus].get("post_pos")
	return p if p is Vector3 else Vector3.ZERO


## v2.9.16: the name over a map centred on an outpost ("" on the base).
func focus_line() -> String:
	if centre() == Vector3.ZERO:
		return ""
	var list := outposts()
	return "Outpost %d   (O: %s)" % [focus + 1, "next outpost" if list.find(focus) + 1 < list.size() else "back to the base"]


## One zoom step in (+1) or out (-1), within ZOOMS.
func zoom_step(dir: int) -> void:
	var i := ZOOMS.find(zoom)
	if i < 0:
		i = 0
	zoom = ZOOMS[clampi(i + dir, 0, ZOOMS.size() - 1)]


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	if event.is_action_pressed("map"):
		toggle()
		get_viewport().set_input_as_handled()
	elif is_open() and event.is_action_pressed("pause"):
		toggle()
		get_viewport().set_input_as_handled()
	elif is_open() and event.is_action_pressed("guide_me"):
		guide_spare()
		get_viewport().set_input_as_handled()


## v2.9.17: K on the map guides you to the yellow-ringed spare sprinklers (the
## line under the compass, spare_water.toggle_guide()) and closes the map so you
## can follow it; K again turns it off. With none spare the map says so.
## Returns "on", "off" or "none".
func guide_spare() -> String:
	if main == null:
		return "none"
	var r: String = SpareWater.toggle_guide(main.hud, main.building)
	guide_note = {"on": "", "off": "Guide off", "none": "No spare sprinklers: no guide"}[r]
	if r == "on" and is_open():
		toggle()
	_canvas.queue_redraw()
	return r


## Map radius in pixels: fits the window with room for the legend.
func radius_px() -> float:
	return minf(_canvas.size.x, _canvas.size.y) * 0.5 - 70.0


## Pixels per metre at the current zoom.
func map_scale() -> float:
	return radius_px() / main.terrain.PLAY_RADIUS * zoom


## World x/z to a point on the canvas (the base, or the outpost in focus, in the middle).
func to_map(p: Vector3) -> Vector2:
	var o := centre()
	return _canvas.size * 0.5 + Vector2(p.x - o.x, p.z - o.z) * map_scale()


func _draw_map() -> void:
	var c := _canvas.size * 0.5
	var RADIUS_PX := radius_px()
	var font := ThemeDB.fallback_font
	_canvas.draw_circle(c, RADIUS_PX + 16.0, MOUNTAIN)
	if centre() == Vector3.ZERO:
		_canvas.draw_circle(c, RADIUS_PX, SAND)
	else:  # v2.9.16: round an outpost the edge of the play area may be in view
		_canvas.draw_circle(c, RADIUS_PX, MOUNTAIN)
		_canvas.draw_circle(to_map(Vector3.ZERO), main.terrain.PLAY_RADIUS * map_scale(), SAND, true, -1.0, false)
	_draw_green()
	# Base.
	var b := to_map(Vector3.ZERO)
	_canvas.draw_rect(Rect2(b - Vector2(7, 7), Vector2(14, 14)), Color(0.8, 0.15, 0.1))
	_canvas.draw_string(font, b + Vector2(10, 5), "Base", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, INK)
	_draw_water()
	_draw_spare(font)
	# Discovered places.
	for place in main.places:
		if not main.discovered.has(place.key):
			continue
		var p := to_map(place.pos)
		var left: bool = main.place_has_loot(place)
		var col := Color(0.6, 0.3, 0.12) if place.kind == "wreck" else Color(0.45, 0.43, 0.4)
		if not left:
			col.a = 0.45
		if place.kind == "wreck":
			_canvas.draw_rect(Rect2(p - Vector2(7, 4), Vector2(14, 8)), col)
		else:
			_canvas.draw_polyline(PackedVector2Array([p + Vector2(-7, -6), p + Vector2(-7, 6), p + Vector2(7, 6)]), col, 3.0)
		if left:
			_canvas.draw_circle(p + Vector2(9, -7), 3.0, Color(0.2, 0.55, 0.15))
	# Supply crates.
	for id in main.loot.supplies:
		var sp := to_map(main.loot.supplies[id].position)
		var col := Color(0.25, 0.4, 0.1) if not main.loot.is_opened(id) else Color(0.25, 0.4, 0.1, 0.35)
		_canvas.draw_rect(Rect2(sp - Vector2(7, 7), Vector2(14, 14)), col)
		_canvas.draw_string(font, sp + Vector2(10, 5), "Supply", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
	# Oases you've found (v1.18): blue, a purple dot while a nest stands, a ring once claimed.
	if main.oases:
		var scale: float = map_scale()
		for i in main.oases.list.size():
			var o: Dictionary = main.oases.list[i]
			if not o.found:
				continue
			var op := to_map(o.pos)
			_canvas.draw_circle(op, 6.0, Color(0.2, 0.5, 0.78))
			if main.oases.nest_alive(i):
				_canvas.draw_circle(op + Vector2(8, -7), 4.0, Color(0.45, 0.12, 0.5))
			if o.claimed:
				_canvas.draw_arc(to_map(o.post_pos), main.oases.OUTPOST_R * scale, 0.0, TAU, 32, Color(0.8, 0.15, 0.1, 0.7), 1.5)
			_canvas.draw_string(font, op + Vector2(10, 14), ("Outpost %d" % (i + 1)) if o.claimed else "Oasis", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
	# v2.10.7: oil seeps you know of: a black drop with a pump on it once built.
	if main.get("oil") and main.oil and main.oases:
		for i in main.oil.seeps.size():
			if not main.oil.known(i, main.oases.list):
				continue
			var sp2 := to_map(main.oil.seeps[i])
			_canvas.draw_colored_polygon(PackedVector2Array([sp2 + Vector2(0, -9), sp2 + Vector2(5, 0), sp2 + Vector2(3.5, 4.5), sp2 + Vector2(0, 6), sp2 + Vector2(-3.5, 4.5), sp2 + Vector2(-5, 0)]), Color(0.06, 0.05, 0.05))
			var pumped: bool = main.building.piece_at(main.building.slot_key({"kind": "obj", "cx": int(floor(main.oil.seeps[i].x / 2.0)), "cz": int(floor(main.oil.seeps[i].z / 2.0)), "dir": 0, "level": 0})).get("type", "") == "pumpjack"
			# Named on the left: oasis, base and supply names sit on the right of their marks.
			var label := "Oil pump" if pumped else "Oil"
			var lw: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			_canvas.draw_string(font, sp2 + Vector2(-8.0 - lw, 4), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
	# During a wave: the mutants coming (the radio picks them up), and a ring
	# for the build zone.
	_canvas.draw_arc(b, main.building.zone_radius * map_scale(), 0.0, TAU, 48, Color(0.8, 0.15, 0.1, 0.5), 1.5)
	if main.waves and main.waves.active:
		for m in main.waves.hunters():
			_canvas.draw_circle(to_map(m.global_position), {"brute": 6.0, "behemoth": 8.0}.get(m.type, 4.0), Color(0.85, 0.1, 0.05))
	_draw_ignored(font)
	_draw_problems(font)
	# Zoomed in: cover what spills past the edge with the rim and a dark frame.
	if zoom > 1.0:
		var far := _canvas.size.length()
		_canvas.draw_arc(c, RADIUS_PX + 8.0, 0.0, TAU, 96, MOUNTAIN, 16.0)
		_canvas.draw_arc(c, RADIUS_PX + 16.0 + far * 0.5, 0.0, TAU, 96, FRAME, far + 2.0)
	_canvas.draw_string(font, c + Vector2(-8, -RADIUS_PX - 22), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1, 0.95, 0.85))
	_draw_problem_count(font)
	_draw_spare_count(font)
	_draw_focus_line(font)
	# Player arrow.
	var pp := to_map(main.player.global_position)
	if pp.distance_to(c) > RADIUS_PX:  # zoomed in and you're off the edge: on the rim
		pp = c + (pp - c).normalized() * RADIUS_PX
	var fwd3: Vector3 = -main.player.global_transform.basis.z
	var f := Vector2(fwd3.x, fwd3.z).normalized()
	var s := Vector2(-f.y, f.x)
	_canvas.draw_colored_polygon(PackedVector2Array([pp + f * 12, pp - f * 7 + s * 7, pp - f * 3, pp - f * 7 - s * 7]), Color(0.1, 0.3, 0.9))
	# Legend.
	var y := 120.0
	for line in ["MAP", "Brown block: wreck", "Grey corner: ruin", "Green dot: still has loot", "Green square: supply crate", "Blue: oasis (purple: nest); black drop: oil", "Red dots: tonight's wave", "Blue arrow: you", "Brown to green: your land", "Blue lines: water pipes", "Blue dots: sprinklers", "Blue squares: purifiers", "  (grey: no water, dark: off)", "Teal ring: dew collector", "Yellow ring: spare, others water", "  its squares (G moves it)", "Red !: stuck, needs you (J: why)", "Amber !: generator low for the night", "Grey -: you told the guide to skip it", "Mouse wheel: zoom (x%d)" % int(zoom), "O: zoom on your outposts", "", "J: base status (machines, defences)", "M or Esc closes"]:
		if line.begins_with("O:") and outposts().is_empty():
			continue
		if line.begins_with("Grey -") and ignored.is_empty():
			continue  # v2.9.20: only while something is ignored (the legend is tall)
		_canvas.draw_string(font, Vector2(30, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 22 if line == "MAP" else 16, Color(1, 0.95, 0.85))
		y += 26.0
	_draw_livable(font)


## Soil and green land (v1.17): one small square for every watered ground square
## (a few hundred at most, only while the map is open).
func _draw_green() -> void:
	var w = main.water
	if w == null:
		return
	var scale: float = map_scale()
	var side: float = maxf(w.CELL * scale, 2.0)
	for c in w.cells:
		var e: Dictionary = w.cells[c]
		if e.total < w.SOIL_NEED:
			continue
		var col := Color(0.55, 0.4, 0.25).lerp(Color(0.25, 0.55, 0.15), float(e.green))
		_canvas.draw_rect(Rect2(to_map(Vector3(c.x * w.CELL, 0, c.y * w.CELL)), Vector2(side, side)), col)


## v2.8.4: the water network (water.map_marks()) and the dew collectors with
## their reach. A few dozen marks at most, only while the map is open.
func _draw_water() -> void:
	var scale: float = map_scale()
	if main.weather:
		for key in main.weather.collectors():
			var rec: Dictionary = main.building.pieces.get(key, {})
			if not is_instance_valid(rec.get("node")):
				continue
			var dp := to_map(rec.node.global_position)
			_canvas.draw_arc(dp, main.weather.DEW_R * scale, 0.0, TAU, 24, DEW, 1.5)
			_canvas.draw_colored_polygon(PackedVector2Array([dp + Vector2(0, -4), dp + Vector2(4, 0), dp + Vector2(0, 4), dp + Vector2(-4, 0)]), DEW)
	var w = main.water
	if w == null:
		return
	var marks: Dictionary = w.map_marks()
	for l in marks.pipes:
		_canvas.draw_line(to_map(l[0]), to_map(l[1]), WET if l[2] else DRY, 2.5 if l[2] else 1.5)
	for e in marks.ends:
		var ep := to_map(e[0])
		var col: Color = {"wet": WET, "dry": DRY, "off": OFF}.get(e[2], DRY)
		if e[1] == "purifier":
			_canvas.draw_rect(Rect2(ep - Vector2(3.5, 3.5), Vector2(7, 7)), col)
		else:
			_canvas.draw_circle(ep, 3.0, col)


## v2.9.3: a red triangle with "!" at every stuck piece (base status), amber
## for a generator that won't last the night (v2.9.8), with
## its name once zoomed in to x4 or more (a handful of marks, while open).
## Marks past the edge of a zoomed map are drawn on the rim, like your arrow.
func _draw_problems(font: Font) -> void:
	if problems.is_empty():
		return
	var c := _canvas.size * 0.5
	var r := radius_px()
	for m in problems:
		var p := to_map(m.pos)
		var off := p.distance_to(c) > r
		if off:
			p = c + (p - c).normalized() * (r - 8.0)
		var col: Color = LOW if m.get("low", false) else PROBLEM
		var tri := PackedVector2Array([p + Vector2(0, -9), p + Vector2(8, 6), p + Vector2(-8, 6)])
		_canvas.draw_colored_polygon(tri, col)
		_canvas.draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), Color(1, 0.95, 0.85), 1.0)
		_canvas.draw_string(font, p + Vector2(-2.5, 4.5), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1))
		if zoom >= 4.0 and not off and m.first:  # one name per line, not per fence piece
			_canvas.draw_string(font, p + Vector2(10, 4), m.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col.darkened(0.3))


## "3 pieces need you: J says why" (and low generators, v2.9.8), above the N (drawn after the zoom frame).
## v2.9.20: with " (+1 ignored)" after it in grey, or only the grey line.
func _draw_problem_count(font: Font) -> void:
	var line := BaseStatus.problem_count_line(problems)
	var grey := BaseStatus.ignored_line(ignored_lines, line != "")
	if line == "" and grey == "":
		return
	var c := _canvas.size * 0.5
	var r := radius_px()
	var w := font.get_string_size(line + grey, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var at := Vector2(c.x - w * 0.5, c.y - r - 44.0)
	if line != "":
		_canvas.draw_string(font, at, line, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1.0, 0.55, 0.4))
		at.x += font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	if grey != "":
		_canvas.draw_string(font, at, grey, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, IGNORED.lightened(0.25))


## v2.9.20: a small grey triangle with "-" at every piece you told the guide to
## skip, under the red marks, with "<name> (ignored)" once zoomed in to x4 or
## more. Not pulled onto the rim when off the edge of a zoomed map (they don't
## need you). A handful of marks, while open.
func _draw_ignored(font: Font) -> void:
	var c := _canvas.size * 0.5
	var r := radius_px()
	for m in ignored:
		var p := to_map(m.pos)
		if p.distance_to(c) > r:
			continue
		var tri := PackedVector2Array([p + Vector2(0, -7), p + Vector2(6, 5), p + Vector2(-6, 5)])
		_canvas.draw_colored_polygon(tri, IGNORED)
		_canvas.draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), Color(0.3, 0.3, 0.32), 1.0)
		_canvas.draw_string(font, p + Vector2(-2.5, 4.0), "-", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1))
		if zoom >= 4.0 and m.first:
			_canvas.draw_string(font, p + Vector2(9, 4), m.name + " (ignored)", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, IGNORED.darkened(0.35))


## v2.9.16: "Outpost 2  (O: next outpost)" under the map while centred on one
## (the spare line moves down under it; drawn after the zoom frame).
func _draw_focus_line(font: Font) -> void:
	var line := focus_line()
	if line == "":
		return
	var c := _canvas.size * 0.5
	var w := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	_canvas.draw_string(font, Vector2(c.x - w * 0.5, c.y + radius_px() + 42.0), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.55, 0.8, 1.0))


## v2.9.15: a yellow ring round each spare sprinkler or dew collector, with
## "spare" once zoomed in to x4 or more (a handful of marks, while open).
func _draw_spare(font: Font) -> void:
	for m in spare:
		var p := to_map(m.pos)
		_canvas.draw_arc(p, 6.5, 0.0, TAU, 20, SPARE, 2.0)
		if zoom >= 4.0:
			_canvas.draw_string(font, p + Vector2(8, -6), "spare", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, SPARE.darkened(0.45))


## "2 spare (yellow rings): ..." under the map (drawn after the zoom frame).
## v2.9.17: with "K: guide me there" after it, or what K last said.
func _draw_spare_count(font: Font) -> void:
	var line := SpareWater.count_line(spare)
	if guide_note != "":
		line = guide_note
	elif line != "":
		line += "   (K: guide me there)"
	if line == "":
		return
	var c := _canvas.size * 0.5
	var w := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	_canvas.draw_string(font, Vector2(c.x - w * 0.5, c.y + radius_px() + (64.0 if focus_line() != "" else 42.0)), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, SPARE)


## The green % and the livable score with its parts and milestones, on the right.
func _draw_livable(font: Font) -> void:
	var lv = main.livable
	if lv == null:
		return
	_draw_panel(font, "LAND", lv.summary_lines(), 120.0, 362.0)
	if main.goals:
		_draw_panel(font, "GOALS (green %)", main.goals.summary_lines(), 496.0, 220.0)


## A dark box on the right with a title and lines ("[x] name: text" lines ticked).
func _draw_panel(font: Font, title: String, lines: Array, top: float, height: float) -> void:
	var x := _canvas.size.x - 320.0
	var y := top
	var box := Rect2(x - 14.0, y - 30.0, 316.0, height)
	_canvas.draw_rect(box, Color(0.08, 0.05, 0.03, 0.85))
	_canvas.draw_string(font, Vector2(x, y), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1, 0.95, 0.85))
	y += 28.0
	for line in lines:
		var text: String = line
		var col := Color(1, 0.95, 0.85)
		if text.begins_with("[x]"):
			col = Color(0.6, 1.0, 0.5)
		elif text.begins_with("[ ]"):
			col = Color(0.85, 0.8, 0.7)
		if text.begins_with("[") and text.contains(": "):
			var at := text.find(": ")
			_canvas.draw_string(font, Vector2(x, y), text.substr(0, at), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, col)
			y += 20.0
			text = "      " + text.substr(at + 2)
			_canvas.draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)
		else:
			_canvas.draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, col)
		y += 24.0 if text != "" else 10.0
