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

## v2.23.7: motion. The map fades in and grows from 94% with a small overshoot
## when it opens, fades out (keeping its picture) when it closes, and the zoom
## and the outpost focus glide instead of jumping. Animated by hand in step()
## so tests can drive it frame by frame. `zoom` and centre() stay the targets
## (to_map() and map_scale() use them); the glide is a draw transform.
const KeyCaps = preload("res://scripts/key_caps.gd")
const OPEN_TIME := 0.18     # s to fade in
const CLOSE_TIME := 0.14    # s to fade out
const POP_TIME := 0.28      # s for the open pop to settle
const POP_FROM := 0.94      # size it opens from
const GLIDE_RATE := 14.0    # how fast zoom and focus glide (1/s)
const PULSE_TIME := 1.6     # s between rings round your arrow
const DIM := Color(0.05, 0.03, 0.02, 0.62)
var _open := false
var vis := 0.0              # 0..1: how far the map has faded in
var open_age := 0.0         # s since it opened
var shown_zoom := 1.0       # the zoom drawn now (glides to `zoom`)
var shown_centre := Vector3.ZERO  # the centre drawn now (glides to centre())
var pulse := 0.0            # s, for the ring round your arrow and the wave dots

## v2.23.7: the legend card on the left (symbols drawn like on the map) with
## the keys as key caps under a rule, and the LAND / GOALS cards on the right.
const CARD_X := 20.0
const CARD_TOP := 92.0
const CARD_W := 292.0
const CARD_PAD := 12.0
const HEAD_H := 34.0        # the "MAP" title and the zoom pips
const ROW_H := 19.0         # one legend row
const ROW_FONT := 14
const KEY_ROW_H := 25.0
const KEY_SIZES := {"font": 13, "cap_font": 12, "cap_h": 18.0, "cap_pad": 5.0, "gap": 10.0, "space": 4.0}
const CARD_BG := Color(0.08, 0.05, 0.03, 0.94)
const CARD_EDGE := Color(0.95, 0.66, 0.25, 0.85)
const CREAM := Color(1, 0.95, 0.85)
const SOFT := Color(0.85, 0.8, 0.7)
const DONE := Color(0.6, 1.0, 0.5)
const WAVE := Color(0.85, 0.1, 0.05)
const YOU := Color(0.1, 0.3, 0.9)
const ZONE := Color(0.8, 0.15, 0.1, 0.5)
static var _count_re: RegEx  # "Shade  3 / 20" for the little bars


func _ready() -> void:
	layer = 8
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = DIM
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
	return _open


## True while the map is on screen, also while it fades out after closing.
func is_shown() -> bool:
	return _root.visible


func toggle() -> void:
	_open = not _open
	guide_note = ""
	if _open and main and main.get("base_status_ui") and main.base_status_ui.is_open():
		main.base_status_ui.toggle()  # v2.9: one full-screen page at a time
	if _open:
		if not _root.visible:
			vis = 0.0
		_root.visible = true
		open_age = 0.0
		shown_zoom = zoom
		shown_centre = centre()
		refresh_problems()
	_apply_motion()


## Jumps every animation to where it is going (for pictures and tests).
func settle() -> void:
	vis = 1.0 if _open else 0.0
	open_age = POP_TIME
	shown_zoom = zoom
	shown_centre = centre()
	if not _open:
		_root.visible = false
	_apply_motion()


func _process(d: float) -> void:
	if _root.visible:
		step(d)
	if is_open():
		_problem_t -= d
		if _problem_t <= 0.0:
			refresh_problems()
	if _root.visible:
		_canvas.queue_redraw()


## One frame of motion: fade, the open pop, the zoom and focus glides.
func step(d: float) -> void:
	if _open:
		vis = minf(1.0, vis + d / OPEN_TIME)
		open_age += d
	else:
		vis = maxf(0.0, vis - d / CLOSE_TIME)
		if vis <= 0.0:
			_root.visible = false
	pulse = fmod(pulse + d, PULSE_TIME * 10.0)
	var k := 1.0 - exp(-GLIDE_RATE * d)
	var target := zoom
	shown_zoom = exp(lerpf(log(maxf(shown_zoom, 0.01)), log(target), k))
	if absf(shown_zoom - target) < target * 0.002:
		shown_zoom = target
	var to := centre()
	shown_centre = shown_centre.lerp(to, k)
	if shown_centre.distance_to(to) < 0.05:
		shown_centre = to
	_apply_motion()


## The size the map is drawn at for the open pop (or the fade out).
func open_scale() -> float:
	if not _open:
		return 0.97 + 0.03 * vis
	var t := clampf(open_age / POP_TIME, 0.0, 1.0)
	var u := t - 1.0
	var back := 1.0 + 3.5 * u * u * u + 2.5 * u * u  # eases out past 1 (about 19%) and back
	return POP_FROM + (1.0 - POP_FROM) * back


func _apply_motion() -> void:
	if _root == null:
		return
	_root.modulate.a = vis * vis * (3.0 - 2.0 * vis)
	_canvas.pivot_offset = _canvas.size * 0.5
	_canvas.scale = Vector2.ONE * open_scale()


## True while the zoom or the focus is still gliding.
func gliding() -> bool:
	return shown_zoom != zoom or shown_centre != centre()


## The draw transform that shows the map at the gliding zoom and centre while
## the marks are worked out at the target ones: x' = pos + x * k.
func view_transform() -> Transform2D:
	var c := _canvas.size * 0.5
	var k := shown_zoom / zoom
	var dc := centre() - shown_centre
	var off := Vector2(dc.x, dc.z) * map_scale() * k
	return Transform2D(0.0, Vector2(k, k), 0.0, c * (1.0 - k) + off)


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
	var framed := zoom > 1.0 or gliding()
	_canvas.draw_circle(c, RADIUS_PX + 16.0, MOUNTAIN)
	if framed:
		_canvas.draw_circle(c, RADIUS_PX, MOUNTAIN)
	# v2.23.7: everything on the land is drawn through the glide transform.
	_canvas.draw_set_transform_matrix(view_transform())
	# The play area (the whole circle on the base at x1; round an outpost the edge may be in view).
	_canvas.draw_circle(to_map(Vector3.ZERO), main.terrain.PLAY_RADIUS * map_scale(), SAND)
	_draw_green()
	# Base.
	var b := to_map(Vector3.ZERO)
	_icon("base", b)
	_canvas.draw_string(font, b + Vector2(10, 5), "Base", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, INK)
	_draw_water()
	_draw_spare(font)
	# Discovered places.
	for place in main.places:
		if not main.discovered.has(place.key):
			continue
		var p := to_map(place.pos)
		var left: bool = main.place_has_loot(place)
		_icon("wreck" if place.kind == "wreck" else "ruin", p, 1.0 if left else 0.45)
		if left:
			_icon("loot", p + Vector2(9, -7))
	# Supply crates.
	for id in main.loot.supplies:
		var sp := to_map(main.loot.supplies[id].position)
		_icon("supply", sp, 1.0 if not main.loot.is_opened(id) else 0.35)
		_canvas.draw_string(font, sp + Vector2(10, 5), "Supply", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
	# Oases you've found (v1.18): blue, a purple dot while a nest stands, a ring once claimed.
	if main.oases:
		var scale: float = map_scale()
		for i in main.oases.list.size():
			var o: Dictionary = main.oases.list[i]
			if not o.found:
				continue
			var op := to_map(o.pos)
			_icon("oasis", op)
			if main.oases.nest_alive(i):
				_icon("nest", op + Vector2(8, -7))
			if o.claimed:
				_canvas.draw_arc(to_map(o.post_pos), main.oases.OUTPOST_R * scale, 0.0, TAU, 32, Color(0.8, 0.15, 0.1, 0.7), 1.5)
			_canvas.draw_string(font, op + Vector2(10, 14), ("Outpost %d" % (i + 1)) if o.claimed else "Oasis", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
	# v2.10.7: oil seeps you know of: a black drop with a pump on it once built.
	if main.get("oil") and main.oil and main.oases:
		for i in main.oil.seeps.size():
			if not main.oil.known(i, main.oases.list):
				continue
			var sp2 := to_map(main.oil.seeps[i])
			_icon("oil", sp2)
			var pumped: bool = main.building.piece_at(main.building.slot_key({"kind": "obj", "cx": int(floor(main.oil.seeps[i].x / 2.0)), "cz": int(floor(main.oil.seeps[i].z / 2.0)), "dir": 0, "level": 0})).get("type", "") == "pumpjack"
			# Named on the left: oasis, base and supply names sit on the right of their marks.
			var label := "Oil pump" if pumped else "Oil"
			var lw: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			_canvas.draw_string(font, sp2 + Vector2(-8.0 - lw, 4), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
	# During a wave: the mutants coming (the radio picks them up, beating
	# softly), and a ring for the build zone.
	_canvas.draw_arc(b, main.building.zone_radius * map_scale(), 0.0, TAU, 48, ZONE, 1.5)
	if main.waves and main.waves.active:
		var beat := 0.75 + 0.25 * sin(pulse * TAU * 1.25)
		for m in main.waves.hunters():
			var col := WAVE
			col.a = beat
			_canvas.draw_circle(to_map(m.global_position), {"brute": 6.0, "behemoth": 8.0}.get(m.type, 4.0), col)
	_draw_ignored(font)
	_draw_problems(font)
	# Player arrow, with a ring going out from it now and then (v2.23.7).
	var pp := to_map(main.player.global_position)
	var mid := _rim_centre()
	var rim := _rim_radius()
	if pp.distance_to(mid) > rim:  # zoomed in and you're off the edge: on the rim
		pp = mid + (pp - mid).normalized() * rim
	var fwd3: Vector3 = -main.player.global_transform.basis.z
	var t := fmod(pulse, PULSE_TIME) / PULSE_TIME
	var ring := YOU
	ring.a = 0.55 * (1.0 - t) * (1.0 - t)
	_canvas.draw_arc(pp, 8.0 + 18.0 * t, 0.0, TAU, 24, ring, 2.0)
	_draw_arrow(pp, Vector2(fwd3.x, fwd3.z).normalized(), 1.0)
	_canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
	# Zoomed in (or gliding): cover what spills past the edge with the rim and a dark frame.
	if framed:
		var far := _canvas.size.length()
		_canvas.draw_arc(c, RADIUS_PX + 8.0, 0.0, TAU, 96, MOUNTAIN, 16.0)
		_canvas.draw_arc(c, RADIUS_PX + 16.0 + far * 0.5, 0.0, TAU, 96, FRAME, far + 2.0)
	_draw_north(font, c + Vector2(0, -RADIUS_PX - 8.0))
	_draw_problem_count(font)
	_draw_spare_count(font)
	_draw_focus_line(font)
	_draw_legend(font)
	_draw_livable(font)


## v2.23.7: one map symbol at `p` (the same drawing on the map and in the
## legend). `fade` dims it (a searched wreck, an opened crate).
func _icon(kind: String, p: Vector2, fade: float = 1.0) -> void:
	match kind:
		"base":
			_canvas.draw_rect(Rect2(p - Vector2(7, 7), Vector2(14, 14)), Color(0.8, 0.15, 0.1, fade))
		"wreck":
			_canvas.draw_rect(Rect2(p - Vector2(7, 4), Vector2(14, 8)), Color(0.6, 0.3, 0.12, fade))
		"ruin":
			_canvas.draw_polyline(PackedVector2Array([p + Vector2(-7, -6), p + Vector2(-7, 6), p + Vector2(7, 6)]), Color(0.45, 0.43, 0.4, fade), 3.0)
		"loot":
			_canvas.draw_circle(p, 3.0, Color(0.2, 0.55, 0.15, fade))
		"supply":
			_canvas.draw_rect(Rect2(p - Vector2(7, 7), Vector2(14, 14)), Color(0.25, 0.4, 0.1, fade))
		"oasis":
			_canvas.draw_circle(p, 6.0, Color(0.2, 0.5, 0.78, fade))
		"nest":
			_canvas.draw_circle(p, 4.0, Color(0.45, 0.12, 0.5, fade))
		"oil":
			_canvas.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -9), p + Vector2(5, 0), p + Vector2(3.5, 4.5), p + Vector2(0, 6), p + Vector2(-3.5, 4.5), p + Vector2(-5, 0)]), Color(0.06, 0.05, 0.05, fade))
		"wave":
			_canvas.draw_circle(p, 4.0, WAVE)
		"you":
			_draw_arrow(p, Vector2(0, -1), 1.0)
		"zone":
			_canvas.draw_arc(p, 8.0, 0.0, TAU, 20, Color(0.8, 0.15, 0.1, 0.8), 1.5)
		"land":
			_canvas.draw_rect(Rect2(p - Vector2(8, 5), Vector2(8, 10)), Color(0.55, 0.4, 0.25))
			_canvas.draw_rect(Rect2(p - Vector2(0, 5), Vector2(8, 10)), Color(0.25, 0.55, 0.15))
		"pipe":
			_canvas.draw_line(p + Vector2(-9, 3), p + Vector2(0, -3), WET, 2.5)
			_canvas.draw_line(p + Vector2(0, -3), p + Vector2(9, 3), DRY, 1.5)
		"sprinkler":
			_canvas.draw_circle(p + Vector2(-6, 0), 3.0, WET)
			_canvas.draw_circle(p, 3.0, DRY)
			_canvas.draw_circle(p + Vector2(6, 0), 3.0, OFF)
		"purifier":
			_canvas.draw_rect(Rect2(p - Vector2(3.5, 3.5), Vector2(7, 7)), WET)
		"dew":
			_canvas.draw_arc(p, 8.0, 0.0, TAU, 20, DEW, 1.5)
			_canvas.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -4), p + Vector2(4, 0), p + Vector2(0, 4), p + Vector2(-4, 0)]), DEW)
		"spare":
			_canvas.draw_arc(p, 6.5, 0.0, TAU, 20, SPARE, 2.0)
			_canvas.draw_circle(p, 3.0, WET)
		"stuck", "low", "ignored":
			var big := kind != "ignored"
			var tri := PackedVector2Array([p + Vector2(0, -9 if big else -7), p + Vector2(8 if big else 6, 6 if big else 5), p + Vector2(-8 if big else -6, 6 if big else 5)])
			_canvas.draw_colored_polygon(tri, {"stuck": PROBLEM, "low": LOW, "ignored": IGNORED}[kind])
			_canvas.draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), CREAM if big else Color(0.3, 0.3, 0.32), 1.0)
			_canvas.draw_string(ThemeDB.fallback_font, p + Vector2(-2.5, 4.5 if big else 4.0), "!" if big else "-", HORIZONTAL_ALIGNMENT_LEFT, -1, 12 if big else 11, Color(1, 1, 1))


## Your arrow pointing along `f` (a unit vector on the map).
func _draw_arrow(p: Vector2, f: Vector2, a: float) -> void:
	var s := Vector2(-f.y, f.x)
	var col := YOU
	col.a = a
	_canvas.draw_colored_polygon(PackedVector2Array([p + f * 12, p - f * 7 + s * 7, p - f * 3, p - f * 7 - s * 7]), col)


## v2.23.7: a small round "N" badge on the top of the rim.
func _draw_north(font: Font, p: Vector2) -> void:
	_canvas.draw_circle(p, 12.0, FRAME)
	_canvas.draw_arc(p, 12.0, 0.0, TAU, 24, CARD_EDGE, 1.5)
	var w := font.get_string_size("N", HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	_canvas.draw_string(font, p + Vector2(-w * 0.5, 5.5), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, CREAM)


## v2.23.7: the legend's rows, [symbol, words]. Rows for things that can't be
## on the map right now are left out (skipped pieces), so the card stays short.
func legend_rows() -> Array:
	var rows: Array = [
		["wreck", "Wreck"], ["ruin", "Ruin"], ["loot", "Still has loot"],
		["supply", "Supply crate"], ["oasis", "Oasis (purple dot: a nest)"], ["oil", "Oil seep"],
		["base", "Your base"], ["zone", "Build zone"], ["you", "You"],
		["wave", "Tonight's wave"], ["land", "Your land, brown to green"],
		["pipe", "Water pipe (grey: dry)"], ["sprinkler", "Sprinkler (grey dry, dark off)"],
		["purifier", "Water purifier"], ["dew", "Dew collector and its reach"],
		["spare", "Spare: others water its squares"], ["stuck", "Stuck, needs you"],
		["low", "Generator low for the night"],
	]
	if not ignored.is_empty():
		rows.append(["ignored", "You told the guide to skip it"])
	return rows


## v2.23.7: the keys under the legend, as key help ("[Wheel] zoom x2 ...").
func key_line() -> String:
	var line := "[Wheel] zoom  "
	if not outposts().is_empty():
		line += "[O] outposts  "
	if not spare.is_empty():
		line += "[K] guide to spare  "
	return line + "[J] base status  [M] close"


## The legend card's height for `rows` legend rows and `key_rows` rows of keys.
static func legend_height(rows: int, key_rows: int) -> float:
	return CARD_PAD + HEAD_H + rows * ROW_H + 10.0 + key_rows * KEY_ROW_H + CARD_PAD


## A dark card with rounded corners and an amber edge under it.
func _card(r: Rect2) -> void:
	var edge := StyleBoxFlat.new()
	edge.bg_color = CARD_EDGE
	edge.set_corner_radius_all(7)
	_canvas.draw_style_box(edge, Rect2(r.position + Vector2(0, 2), r.size))
	var box := StyleBoxFlat.new()
	box.bg_color = CARD_BG
	box.set_corner_radius_all(7)
	box.border_color = Color(1, 0.9, 0.7, 0.08)
	box.set_border_width_all(1)
	_canvas.draw_style_box(box, r)


## v2.23.7: the legend card: "MAP" with the zoom pips, a row per symbol, the
## keys as key caps under a rule.
func _draw_legend(font: Font) -> void:
	var rows := legend_rows()
	var inner := CARD_W - CARD_PAD * 2.0
	var keys: Dictionary = KeyCaps.layout(font, KeyCaps.chips(key_line()), inner, KEY_SIZES)
	var h := legend_height(rows.size(), keys.rows.size())
	var x := CARD_X + CARD_PAD
	var y := CARD_TOP
	_card(Rect2(CARD_X, y, CARD_W, h))
	y += CARD_PAD
	_canvas.draw_string(font, Vector2(x, y + 20.0), "MAP", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, CREAM)
	# Zoom pips: x1 x2 x4 x8, the one shown lit (it moves along as the zoom glides).
	var px := CARD_X + CARD_W - CARD_PAD
	for i in range(ZOOMS.size() - 1, -1, -1):
		var label := "x%d" % int(ZOOMS[i])
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 10.0
		px -= w
		var lit := clampf(1.0 - absf(log(shown_zoom) / log(2.0) - float(i)), 0.0, 1.0)
		var pip := StyleBoxFlat.new()
		pip.bg_color = Color(0.25, 0.17, 0.1, 0.9).lerp(Color(0.95, 0.66, 0.25), lit)
		pip.set_corner_radius_all(4)
		_canvas.draw_style_box(pip, Rect2(px, y + 6.0, w, 18.0))
		_canvas.draw_string(font, Vector2(px + 5.0, y + 19.5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, SOFT.lerp(Color(0.2, 0.12, 0.05), lit))
		px -= 4.0
	y += HEAD_H
	for r in rows:
		_icon(r[0], Vector2(x + 10.0, y + ROW_H * 0.5))
		_canvas.draw_string(font, Vector2(x + 28.0, y + ROW_H * 0.5 + ROW_FONT * 0.36), r[1], HORIZONTAL_ALIGNMENT_LEFT, inner - 28.0, ROW_FONT, CREAM)
		y += ROW_H
	y += 5.0
	_canvas.draw_line(Vector2(x, y), Vector2(x + inner, y), Color(1, 0.9, 0.7, 0.18), 1.0)
	y += 5.0
	for row in keys.rows:
		var mid := y + KEY_ROW_H * 0.5
		for it in row:
			var chip: Dictionary = it.chip
			var kx: float = x + it.x
			if chip.key != "":
				KeyCaps.draw_cap(_canvas, font, chip.key, Rect2(kx, mid - KEY_SIZES.cap_h * 0.5, it.cap_w, KEY_SIZES.cap_h), KEY_SIZES.cap_font, 1.0, 0.0)
				kx += it.cap_w + KEY_SIZES.space
			if chip.s != "":
				_canvas.draw_string(font, Vector2(kx, mid + KEY_SIZES.font * 0.36), chip.s, HORIZONTAL_ALIGNMENT_LEFT, -1, KEY_SIZES.font, SOFT)
		y += KEY_ROW_H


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
	var c := _rim_centre()
	var r := _rim_radius()
	for m in problems:
		var p := to_map(m.pos)
		var off := p.distance_to(c) > r
		if off:
			p = c + (p - c).normalized() * (r - 8.0)
		var low: bool = m.get("low", false)
		_icon("low" if low else "stuck", p)
		if zoom >= 4.0 and not off and m.first:  # one name per line, not per fence piece
			_canvas.draw_string(font, p + Vector2(10, 4), m.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, (LOW if low else PROBLEM).darkened(0.3))


## v2.23.7: the middle of the map and its radius in the glide transform's
## space (marks off the edge are pulled onto the rim there).
func _rim_centre() -> Vector2:
	return view_transform().affine_inverse() * (_canvas.size * 0.5)


func _rim_radius() -> float:
	return radius_px() / view_transform().get_scale().x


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
	var c := _rim_centre()
	var r := _rim_radius()
	for m in ignored:
		var p := to_map(m.pos)
		if p.distance_to(c) > r:
			continue
		_icon("ignored", p)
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


## v2.23.7: "Shade  3 / 20" is [3, 20]; a line with no count is [].
static func count_of(line: String) -> Array:
	if _count_re == null:
		_count_re = RegEx.new()
		_count_re.compile("(\\d+)\\s*/\\s*(\\d+)\\s*$")
	var m := _count_re.search(line)
	if m == null or int(m.get_string(2)) <= 0:
		return []
	return [int(m.get_string(1)), int(m.get_string(2))]


## A card on the right with a title and lines: "[x] name: text" lines get a
## ticked box (green) or an empty one, and "a / b" lines a small bar (v2.23.7).
func _draw_panel(font: Font, title: String, lines: Array, top: float, height: float) -> void:
	var x := _canvas.size.x - 320.0
	var y := top
	_card(Rect2(x - 14.0, y - 30.0, 316.0, height))
	_canvas.draw_string(font, Vector2(x, y), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, CREAM)
	y += 28.0
	for line in lines:
		var text: String = line
		var col := CREAM
		var ticked := text.begins_with("[x]")
		if text.begins_with("[x] ") or text.begins_with("[ ] "):
			col = DONE if ticked else SOFT
			_draw_tick(Vector2(x + 7.0, y - 5.0), ticked)
			var at := text.find(": ")
			var head := text.substr(4, at - 4) if at > 0 else text.substr(4)
			_canvas.draw_string(font, Vector2(x + 20.0, y), head, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, col)
			if at > 0:
				y += 20.0
				text = text.substr(at + 2)
				_canvas.draw_string(font, Vector2(x + 20.0, y), text, HORIZONTAL_ALIGNMENT_LEFT, 268.0, 14, col.darkened(0.08))
		else:
			_canvas.draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, col)
			var n := count_of(text)
			if not n.is_empty():
				var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
				var bx := x + maxf(tw + 14.0, 150.0)
				var bw := x + 286.0 - bx
				if bw > 30.0:
					var f := clampf(float(n[0]) / float(n[1]), 0.0, 1.0)
					var bar := Rect2(bx, y - 9.0, bw, 6.0)
					_canvas.draw_rect(bar, Color(1, 0.9, 0.7, 0.12))
					if f > 0.0:
						_canvas.draw_rect(Rect2(bar.position, Vector2(bw * f, 6.0)), Color(0.95, 0.66, 0.25).lerp(DONE, f))
		y += 24.0 if text != "" else 10.0


## A small rounded box, green with a tick once reached.
func _draw_tick(p: Vector2, ticked: bool) -> void:
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(3)
	box.bg_color = Color(0.3, 0.6, 0.2) if ticked else Color(0, 0, 0, 0)
	box.border_color = DONE if ticked else SOFT.darkened(0.3)
	box.set_border_width_all(1)
	_canvas.draw_style_box(box, Rect2(p - Vector2(6, 6), Vector2(12, 12)))
	if ticked:
		_canvas.draw_polyline(PackedVector2Array([p + Vector2(-3.5, 0), p + Vector2(-1, 3), p + Vector2(4, -3)]), Color(1, 1, 0.9), 2.0)
